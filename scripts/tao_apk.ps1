# Tạo APK release, kiểm chữ ký và chép vào thư mục dist.
# Chạy: powershell -ExecutionPolicy Bypass -File C:\shopflow-vn\scripts\tao_apk.ps1
# Thêm -LamLaiKey để tạo lại key.properties.
[CmdletBinding()]
param(
  [switch] $LamLaiKey,
  # Đổi tên kho khóa cũ trước khi tạo kho mới.
  [switch] $TaoKhoMoi
)

$ErrorActionPreference = 'Stop'

$SUPABASE_URL = 'https://gqrpzmwyfyzzxuucmikf.supabase.co'
$FLUTTER      = 'C:\dev\flutter\bin\flutter.bat'
$APKSIGNER    = 'C:\dev\android-sdk\build-tools\35.0.0\apksigner.bat'

$repoRoot  = Split-Path -Parent $PSScriptRoot
$anonFile  = Join-Path $PSScriptRoot '.anon_key'
$propsFile = Join-Path $repoRoot 'android\key.properties'
$jksFile   = Join-Path $repoRoot 'my-release-key.jks'
$apkOut    = Join-Path $repoRoot 'build\app\outputs\flutter-apk\app-release.apk'
$distDir   = Join-Path $repoRoot 'dist'

function Stop-Voi([string] $msg) {
  Write-Host ''
  Write-Host "LOI: $msg" -ForegroundColor Red
  exit 1
}

function Get-KeyTool {
  if ($env:JAVA_HOME) {
    $p = Join-Path $env:JAVA_HOME 'bin\keytool.exe'
    if (Test-Path -LiteralPath $p) { return $p }
  }
  $c = Get-Command keytool -ErrorAction SilentlyContinue
  if ($c) { return $c.Source }
  $as = 'C:\Program Files\Android\Android Studio\jbr\bin\keytool.exe'
  if (Test-Path -LiteralPath $as) { return $as }
  return $null
}

# Chuỗi mật khẩu chỉ được dùng trong tiến trình này.
function ConvertFrom-Bimat([Security.SecureString] $s) {
  $b = [Runtime.InteropServices.Marshal]::SecureStringToBSTR($s)
  try { return [Runtime.InteropServices.Marshal]::PtrToStringBSTR($b) }
  finally { [Runtime.InteropServices.Marshal]::ZeroFreeBSTR($b) }
}

