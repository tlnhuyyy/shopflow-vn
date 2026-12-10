<#
Chạy các bước kiểm chứng theo thứ tự và dừng khi có lỗi.

  .\scripts\kiem_chung_tat_ca.ps1
  .\scripts\kiem_chung_tat_ca.ps1 -BoQuaFlutter
#>

[CmdletBinding()]
param(
  [switch]$BoQuaFlutter,
  [string]$FlutterExe = 'C:\dev\flutter\bin\flutter.bat',
  [string]$DenoExe    = 'C:\dev\deno\deno.exe',
  [string]$JavaHome   = 'C:\dev\jdk\jdk-17.0.21.1+2'
)

Set-StrictMode -Version Latest
$repoRoot = Split-Path -Parent $PSScriptRoot
Set-Location $repoRoot

$ketQua = @()
$soDo   = 0

function Chay-Cong {
  param([int]$So, [string]$Ten, [scriptblock]$Lenh, [switch]$BoQua, [string]$LyDoBoQua)

  if ($BoQua) {
    Write-Host ("[{0}] {1} — BỎ QUA: {2}" -f $So, $Ten, $LyDoBoQua) -ForegroundColor DarkGray
    $script:ketQua += [pscustomobject]@{ So = $So; Ten = $Ten; TrangThai = 'BỎ QUA' }
    return
  }

  Write-Host ""
  Write-Host ("===== [{0}] {1} =====" -f $So, $Ten) -ForegroundColor Cyan
  & $Lenh
  $ma = $LASTEXITCODE
  if ($ma -eq 0) {
    Write-Host ("[{0}] XANH" -f $So) -ForegroundColor Green
    $script:ketQua += [pscustomobject]@{ So = $So; Ten = $Ten; TrangThai = 'XANH' }
  } else {
    Write-Host ("[{0}] ĐỎ (exit {1})" -f $So, $ma) -ForegroundColor Red
    $script:ketQua += [pscustomobject]@{ So = $So; Ten = $Ten; TrangThai = "ĐỎ (exit $ma)" }
    $script:soDo += 1
  }
}

# Các bước Flutter cần JAVA_HOME để chạy công cụ Android.
$coFlutter = (-not $BoQuaFlutter) -and (Test-Path $FlutterExe)
if ($coFlutter -and (Test-Path $JavaHome)) {
  $env:JAVA_HOME = $JavaHome
  $env:PATH      = "$JavaHome\bin;$env:PATH"
}

Chay-Cong 3 'Hợp đồng mã lỗi (SQL -> Edge -> UI)' { node supabase/tests/verify_error_contract.mjs }
Chay-Cong 4 'Khớp schema (đọc file SQL)'          { node supabase/tests/verify_schema.mjs }
Chay-Cong 5 'Từ vựng SQL'                          { node supabase/tests/verify_sql_lexical.mjs }

$coDeno = Test-Path $DenoExe
Chay-Cong 6 'Ký URL VNPay (33 ca)' { & $DenoExe run --allow-read supabase/tests/verify_vnpay.mts } `
  -BoQua:(-not $coDeno) -LyDoBoQua "không thấy $DenoExe"
Chay-Cong 7 'Chữ ký + đối soát (63 ca)' { & $DenoExe test --allow-read supabase/tests/ } `
  -BoQua:(-not $coDeno) -LyDoBoQua "không thấy $DenoExe"

# Lần đầu cần cài gói npm cho bước kiểm tra SQL.
Chay-Cong 8 'Chạy 6 migration trên PostgreSQL thật (PGlite)' {
  Push-Location supabase/tests/pg
  try {
    if (-not (Test-Path node_modules)) {
      Write-Host "    (lần đầu: đang tải PGlite...)" -ForegroundColor DarkGray
      npm install --no-audit --no-fund --silent | Out-Null
    }
    node run_migrations.mjs ../../..
  } finally { Pop-Location }
}

# Bước này gọi các hàm PL/pgSQL sau khi tạo chúng.
Chay-Cong 9 'Gọi thật đường đặt hàng và đường đối soát (PGlite)' {
  Push-Location supabase/tests/pg
  try {
    if (-not (Test-Path node_modules)) {
      npm install --no-audit --no-fund --silent | Out-Null
    }
    node smoke.mjs ../../..
  } finally { Pop-Location }
}

Chay-Cong 1 'Phân tích tĩnh Dart (chỉ lỗi cứng)' { & $FlutterExe analyze --no-fatal-infos --no-fatal-warnings } `
  -BoQua:(-not $coFlutter) -LyDoBoQua 'bỏ qua theo yêu cầu, hoặc không thấy flutter'
Chay-Cong 2 'Widget test'          { & $FlutterExe test } `
  -BoQua:(-not $coFlutter) -LyDoBoQua 'bỏ qua theo yêu cầu, hoặc không thấy flutter'

Write-Host ""
Write-Host "================ TỔNG KẾT ================" -ForegroundColor Cyan
$ketQua | Sort-Object So | Format-Table -AutoSize So, Ten, TrangThai | Out-String | Write-Host

if ($soDo -gt 0) {
  Write-Host "$soDo cổng ĐỎ." -ForegroundColor Red
  exit 1
}

$boQua = @($ketQua | Where-Object { $_.TrangThai -eq 'BỎ QUA' }).Count
if ($boQua -gt 0) {
  Write-Host "Các cổng đã chạy đều xanh, nhưng $boQua cổng BỊ BỎ QUA — đừng báo cáo là 'tất cả xanh'." -ForegroundColor Yellow
  exit 0
}

Write-Host "Cả chín cổng xanh." -ForegroundColor Green
Write-Host "Nhắc lại cho đúng: điều này KHÔNG có nghĩa app thanh toán được." -ForegroundColor Yellow
Write-Host "4 migration ĐÃ chạy trên một dự án Supabase thật (24/11/2026); migration 0005 và 0006 thì CHƯA." -ForegroundColor Yellow
Write-Host "CHƯA có Edge Function nào được deploy và CHƯA có giao dịch VNPay thật nào." -ForegroundColor Yellow
exit 0
