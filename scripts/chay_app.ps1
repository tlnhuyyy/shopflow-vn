# Lần đầu, script lưu anon key trong scripts\.anon_key để dùng lại.
# Chạy: powershell -ExecutionPolicy Bypass -File C:\shopflow-vn\scripts\chay_app.ps1
# Thêm -DoiKey để nhập lại khóa. Chỉ dùng anon key hoặc publishable key.
[CmdletBinding()]
param(
  [string] $Device = 'emulator-5554',
  [string] $Avd    = 'shopflow',
  [switch] $DoiKey,
  [switch] $KhongBatEmulator
)

$ErrorActionPreference = 'Stop'

$SUPABASE_URL = 'https://gqrpzmwyfyzzxuucmikf.supabase.co'
$FLUTTER      = 'C:\dev\flutter\bin\flutter.bat'
$ADB          = 'C:\dev\android-sdk\platform-tools\adb.exe'
$EMULATOR     = 'C:\dev\android-sdk\emulator\emulator.exe'

$repoRoot = Split-Path -Parent $PSScriptRoot
$keyFile  = Join-Path $PSScriptRoot '.anon_key'

function Stop-Voi([string] $msg) {
  Write-Host ''
  Write-Host "LOI: $msg" -ForegroundColor Red
  exit 1
}

foreach ($t in @($FLUTTER, $ADB)) {
  if (-not (Test-Path -LiteralPath $t)) { Stop-Voi "Khong thay $t" }
}

function Test-AnonKey([string] $k) {
  if ([string]::IsNullOrWhiteSpace($k)) { return 'Key rong.' }
  $k = $k.Trim()
  if ($k -match '\s') { return 'Key co dau cach -- co phai da dan ca cau lenh khong?' }
  if ($k.StartsWith('sb_secret_')) { return 'DAY LA SECRET KEY. Tuyet doi khong dua vao app.' }
  if ($k.Length -lt 40)            { return "Key chi dai $($k.Length) ky tu -- qua ngan." }
  if ($k.StartsWith('eyJ')) {
    # Với JWT, trường role trong payload phải là anon.
    $parts = $k.Split('.')
    if ($parts.Count -ne 3) { return 'Bat dau bang eyJ nhung khong phai JWT 3 phan.' }
    $p = $parts[1].Replace('-', '+').Replace('_', '/')
    while ($p.Length % 4 -ne 0) { $p += '=' }
    try {
      $json = [System.Text.Encoding]::UTF8.GetString([System.Convert]::FromBase64String($p))
    } catch { return 'Khong giai ma duoc phan payload cua JWT.' }
    if ($json -match '"role"\s*:\s*"service_role"') {
      return 'DAY LA SERVICE_ROLE KEY. Tuyet doi khong dua vao app.'
    }
    if ($json -notmatch '"role"\s*:\s*"anon"') {
      return 'JWT nay khong co role = anon.'
    }
    return $null
  }
  if ($k.StartsWith('sb_publishable_')) { return $null }
  return 'Khong phai anon key (phai bat dau eyJ hoac sb_publishable_).'
}

if ($DoiKey -and (Test-Path -LiteralPath $keyFile)) {
  Remove-Item -LiteralPath $keyFile -Force
  Write-Host 'Da xoa key cu.' -ForegroundColor Yellow
}

if (-not (Test-Path -LiteralPath $keyFile)) {
  Write-Host ''
  Write-Host '--- Chua co anon key. Lay o: Dashboard > Project Settings > API Keys ---'
  Write-Host '    Copy Publishable key, hoac View legacy API keys > anon.'
  Write-Host '    CHI DAN KEY, dung dan ca cau lenh flutter.'
  Write-Host ''
  $nhap = Read-Host 'Dan anon key'
  $loi  = Test-AnonKey $nhap
  if ($loi) { Stop-Voi $loi }
  # Ghi khóa ASCII không BOM để ReadAllText đọc lại đúng.
  [System.IO.File]::WriteAllText($keyFile, $nhap.Trim(), (New-Object System.Text.ASCIIEncoding))
  Write-Host "Da luu vao $keyFile (file nay da duoc gitignore)." -ForegroundColor Green
}

$anonKey = ([System.IO.File]::ReadAllText($keyFile)).Trim()
$loi = Test-AnonKey $anonKey
if ($loi) { Stop-Voi "Key da luu khong dung: $loi  --  chay lai voi -DoiKey" }
Write-Host "Anon key: OK, dai $($anonKey.Length) ky tu." -ForegroundColor Green

function Get-TrangThaiThietBi([string] $serial) {
  $dong = & $ADB devices | Where-Object { $_ -match "^$([regex]::Escape($serial))\s" }
  if (-not $dong) { return $null }
  return ($dong -split '\s+')[1]
}

$trangThai = Get-TrangThaiThietBi $Device

if ($trangThai -ne 'device' -and -not $KhongBatEmulator) {
  if (-not (Test-Path -LiteralPath $EMULATOR)) { Stop-Voi "Khong thay $EMULATOR" }
  Write-Host "Chua thay $Device. Dang bat emulator '$Avd'..." -ForegroundColor Yellow
  $env:ANDROID_HOME     = 'C:\dev\android-sdk'
  $env:ANDROID_SDK_ROOT = 'C:\dev\android-sdk'
  Start-Process -FilePath $EMULATOR `
                -ArgumentList @('-avd', $Avd, '-no-snapshot-load') `
                -WorkingDirectory (Split-Path -Parent $EMULATOR) | Out-Null

  $xong = $false
  for ($i = 1; $i -le 60; $i++) {
    Start-Sleep -Seconds 5
    if ((Get-TrangThaiThietBi $Device) -eq 'device') {
      $boot = (((& $ADB -s $Device shell getprop sys.boot_completed) -join '') -replace '\s', '')
      if ($boot -eq '1') { $xong = $true; break }
    }
    if ($i % 6 -eq 0) { Write-Host "  ...cho boot ($($i * 5)s)" }
  }
  if (-not $xong) { Stop-Voi "Emulator khong boot xong sau 5 phut." }
  Write-Host 'Emulator da boot xong.' -ForegroundColor Green
}
elseif ($trangThai -ne 'device') {
  Stop-Voi "Khong thay $Device dang chay (va -KhongBatEmulator da bat)."
}
else {
  Write-Host "Thiet bi ${Device}: san sang." -ForegroundColor Green
}

Write-Host ''
Write-Host "flutter run -d $Device  (key truyen qua --dart-define, khong vao source)" -ForegroundColor Cyan
Write-Host ''

Push-Location $repoRoot
try {
  & $FLUTTER run -d $Device `
      "--dart-define=SUPABASE_URL=$SUPABASE_URL" `
      "--dart-define=SUPABASE_ANON_KEY=$anonKey"
  $ma = $LASTEXITCODE
} finally {
  Pop-Location
}

Write-Host ''
if ($ma -eq 0) {
  Write-Host 'flutter run ket thuc binh thuong.' -ForegroundColor Green
} else {
  Write-Host "flutter run thoat voi ma $ma." -ForegroundColor Yellow
}
exit $ma
