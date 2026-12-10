<!--
  Trạng thái kiểm chứng của tài liệu này, cập nhật 25/11/2026:

  ĐÃ chạy thật  — 6 migration đã áp lên dự án Supabase thật gqrpzmwyfyzzxuucmikf
                  (supabase db push --remote). Bốn guard chống mất tiền đã kiểm
                  bằng pg_proc.prosrc trên chính server: đều có.
                — 5 Edge Function đã deploy. vnpay-ipn trả HTTP 200 +
                  {"RspCode":"97"} cho một request không chữ ký.
                — 6 migration cũng chạy sạch trên PGlite (cổng 8) và thân hàm
                  được gọi thật ở cổng 9. Xem docs/KIEM_CHUNG.md để biết chỗ mù.

  CHƯA chạy    — Một giao dịch VNPay thật. QUERYDR chưa gọi lần nào.
                — Hai lịch cron chưa đặt lần nào.
                — RLS dưới vai authenticated thật.

  Nên: các đoạn lệnh ở mục 4 và 5 vẫn là lệnh ĐỀ XUẤT, chưa nghiệm thu.
-->
# Thanh toán ShopFlow VN trên Supabase

## 1. Chuẩn bị cơ sở dữ liệu

Tạo dự án Supabase thử nghiệm mới và cài Supabase CLI. Migration khởi tạo lấy schema từ `erd_v4.sql`. Với dự án đã có bảng trùng tên, hãy kiểm kê schema và lập bản chuyển dữ liệu trước khi áp dụng. Migration PayHere dùng `CASCADE`, vì vậy kiểm tra các đối tượng phụ thuộc vào `public.payment_credentials` trước khi chạy trên dự án cũ.

Migration đã bật `pg_trgm` và `unaccent`. Nếu bật trước qua SQL Editor, dùng schema `extensions` để khớp với các tham chiếu trong ERD.

```sql
create schema if not exists extensions;
create extension if not exists pg_trgm with schema extensions;
create extension if not exists unaccent with schema extensions;
```

```sh
supabase login
supabase link --project-ref <project-ref>
supabase db push --remote
```

Nạp danh mục mã hành chính từ nguồn chính thức vào `shipping_areas`, cấu hình `shipping_fees` theo mã tỉnh, và nhập sản phẩm trước khi thử checkout. Để thử Home, nạp banner với vị trí `home` hoặc ID danh mục, dùng đích `store` hoặc `product:<id>` nếu banner có điều hướng, rồi tạo tab kèm các dòng `tab_categories` trỏ đến danh mục hiện có. Mã phường, huyện và tỉnh trên địa chỉ phải khớp với danh mục vùng. Nếu dùng dữ liệu hành chính hai cấp, dùng mã và tên huyện rỗng nhất quán. Bật Realtime cho bảng `public.orders` trong publication `supabase_realtime` nếu app đăng ký thay đổi trạng thái đơn.

Migration 0003 tạo hồ sơ cho tài khoản Auth hiện có và tự tạo hồ sơ khi đăng ký. ACL và trigger bảo vệ vai trò hồ sơ. Để gán quản trị viên đầu tiên, chạy SQL sau bằng SQL Editor với UUID lấy từ Auth.

```sql
-- Chỉ chạy UPDATE sau cho tài khoản quản trị đầu tiên.
update public.profiles
set role = 'admin'
where id = '<uuid-tai-khoan-auth>'::uuid;
```

## 2. Cấu hình sandbox VNPay

