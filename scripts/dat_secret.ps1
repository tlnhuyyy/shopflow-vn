# Đặt VNP_HASH_SECRET và VNP_TMN_CODE trên Supabase rồi đối chiếu bằng mã băm.

$ErrorActionPreference = 'Stop'
$supabase = 'C:\dev\supabase\bin\supabase.exe'
$repo     = 'C:\shopflow-vn'

if (-not (Test-Path $supabase)) {
    Write-Host "Khong thay supabase.exe o $supabase" -ForegroundColor Red; exit 1
}

function Get-Sha256Hex([string]$text) {
    $sha = [System.Security.Cryptography.SHA256]::Create()
    try {
        $bytes = [Text.Encoding]::UTF8.GetBytes($text)
        return ([BitConverter]::ToString($sha.ComputeHash($bytes))).Replace('-','').ToLower()
    } finally { $sha.Dispose() }
}

function Read-Kin([string]$loi) {
    # Ẩn giá trị đang nhập.
    $ss = Read-Host $loi -AsSecureString
    $bstr = [Runtime.InteropServices.Marshal]::SecureStringToBSTR($ss)
    try { return [Runtime.InteropServices.Marshal]::PtrToStringBSTR($bstr) }
    finally { [Runtime.InteropServices.Marshal]::ZeroFreeBSTR($bstr) }
}

Write-Host ""
Write-Host "=== Dat secret VNPay len Supabase ===" -ForegroundColor Cyan
Write-Host "Lay tu TRANG CAU HINH TERMINAL tren cong VNPay (sandbox.vnpayment.vn)." -ForegroundColor DarkGray
Write-Host "Bo trong bat ky muc nao de BO QUA muc do." -ForegroundColor DarkGray
Write-Host ""

$tmn = Read-Host "Ma website / vnp_TmnCode (khong bi mat, vd ZKP9KF43)"
$sec = Read-Kin  "Secret Key (go xong bam Enter; man hinh khong hien gi)"

$tmn = if ($tmn) { $tmn.Trim() } else { '' }
$sec = if ($sec) { $sec.Trim() } else { '' }

$capDat = @{}
if ($tmn) { $capDat['VNP_TMN_CODE']    = $tmn }
if ($sec) { $capDat['VNP_HASH_SECRET'] = $sec }

if ($capDat.Count -eq 0) {
    Write-Host "Khong nhap gi ca. Khong doi gi tren server." -ForegroundColor Yellow; exit 0
}

# Chặn xuống dòng và các ký tự mà godotenv diễn giải khác khi đọc tệp.
foreach ($ten in $capDat.Keys) {
    if ($capDat[$ten] -match "[\r\n]") {
        Write-Host "$ten co ky tu xuong dong. Dan lai, dung copy ca dong." -ForegroundColor Red; exit 1
    }
    if ($capDat[$ten].IndexOfAny([char[]]@("'", '"', '#', '\')) -ge 0) {
        Write-Host "$ten co ky tu ' \" # hoac \ -- script nay khong dat duoc an toan." -ForegroundColor Red
        Write-Host "Dung lai va kiem tra lai cau hinh." -ForegroundColor Yellow; exit 1
    }
}

Write-Host ""
Write-Host "Se dat: $($capDat.Keys -join ', ')" -ForegroundColor Yellow

# Tệp tạm được dọn sau khi đặt secret.
$tam = Join-Path $env:TEMP ("vnp_" + [guid]::NewGuid().ToString('N') + ".env")
try {
    $noiDung = ($capDat.Keys | ForEach-Object { "$_=$($capDat[$_])" }) -join "`n"
    # Dùng UTF-8 không BOM để tên biến đầu tiên được đọc đúng.
    [IO.File]::WriteAllText($tam, $noiDung + "`n", (New-Object Text.UTF8Encoding $false))

    Write-Host "Dang gui len Supabase..." -ForegroundColor Cyan
    & $supabase secrets set --env-file $tam --workdir $repo --yes
    if ($LASTEXITCODE -ne 0) {
        Write-Host "supabase bao loi (exit $LASTEXITCODE). Chua chac da dat duoc." -ForegroundColor Red
    }
} finally {
    if (Test-Path $tam) {
        # Ghi đè nội dung nhạy cảm trước khi xóa tệp.
        try { [IO.File]::WriteAllText($tam, ('0' * 512)) } catch {}
        Remove-Item $tam -Force -ErrorAction SilentlyContinue
    }
}
if (Test-Path $tam) {
    Write-Host "CANH BAO: khong xoa duoc file tam $tam -- xoa tay ngay." -ForegroundColor Red
}

# Đối chiếu mã băm để kiểm tra máy chủ đã nhận đúng giá trị.
Write-Host ""
Write-Host "Dang doc lai digest tu server de doi chieu..." -ForegroundColor Cyan
$eapCu = $ErrorActionPreference
$ErrorActionPreference = 'Continue'
try   { $all = & $supabase secrets list --workdir $repo --output-format json 2>&1 | ForEach-Object { "$_" } }
catch { $all = @() }
finally { $ErrorActionPreference = $eapCu }

$live = @{}
foreach ($dong in $all) {
    foreach ($m in [regex]::Matches($dong, '"name":"(?<n>[A-Z0-9_]+)","value":"(?<v>[a-f0-9]{64})"')) {
        $live[$m.Groups['n'].Value] = $m.Groups['v'].Value
    }
}
if ($live.Count -eq 0) {
    foreach ($dong in $all) {
        if ($dong -match '^\s*([A-Z][A-Z0-9_]*)\s*\|\s*([a-f0-9]{64})\s*$') { $live[$Matches[1]] = $Matches[2] }
    }
}

if ($live.Count -eq 0) {
    Write-Host "Khong doc duoc lai danh sach secret -- CHUA kiem chung duoc." -ForegroundColor Red
    Write-Host "Chay: powershell -ExecutionPolicy Bypass -File C:\shopflow-vn\scripts\kiem_secret.ps1" -ForegroundColor Yellow
    exit 1
}

$loi = 0
foreach ($ten in $capDat.Keys) {
    if (-not $live.ContainsKey($ten)) {
        Write-Host "  $ten : khong thay tren server -- KHONG dat duoc." -ForegroundColor Red; $loi++; continue
    }
    if ((Get-Sha256Hex $capDat[$ten]) -eq $live[$ten]) {
        Write-Host "  $ten : KHOP. Server dang giu dung gia tri vua nhap." -ForegroundColor Green
    } else {
        Write-Host "  $ten : KHAC NHAU -- server giu gia tri khac. Chua xong." -ForegroundColor Red; $loi++
    }
}

$capDat.Clear(); $sec = $null; Remove-Variable sec, capDat -ErrorAction SilentlyContinue
[GC]::Collect()

Write-Host ""
if ($loi -eq 0) {
    Write-Host "Xong. Edge Function doc secret luc chay nen KHONG can deploy lai." -ForegroundColor Cyan
    Write-Host "Buoc tiep: dat mot don VNPay MOI tu app." -ForegroundColor Cyan
} else {
    Write-Host "Con $loi muc chua dung. Dung dat don moi cho toi khi sua xong." -ForegroundColor Red
    exit 1
}
