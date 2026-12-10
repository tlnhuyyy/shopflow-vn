<#
Cấu hình Supabase và VNPay cho dự án.
Secret được chuyển đến Supabase CLI. Lệnh SQL tạo lịch cron được in ra để dán thủ công.

  .\scripts\setup_supabase.ps1 -ProjectRef abcdefghijklmnop
  .\scripts\setup_supabase.ps1 -ProjectRef abcdefghijklmnop -SkipFunctions
#>

[CmdletBinding()]
param(
  # 20 ký tự trong URL dự án: https://<ProjectRef>.supabase.co
  [Parameter(Mandatory = $true)]
  [ValidatePattern('^[a-z]{20}$')]
  [string]$ProjectRef,

  # Bỏ qua khâu deploy Edge Function (dùng khi chỉ muốn chạy migration).
  [switch]$SkipFunctions,

  # Bỏ qua khâu đặt secret (dùng khi đã đặt từ lần trước).
  [switch]$SkipSecrets,

  # Đường dẫn supabase.exe. Mặc định dò theo thứ tự: PATH, C:\dev\supabase\bin.
  [string]$SupabaseExe
)

$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest

function Write-Step  { param($m) Write-Host ""; Write-Host "==> $m" -ForegroundColor Cyan }
function Write-Ok    { param($m) Write-Host "    [OK] $m" -ForegroundColor Green }
function Write-Warn2 { param($m) Write-Host "    [!]  $m" -ForegroundColor Yellow }

function Invoke-Supabase {
  param([string[]]$Args, [string]$What)
  Write-Host "    > supabase $($Args -join ' ')" -ForegroundColor DarkGray
  & $script:Sb @Args
  if ($LASTEXITCODE -ne 0) {
    throw "Bước '$What' thất bại (exit $LASTEXITCODE). Script dừng — KHÔNG chạy tiếp các bước sau."
  }
}

# Kiểm tra công cụ

Write-Step "Kiểm tra tiền đề"

$repoRoot = Split-Path -Parent $PSScriptRoot
if (-not (Test-Path (Join-Path $repoRoot 'supabase\config.toml'))) {
  throw "Không thấy supabase\config.toml. Hãy chạy script từ trong repo: .\scripts\setup_supabase.ps1"
}
Set-Location $repoRoot
Write-Ok "Thư mục repo: $repoRoot"

if (-not $SupabaseExe) {
  $cand = @()
  $onPath = Get-Command supabase -ErrorAction SilentlyContinue
  if ($onPath) { $cand += $onPath.Source }
  $cand += 'C:\dev\supabase\bin\supabase.exe'
  $SupabaseExe = $cand | Where-Object { $_ -and (Test-Path $_) } | Select-Object -First 1
}
if (-not $SupabaseExe) {
  throw "Không tìm thấy supabase.exe. Tải tại https://github.com/supabase/cli/releases rồi truyền -SupabaseExe <đường dẫn>."
}
$script:Sb = $SupabaseExe
$ver = & $script:Sb --version
Write-Ok "Supabase CLI $ver tại $script:Sb"

$migDir = Join-Path $repoRoot 'supabase\migrations'
$migs = Get-ChildItem $migDir -Filter '*.sql' | Sort-Object Name
if ($migs.Count -eq 0) { throw "Thư mục $migDir không có migration nào." }
Write-Ok "$($migs.Count) migration, sẽ chạy theo thứ tự: $(($migs | ForEach-Object { $_.Name -replace '_.*$','' }) -join ', ')"


Write-Step "Đăng nhập Supabase"
Write-Warn2 "Lệnh sau mở trình duyệt. Script này KHÔNG tạo tài khoản hộ bạn —"
Write-Warn2 "hãy tạo trước tại https://supabase.com/dashboard nếu chưa có."
Invoke-Supabase @('login') 'supabase login'
Write-Ok "Đã đăng nhập"


Write-Step "Liên kết dự án $ProjectRef"
Invoke-Supabase @('link', '--project-ref', $ProjectRef) 'supabase link'
Write-Ok "Đã liên kết"

# Tạo extension trước khi chạy migration.

Write-Step "Bật extension trong schema 'extensions'"
Write-Warn2 "Migration tham chiếu pg_trgm và unaccent trong schema 'extensions'."
Write-Warn2 "Nếu bước db push dưới đây báo thiếu extension, hãy dán đoạn này vào SQL Editor rồi chạy lại:"
@'
    create schema if not exists extensions;
    create extension if not exists pg_trgm   with schema extensions;
    create extension if not exists unaccent  with schema extensions;
    create extension if not exists pg_net    with schema extensions;
'@ | Write-Host -ForegroundColor DarkGray


Write-Step "Chạy migration (supabase db push)"
Write-Warn2 "Đây là 6 migration. Bốn cái đầu đã áp lên dự án thật ngày 24/11/2026; 0005 và 0006 là bản vá năm lỗi mất tiền và CHƯA áp. Nếu văng, lỗi nằm ở SQL, không phải ở script."
Invoke-Supabase @('db', 'push', '--remote') 'supabase db push --remote'
Write-Ok "Migration đã áp dụng"


$reconcileSecret = $null