Đăng ký tại [sandbox VNPay](http://sandbox.vnpayment.vn/devreg/) để nhận `vnp_TmnCode` và `vnp_HashSecret`. Thay các giá trị mẫu dưới đây. Supabase hosted cung cấp `SUPABASE_URL`, `SUPABASE_ANON_KEY` và `SUPABASE_SERVICE_ROLE_KEY` cho Edge Functions. Giữ khóa backend và khóa VNPay trong môi trường server.

```sh
supabase secrets set VNP_TMN_CODE=... VNP_HASH_SECRET=... VNP_RETURN_URL=... VNP_PAY_URL=...
```

Đối soát chủ động cần thêm ba secret. `RECONCILE_SECRET` tự sinh, đây là thứ duy nhất chặn người lạ gọi `vnpay-reconcile`.

```sh
supabase secrets set VNP_QUERY_URL=... RECONCILE_SECRET=... VNP_RECONCILE_IP=...
```

| Secret | Giá trị sandbox |
| --- | --- |
| `VNP_TMN_CODE` | Mã terminal nhận từ VNPay |
| `VNP_HASH_SECRET` | Khóa ký của terminal |
| `VNP_PAY_URL` | `https://sandbox.vnpayment.vn/paymentv2/vpcpay.html` |
| `VNP_RETURN_URL` | `https://<project-ref>.supabase.co/functions/v1/vnpay-return` hoặc URL tương ứng trên custom domain |
| `VNP_QUERY_URL` | `https://sandbox.vnpayment.vn/merchant_webapi/api/transaction` |
| `RECONCILE_SECRET` | Chuỗi ngẫu nhiên tự sinh, dùng cho header `x-reconcile-secret` |
| `VNP_RECONCILE_IP` | Địa chỉ IP gửi kèm khi hỏi QUERYDR |

```sh
supabase functions deploy create-payment
supabase functions deploy retry-payment
supabase functions deploy vnpay-ipn
supabase functions deploy vnpay-return
supabase functions deploy vnpay-reconcile
```

Trong [cổng quản trị terminal sandbox](https://sandbox.vnpayment.vn/merchantv2/Account/TerminalEdit.htm), đặt IPN URL thành `https://<project-ref>.supabase.co/functions/v1/vnpay-ipn`. Edge Function đã có URL public nên không cần ngrok. `create-payment` kiểm tra JWT người dùng trong handler qua Supabase Auth. IPN và Return xác thực HMAC-SHA512 và mã terminal.

Thẻ thử thành công của ngân hàng **NCB** có số `9704198526191432198`, tên `NGUYEN VAN A`, ngày phát hành `07/15`, OTP `123456`. Dùng trên sandbox. [Thông tin thẻ test của VNPay](https://sandbox.vnpayment.vn/apis/docs/gioi-thieu/)

## 3. Ghép với app và thử giao dịch

1. Gọi `POST /functions/v1/create-payment` với Bearer token của phiên Supabase Auth và JSON `{ "address_id": 1, "method": "vnpay" }`. Có thể gửi thêm `coupon_code` và `note`. Với `cod`, kết quả có `payment_url: null`.
2. Với VNPay, lưu `order_id`, đăng ký Realtime rồi mở `payment_url` trong WebView. Chặn điều hướng khớp **origin và path** của `VNP_RETURN_URL` và bỏ qua query khi so khớp. Đóng WebView, đọc lại đơn và hiện trạng thái chờ nếu dữ liệu chưa cập nhật. Trang HTML có meta `shopflow-payment-return` với giá trị `success`, `failed` hoặc `pending`.
3. Trên Supabase hosted mặc định, phản hồi GET `text/html` bị chuyển thành `text/plain`. WebView chặn URL Return như bước trên. Dùng custom domain nếu cần trình duyệt render trang HTML. [Giới hạn Edge Functions của Supabase](https://supabase.com/docs/guides/functions/limits)
4. Kiểm tra COD, VNPay thành công và thất bại, Return đến trước IPN, IPN lặp, sai chữ ký, sai số tiền và đơn đã hết hạn. Đối chiếu `orders`, `payments`, `order_status_history` và tồn kho. Các khoản thu có `requires_manual_review` cần xử lý bằng quy trình đối soát của nhóm.

`place_order` và `create_payment_attempt` chạy ở hai giao dịch. Khi đơn đã tạo nhưng khâu sau thất bại, phản hồi có `order_code` nếu handler nhận được mã; hãy đối chiếu lịch sử đơn trước khi gửi checkout mới. VNPay công bố số tiền tối thiểu 5.000đ. Nếu tổng sau giảm giá nằm ngoài miền VNPay, RPC từ chối trong giao dịch trước khi ghi đơn và xóa giỏ. `quote_checkout` dùng cùng quy tắc tính tổng và cho biết VNPay có khả dụng hay không. [FAQ VNPay](https://sandbox.vnpayment.vn/apis/docs/faqs/)

`POST /functions/v1/retry-payment` nhận Bearer JWT và chỉ nhận `{ "order_id": 123 }`. Đơn không tồn tại và đơn thuộc tài khoản khác cùng trả `403 ORDER_ACCESS_DENIED`.

Khi đơn **không còn** lần thử `pending`, RPC cấp `TxnRef` mới và trả `payment_url` như thường.

Khi đơn **vẫn còn** một lần thử `pending`, RPC **không cấp URL**. Nó xếp một việc đối soát lý do `retry_requested` rồi trả `409 PAYMENT_UNDER_RECONCILIATION`. Lý do: khách có thể đã trả tiền xong rồi bấm Back trước khi IPN kịp tới, và không có cam kết công khai nào của VNPay rằng cổng sẽ từ chối lần thu thứ hai trên cùng một `TxnRef`. Ký thêm một URL lúc đó là mời khách trả tiền lần nữa.

Đường mở lại: lượt chạy `vnpay-reconcile` kế tiếp hỏi VNPay bằng QUERYDR. Nếu VNPay trả mã `91` (không tìm thấy giao dịch) thì `mark_querydr_not_found` đặt `payments.querydr_not_found_at`, đóng việc, và lần bấm sau của khách được cấp URL — đúng **một lần**, vì cấp URL xong là dấu bị xóa. Mã `91` **không** đóng được việc sinh từ IPN `01` hoặc `04`: ở đó ngân hàng đã động tới tiền, nên `91` chỉ nghĩa là "chưa thấy", không phải "không có".

> Hệ quả với người dùng: khách bỏ dở giữa chừng phải chờ tới lượt đối soát kế tiếp (README đề xuất lịch 5 phút) mới bấm lại được, thay vì bấm lại ngay. Đây là đánh đổi có chủ ý: chờ vài phút đổi lấy việc không bị trừ tiền hai lần. Dùng `payment_url` trong phản hồi và tiếp tục từ bước 2. Thời gian còn lại trong app lấy từ `orders.expires_at`.

IPN trả HTTP 200 kèm `RspCode`. Các kết quả đã ghi nhận trả `00`. Số tiền không hợp lệ hoặc không khớp trả `04` trước mọi cập nhật. Trạng thái `01` giữ nguyên lần thử. Mã `07` lưu dữ liệu đối soát và khóa lần thử tiếp theo. Dùng log `vnpay_ipn_result` và `txnRef` để tra soát. `99` báo lỗi xử lý và có thể khiến VNPay gửi lại IPN. [Đặc tả PAY của VNPay](https://sandbox.vnpayment.vn/apis/docs/thanh-toan-pay/pay.html)

## 4. Bước triển khai bắt buộc – đối soát VNPay

Migration `20261123000004_payment_reconciliation.sql` thêm bảng `public.payment_reconciliations` và năm hàm đối soát. Không chạy migration này thì `confirm_payment` vẫn là bản cũ: trạng thái `01` bị ghi thành `failed` và `04` bị gộp vào nhánh từ chối, tức mọi mã Edge Function về đối soát đều vô tác dụng.

Hàng đợi đối soát tồn tại vì IPN không phải lúc nào cũng kết luận được. Ba lý do ghi vào `reason`:

| `reason` | Sinh ra khi |
| --- | --- |
| `gateway_pending` | `vnp_TransactionStatus = '01'` — giao dịch chưa hoàn tất |
| `reversed` | `vnp_TransactionStatus = '04'` — giao dịch đảo, ngân hàng đã trừ tiền |
| `ipn_failed` | `confirm_payment` ném lỗi, hoặc lưới quét thấy lần thử treo quá hạn |
| `retry_requested` | Khách bấm thanh toán lại trên một lần thử còn treo |

`vnpay-reconcile` chạy định kỳ: quét lần thử treo, gắn cờ các việc đã hết lượt hỏi, rồi hỏi VNPay bằng QUERYDR cho từng việc còn mở. Chỉ kết quả đã ngã ngũ mới đóng việc; `reversed_transaction` và `gateway_pending` luôn được giữ lại.

Bật `pg_net` rồi đặt lịch gọi, năm phút một lần:

```sql
create extension if not exists pg_net with schema extensions;

select cron.schedule(
  'shopflow-vnpay-reconcile',
  '*/5 * * * *',
  $job$
    select net.http_post(
      url := 'https://<project-ref>.supabase.co/functions/v1/vnpay-reconcile',
      headers := jsonb_build_object('x-reconcile-secret', '<RECONCILE_SECRET>')
    );
  $job$
);
```

Kiểm việc còn treo và việc đã hết lượt hỏi bằng SQL Editor:

```sql
select txn_ref, reason, query_attempts, created_at
from public.payment_reconciliations
where resolved_at is null
order by created_at;
```

Đơn có `requires_manual_review` kèm lý do hết lượt hỏi là đơn phải tra soát tay trên cổng quản trị VNPay. Hàng đợi này chỉ giữ cho khoản tiền không biến mất không dấu; nó không tự hoàn tiền.

> **Đã deploy, chưa qua giao dịch thật.** Ngày 25/11/2026: 6 migration đã áp lên dự án `gqrpzmwyfyzzxuucmikf`, 5 Edge Function đã deploy, và `vnpay-ipn` trả đúng `RspCode 97` cho một request không chữ ký. Vẫn CHƯA được chứng minh: một IPN thật do VNPay gửi, một lượt QUERYDR thật, và hai lịch cron. Thứ tự trường trong chuỗi ký QUERYDR phải đối chiếu lại với đặc tả; nếu sai, hàm từ chối mọi phản hồi và việc đối soát nằm lại hàng đợi.

## 5. Bước triển khai bắt buộc – xác minh lịch hủy đơn

Bật Supabase Cron (`pg_cron`) trong Dashboard. Chạy lịch bằng SQL Editor với vai trò sở hữu migration hoặc vai trò được cấp `EXECUTE` cho `cancel_expired_orders()`.

```sql
select cron.schedule(
  'shopflow-cancel-expired-orders',
  '* * * * *',
  $job$select public.cancel_expired_orders();$job$
);
```

Trước khi xác nhận triển khai, kiểm tra job có trạng thái active với lịch `* * * * *` và có lần chạy `succeeded` gần nhất.

```sql
select jobid, jobname, schedule, active
from cron.job
where jobname = 'shopflow-cancel-expired-orders';

select d.status, d.start_time, d.end_time, d.return_message
from cron.job_run_details d
join cron.job j on j.jobid = d.jobid
where j.jobname = 'shopflow-cancel-expired-orders'
order by d.start_time desc
limit 5;
```

Dùng một đơn sandbox có coupon đang giữ, chờ hết hạn và một lượt chạy Cron. Đối chiếu `orders.status = 'cancelled'` và `orders.coupon_released = true`.

## 6. Build Flutter và kiểm tra hồi quy

Dùng **Flutter 3.29.3**, đi kèm **Dart 3.7.2**. Chạy `flutter pub get` bằng SDK này để cập nhật `pubspec.lock` theo `pubspec.yaml`, gỡ PayHere và giải quyết WebView. Kiểm tra diff của lockfile trước khi commit. Cấu hình `android/key.properties` khi cần ký bản release.

```sh
flutter --version
flutter pub get
flutter analyze
flutter test
flutter build apk --debug
node --experimental-strip-types supabase/tests/verify_vnpay.mts
node supabase/tests/verify_schema.mjs
```

`verify_schema.mjs` kiểm tra tên bảng, RPC, trường chiếu, quan hệ nhúng và bucket trong truy vấn Dart/TypeScript theo migration. Script kiểm HTTP REST theo mẫu URL trong Edge Functions. Chạy cả các kiểm thử tích hợp sau trên dự án sandbox:

- Đăng ký với và không có xác nhận email. Kiểm tra từng tài khoản có một dòng `profiles`, vào Home ở chế độ khách và cập nhật ảnh trong thư mục UUID của tài khoản.
- Tải banner, tab và danh mục thử. Kiểm tra danh mục của tab và thương hiệu của danh mục dựa trên khóa ngoại.
- Tạo, sửa và xóa địa chỉ. Thử chọn tỉnh chưa có phí, chọn một tỉnh đã có phí, đặt địa chỉ mặc định và mở lại checkout. Địa chỉ cũ trong lưu trữ thiết bị cần được người dùng nhập lại kèm mã vùng chính thức.
- Với coupon hợp lệ, so sánh báo giá với đơn tạo thực tế ở cả COD và VNPay. Thử tổng 4.999đ, 5.000đ, 9.999.999.999đ và 10.000.000.000đ. Với tổng VNPay ngoài hạn mức hoặc giỏ có mặt hàng ngừng bán hay vượt tồn kho, kiểm tra giỏ còn nguyên và số đơn mới bằng 0.
- Quét mã đơn đã giao và gửi đánh giá. Thử mã thuộc tài khoản khác, mã đơn chứa sản phẩm khác và đánh giá trùng. Đối chiếu `products.rating_avg` và `rating_count` sau khi thêm hoặc xóa đánh giá.
- Kiểm tra nút thanh toán lại biến mất khi hết hạn. Với đơn `paid_out_of_stock`, thử cấp hàng khi kho thiếu, cấp khi kho đủ và đánh dấu chờ hoàn tiền. Đánh dấu chờ hoàn tiền là ghi nhận để đối soát, khoản hoàn được xử lý theo quy trình vận hành.
