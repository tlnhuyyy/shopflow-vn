# So mã băm SHA-256 với Supabase để kiểm tra secret. Giá trị gốc giữ trên máy.

$ErrorActionPreference = 'Stop'
$supabase = 'C:\dev\supabase\bin\supabase.exe'
$repo     = 'C:\shopflow-vn'

function Get-Sha256Hex([string]$text) {
    $sha = [System.Security.Cryptography.SHA256]::Create()
    try {
        $bytes = [Text.Encoding]::UTF8.GetBytes($text)
        return ([BitConverter]::ToString($sha.ComputeHash($bytes))).Replace('-','').ToLower()
    } finally { $sha.Dispose() }
}

Write-Host "Dang doc digest tu Supabase..." -ForegroundColor Cyan
if (-not (Test-Path $supabase)) {
    Write-Host "Khong thay supabase.exe o $supabase" -ForegroundColor Red; exit 1
}

# Yêu cầu định dạng JSON để CLI không tự in bảng khi chạy trong console.
$eapCu = $ErrorActionPreference
$ErrorActionPreference = 'Continue'   # PowerShell 5.1 có thể biến stderr của lệnh ngoài thành NativeCommandError.
try   { $all = & $supabase secrets list --workdir $repo --output-format json 2>&1 | ForEach-Object { "$_" } }
catch { $all = @("(loi khi chay supabase: $($_.Exception.Message))") }
finally { $ErrorActionPreference = $eapCu }

$live = @{}

foreach ($dong in $all) {
    foreach ($m in [regex]::Matches($dong, '"name":"(?<n>[A-Z0-9_]+)","value":"(?<v>[a-f0-9]{64})","updated_at":"(?<u>[^"]+)"')) {
        $live[$m.Groups['n'].Value] = @{ digest = $m.Groups['v'].Value; updated = $m.Groups['u'].Value }
    }
}

# Đọc bảng tên và mã băm nếu CLI không trả JSON.
if ($live.Count -eq 0) {
    foreach ($dong in $all) {
        if ($dong -match '^\s*([A-Z][A-Z0-9_]*)\s*\|\s*([a-f0-9]{64})\s*$') {
            $live[$Matches[1]] = @{ digest = $Matches[2]; updated = '(bang ke khong kem dau thoi gian)' }
        }
    }
}

if ($live.Count -eq 0) {
    Write-Host "Khong doc duoc danh sach secret. Nguyen van output cua supabase:" -ForegroundColor Red
    $all | ForEach-Object { Write-Host "  | $_" -ForegroundColor DarkGray }
    Write-Host "Neu thay 'not logged in' hoac 'Access token': chay 'supabase login'." -ForegroundColor Yellow
    exit 1
}
Write-Host "Doc duoc $($live.Count) secret." -ForegroundColor DarkGray

function Read-Kin([string]$loi) {
    # Ẩn giá trị đang nhập.
    $ss = Read-Host $loi -AsSecureString
    $bstr = [Runtime.InteropServices.Marshal]::SecureStringToBSTR($ss)
    try { return [Runtime.InteropServices.Marshal]::PtrToStringBSTR($bstr) }
    finally { [Runtime.InteropServices.Marshal]::ZeroFreeBSTR($bstr) }
}

function Compare-One([string]$bien, [string]$nhan, [bool]$che = $true) {
    if (-not $live.ContainsKey($bien)) {
        Write-Host "  $bien chua duoc dat tren Supabase." -ForegroundColor Red; return
    }
    Write-Host ""
    Write-Host "--- $bien ---" -ForegroundColor Yellow
    Write-Host "  Sua lan cuoi: $($live[$bien].updated)"
    $nhap = if ($che) { Read-Kin "  $nhan (go xong bam Enter; man hinh khong hien gi)" }
            else { Read-Host "  $nhan (bo trong de bo qua)" }
    if ([string]::IsNullOrEmpty($nhap)) { Write-Host "  (bo qua)"; return }

    $hex = Get-Sha256Hex $nhap
    if ($hex -eq $live[$bien].digest) {
        Write-Host "  KHOP. Gia tri tren Supabase dung bang gia tri vua nhap." -ForegroundColor Green
    } else {
        Write-Host "  KHAC NHAU. Supabase dang giu mot gia tri khac." -ForegroundColor Red
        $trim = Get-Sha256Hex $nhap.Trim()
        if ($trim -eq $live[$bien].digest) {
            Write-Host "  (Luu y: KHOP neu bo khoang trang thua o dau/cuoi gia tri vua nhap.)" -ForegroundColor DarkYellow
        }
    }
}

Write-Host ""
Write-Host "Nhap gia tri lay tu cong VNPay. Khong gia tri nao duoc in ra man hinh." -ForegroundColor Cyan
Compare-One 'VNP_TMN_CODE'    'Dan Ma website (vd ZKP9KF43)' $false
Compare-One 'VNP_HASH_SECRET' 'Dan Secret Key' $true
Write-Host ""
Write-Host "Xong. Khong co gia tri nao duoc ghi ra dia hay gui di dau." -ForegroundColor Cyan