if ($SkipSecrets) {
  Write-Step "Bỏ qua khâu secret (-SkipSecrets)"
} else {
  Write-Step "Đặt secret cho Edge Function"
  Write-Host "    Lấy TmnCode và HashSecret tại http://sandbox.vnpayment.vn/devreg/" -ForegroundColor DarkGray
  Write-Host "    Hai giá trị dưới đây KHÔNG hiện trên màn hình và không được ghi ra đĩa." -ForegroundColor DarkGray

  $tmnSecure  = Read-Host "    vnp_TmnCode"    -AsSecureString
  $hashSecure = Read-Host "    vnp_HashSecret" -AsSecureString

  function ConvertFrom-SecureStringPlain {
    param([System.Security.SecureString]$S)
    $b = [Runtime.InteropServices.Marshal]::SecureStringToBSTR($S)
    try { [Runtime.InteropServices.Marshal]::PtrToStringBSTR($b) }
    finally { [Runtime.InteropServices.Marshal]::ZeroFreeBSTR($b) }
  }

  $tmn  = ConvertFrom-SecureStringPlain $tmnSecure
  $hash = ConvertFrom-SecureStringPlain $hashSecure
  if ([string]::IsNullOrWhiteSpace($tmn) -or [string]::IsNullOrWhiteSpace($hash)) {
    throw "TmnCode và HashSecret không được để trống."
  }

  # Tạo RECONCILE_SECRET từ 32 byte ngẫu nhiên để xác thực lượt gọi vnpay-reconcile.
  $bytes = New-Object byte[] 32
  [Security.Cryptography.RandomNumberGenerator]::Create().GetBytes($bytes)
  $reconcileSecret = -join ($bytes | ForEach-Object { $_.ToString('x2') })

  # VNPay dùng IP này để ghi log yêu cầu QUERYDR.
  $reconcileIp = '127.0.0.1'

  $base = "https://$ProjectRef.supabase.co/functions/v1"
  Invoke-Supabase @(
    'secrets', 'set',
    "VNP_TMN_CODE=$tmn",
    "VNP_HASH_SECRET=$hash",
    "VNP_PAY_URL=https://sandbox.vnpayment.vn/paymentv2/vpcpay.html",
    "VNP_RETURN_URL=$base/vnpay-return",
    "VNP_QUERY_URL=https://sandbox.vnpayment.vn/merchant_webapi/api/transaction",
    "RECONCILE_SECRET=$reconcileSecret",
    "VNP_RECONCILE_IP=$reconcileIp"
  ) 'supabase secrets set'

  $tmn = $null; $hash = $null
  Write-Ok "Đã đặt 7 secret"
}


if ($SkipFunctions) {
  Write-Step "Bỏ qua khâu deploy (-SkipFunctions)"
} else {
  Write-Step "Deploy 5 Edge Function"
  foreach ($fn in @('create-payment', 'retry-payment', 'vnpay-ipn', 'vnpay-return', 'vnpay-reconcile')) {
    Invoke-Supabase @('functions', 'deploy', $fn) "deploy $fn"
    Write-Ok $fn
  }
}


Write-Step "Ba việc cuối, không tự động hoá được"

Write-Host ""
Write-Host "  (1) IPN URL — dán vào cổng quản trị terminal sandbox VNPay" -ForegroundColor White
Write-Host "      https://sandbox.vnpayment.vn/merchantv2/Account/TerminalEdit.htm" -ForegroundColor DarkGray
Write-Host "      https://$ProjectRef.supabase.co/functions/v1/vnpay-ipn" -ForegroundColor Yellow

Write-Host ""
Write-Host "  (2) Lịch đối soát — dán vào SQL Editor của dự án" -ForegroundColor White
if ($reconcileSecret) {
  Write-Host "      Đoạn SQL dưới đây CÓ CHỨA RECONCILE_SECRET. Nó chỉ hiện ở đây," -ForegroundColor DarkGray
  Write-Host "      không được ghi ra tệp nào. Dán xong thì xoá khỏi màn hình." -ForegroundColor DarkGray
  Write-Host ""
  Write-Host @"
      create extension if not exists pg_net with schema extensions;

      select cron.schedule(
        'shopflow-vnpay-reconcile',
        '*/5 * * * *',
        `$job`$
          select net.http_post(
            url     := 'https://$ProjectRef.supabase.co/functions/v1/vnpay-reconcile',
            headers := jsonb_build_object('x-reconcile-secret', '$reconcileSecret')
          );
        `$job`$
      );
"@ -ForegroundColor Yellow
} else {
  Write-Warn2 "Đã bỏ qua khâu secret nên không có RECONCILE_SECRET để in. Chạy lại không kèm -SkipSecrets, hoặc tự dán secret vào đoạn cron trong supabase/README.md mục 4."
}

Write-Host ""
Write-Host "  (3) Chạy app — anon key lấy ở Settings > API của dự án" -ForegroundColor White
Write-Host "      flutter run -d <device> ``" -ForegroundColor Yellow
Write-Host "        --dart-define=SUPABASE_URL=https://$ProjectRef.supabase.co ``" -ForegroundColor Yellow
Write-Host "        --dart-define=SUPABASE_ANON_KEY=<anon key>" -ForegroundColor Yellow

Write-Host ""
Write-Step "Xong phần tự động hoá được"
Write-Warn2 "Chưa có giao dịch thật nào chạy. Thẻ thử NCB: 9704198526191432198 / NGUYEN VAN A / 07/15 / OTP 123456."
Write-Warn2 "Sau giao dịch đầu tiên, soi bảng payments, orders và payment_reconciliations trước khi tin là đã chạy đúng."