foreach ($t in @($FLUTTER, $APKSIGNER)) {
  if (-not (Test-Path -LiteralPath $t)) { Stop-Voi "Khong thay $t" }
}
if ($TaoKhoMoi) {
  $keytoolMoi = Get-KeyTool
  if (-not $keytoolMoi) { Stop-Voi 'Khong tim thay keytool.exe (JDK).' }
  if (Test-Path -LiteralPath $jksFile) {
    $cu = "$jksFile.cu-" + (Get-Date -Format 'yyyyMMdd-HHmmss')
    Rename-Item -LiteralPath $jksFile -NewName (Split-Path -Leaf $cu)
    Write-Host "Kho cu da doi ten thanh $cu (khong xoa)." -ForegroundColor Yellow
  }
  if (Test-Path -LiteralPath $propsFile) { Remove-Item -LiteralPath $propsFile -Force }
  Write-Host ''
  Write-Host '--- Tao kho khoa moi: DAT MAT KHAU MOI ---' -ForegroundColor Cyan
  Write-Host '    TAT BO GO TIENG VIET (Unikey/EVKey) truoc khi go. Toi thieu 6 ky tu.'
  Write-Host '    Moi ky tu go se hien mot dau *. GHI MAT KHAU RA GIAY.'
  # Read-Host hiện ký tự che khi gõ để dễ nhập lại mật khẩu.
  $mk = $null
  for ($lan = 1; $lan -le 3 -and -not $mk; $lan++) {
    $a = ConvertFrom-Bimat (Read-Host 'Mat khau moi' -AsSecureString)
    $b = ConvertFrom-Bimat (Read-Host 'Go lai mat khau moi' -AsSecureString)
    if ($a.Length -lt 6)      { Write-Host "  Chi co $($a.Length) ky tu, can >= 6. Go lai." -ForegroundColor Yellow }
    elseif ($a -cne $b)       { Write-Host "  Hai lan go KHONG KHOP (lan 1: $($a.Length) ky tu, lan 2: $($b.Length) ky tu). Go lai." -ForegroundColor Yellow }
    else                      { $mk = $a }
    $a = $null; $b = $null
  }
  if (-not $mk) { Stop-Voi 'Go sai 3 lan. Chay lai lenh.' }

  $env:SHOPFLOW_STOREPASS = $mk
  $ErrorActionPreference = 'Continue'
  try {
    $raTao = & $keytoolMoi -genkeypair -keystore $jksFile -storetype PKCS12 -keyalg RSA -keysize 2048 `
        -validity 10000 -alias shopflow -dname 'CN=ShopFlow VN, O=ShopFlow, C=VN' `
        -storepass:env SHOPFLOW_STOREPASS -keypass:env SHOPFLOW_STOREPASS 2>&1 | ForEach-Object { "$_" }
    $maTao = $LASTEXITCODE
  } finally {
    Remove-Item Env:\SHOPFLOW_STOREPASS -ErrorAction SilentlyContinue
    $ErrorActionPreference = 'Stop'
  }
  if ($maTao -ne 0 -or -not (Test-Path -LiteralPath $jksFile)) {
    $raTao | Select-Object -First 5 | ForEach-Object { Write-Host "  $_" }
    Stop-Voi 'keytool khong tao duoc kho khoa moi.'
  }

  # Dùng lại mật khẩu vừa nhập khi ghi key.properties.
  $jksPath = $jksFile.Replace('\', '/')
  $noiDung = "storePassword=$mk`nkeyPassword=$mk`nkeyAlias=shopflow`nstoreFile=$jksPath`n"
  [IO.File]::WriteAllText($propsFile, $noiDung, (New-Object Text.UTF8Encoding($false)))
  $mk = $null; $noiDung = $null
  Write-Host 'Da tao kho khoa moi (alias shopflow) va ghi android\key.properties.' -ForegroundColor Green
}
if (-not (Test-Path -LiteralPath $jksFile)) { Stop-Voi "Khong thay kho khoa $jksFile. Chay lai voi -TaoKhoMoi." }
if (-not (Test-Path -LiteralPath $anonFile)) {
  Stop-Voi 'Chua co scripts\.anon_key. Chay scripts\chay_app.ps1 mot lan de no hoi va luu anon key.'
}
$anonKey = ([IO.File]::ReadAllText($anonFile)).Trim()
if ($anonKey.StartsWith('sb_secret_') -or $anonKey.Length -lt 40) {
  Stop-Voi 'scripts\.anon_key khong phai anon key hop le. Chay chay_app.ps1 -DoiKey.'
}

if ($LamLaiKey -and (Test-Path -LiteralPath $propsFile)) {
  Remove-Item -LiteralPath $propsFile -Force
  Write-Host 'Da xoa key.properties cu.' -ForegroundColor Yellow
}

if (-not (Test-Path -LiteralPath $propsFile)) {
  $keytool = Get-KeyTool
  if (-not $keytool) { Stop-Voi 'Khong tim thay keytool.exe (JDK).' }

  Write-Host ''
  Write-Host '--- Chua co android\key.properties. Tao ngay bay gio. ---' -ForegroundColor Cyan
  Write-Host '    Go mat khau kho khoa my-release-key.jks. Chu se KHONG hien ra.'
  $storePass = ConvertFrom-Bimat (Read-Host 'Mat khau kho khoa (storePassword)' -AsSecureString)
  if ([string]::IsNullOrEmpty($storePass)) { Stop-Voi 'Mat khau rong.' }

  # Truyền mật khẩu bằng biến môi trường để tránh hiện trong dòng lệnh keytool.
  $env:SHOPFLOW_STOREPASS = $storePass
  # Hạ mức xử lý lỗi tạm thời vì PowerShell 5.1 có thể coi cảnh báo của keytool là lỗi dừng.
  $ErrorActionPreference = 'Continue'
  try {
    $ra = & $keytool -list -v -keystore $jksFile -storepass:env SHOPFLOW_STOREPASS 2>&1 | ForEach-Object { "$_" }
    $maKt = $LASTEXITCODE
  } finally {
    Remove-Item Env:\SHOPFLOW_STOREPASS -ErrorAction SilentlyContinue
    $ErrorActionPreference = 'Stop'
  }
  if ($maKt -ne 0) {
    Stop-Voi ('keytool tu choi: sai mat khau kho khoa. Kiem bo go tieng Viet da TAT chua. ' +
              'Quen han mat khau thi chay lai voi -TaoKhoMoi.')
  }

  $aliases = @($ra | Where-Object { $_ -match '^Alias name:\s*(.+)$' } | ForEach-Object { ($_ -replace '^Alias name:\s*', '').Trim() })
  if ($aliases.Count -eq 0) { Stop-Voi 'Khong doc duoc alias trong kho khoa.' }
  $alias = $aliases[0]
  if ($aliases.Count -gt 1) {
    Write-Host "Kho khoa co nhieu alias: $($aliases -join ', ')" -ForegroundColor Yellow
    $chon = Read-Host "Dung alias nao? (Enter = $alias)"
    if ($chon) { $alias = $chon.Trim() }
  }
  Write-Host "Alias: $alias" -ForegroundColor Green

  Write-Host '    Kho khoa kieu PKCS12 thi mat khau khoa = mat khau kho. Thuong cu Enter.'
  $keyPassSec = Read-Host 'Mat khau khoa (keyPassword) - Enter neu giong tren' -AsSecureString
  $keyPass = ConvertFrom-Bimat $keyPassSec
  if ([string]::IsNullOrEmpty($keyPass)) { $keyPass = $storePass }

  # Dùng dấu / vì định dạng .properties hiểu dấu \ là ký tự thoát.
  $jksPath = $jksFile.Replace('\', '/')
  $noiDung = "storePassword=$storePass`nkeyPassword=$keyPass`nkeyAlias=$alias`nstoreFile=$jksPath`n"
  [IO.File]::WriteAllText($propsFile, $noiDung, (New-Object Text.UTF8Encoding($false)))
  $storePass = $null; $keyPass = $null; $noiDung = $null
  Write-Host "Da ghi $propsFile (tep nay da gitignore, KHONG commit)." -ForegroundColor Green
}

Write-Host ''
Write-Host 'flutter build apk --release ... (lan dau mat vai phut)' -ForegroundColor Cyan
if (Test-Path -LiteralPath $apkOut) { Remove-Item -LiteralPath $apkOut -Force }

Push-Location $repoRoot
try {
  & $FLUTTER build apk --release `
      "--dart-define=SUPABASE_URL=$SUPABASE_URL" `
      "--dart-define=SUPABASE_ANON_KEY=$anonKey"
  $ma = $LASTEXITCODE
} finally {
  Pop-Location
}
if ($ma -ne 0) { Stop-Voi "flutter build that bai (ma $ma). Xem log ngay phia tren." }
if (-not (Test-Path -LiteralPath $apkOut)) { Stop-Voi "Build bao xong nhung khong thay $apkOut" }

# Dùng apksigner để phát hiện APK chưa ký dù lệnh build thành công.
Write-Host ''
Write-Host 'Kiem chu ky bang apksigner...' -ForegroundColor Cyan
$ErrorActionPreference = 'Continue'
$kiem = & $APKSIGNER verify --print-certs $apkOut 2>&1 | ForEach-Object { "$_" }
$maKiem = $LASTEXITCODE
$ErrorActionPreference = 'Stop'
$kiem | Where-Object { $_ -match 'Signer #1 certificate (DN|SHA-256)' } | ForEach-Object { Write-Host "  $_" }
if ($maKiem -ne 0 -or -not ($kiem -match 'Signer #1 certificate')) {
  $kiem | Select-Object -First 10 | ForEach-Object { Write-Host "  $_" }
  Stop-Voi 'APK CHUA DUOC KY -> dien thoai se tu choi cai. Gradle khong doc duoc key.properties. Chay lai voi -LamLaiKey.'
}
if ($kiem -match 'CN=Android Debug') {
  Stop-Voi 'APK dang ky bang khoa DEBUG, khong phai my-release-key.jks. Chay lai voi -LamLaiKey.'
}

New-Item -ItemType Directory -Force -Path $distDir | Out-Null
$ten  = 'ShopFlowVN-' + (Get-Date -Format 'yyyyMMdd-HHmm') + '.apk'
$dich = Join-Path $distDir $ten
Copy-Item -LiteralPath $apkOut -Destination $dich -Force
$mb = [math]::Round((Get-Item -LiteralPath $dich).Length / 1MB, 1)

Write-Host ''
Write-Host "XONG. APK da ky, cai duoc:" -ForegroundColor Green
Write-Host "  $dich  ($mb MB)" -ForegroundColor Green
Write-Host ''
Write-Host 'Cai len dien thoai dang cam cap:  adb install -r "<duong dan tren>"'
Write-Host 'Hoac gui file qua Zalo/Drive, mo tren dien thoai, cho phep "cai tu nguon khong xac dinh".'
exit 0
