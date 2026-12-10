# Thanh toán và đối soát VNPay của ShopFlow VN

Tài liệu dựa trên mã nguồn ngày 27/11/2026 và các migration liên quan đến thanh toán, gồm phần cập nhật lịch chạy ở 0016 và chức năng khách tự hủy đơn ở 0022. Các Edge Function là `create-payment`, `retry-payment`, `vnpay-ipn`, `vnpay-return` và `vnpay-reconcile`. Ứng dụng gọi `create-payment` khi đặt đơn.

Phần tạo yêu cầu, ký, nhận kết quả và đối soát nằm trong [create-payment](../../supabase/functions/create-payment/index.ts), [payment-start.ts](../../supabase/functions/_shared/payment-start.ts), [vnpay.ts](../../supabase/functions/_shared/vnpay.ts), [IPN](../../supabase/functions/vnpay-ipn/index.ts), [Return](../../supabase/functions/vnpay-return/index.ts), [reconcile.ts](../../supabase/functions/_shared/reconcile.ts) và [ipn-results.ts](../../supabase/functions/_shared/ipn-results.ts). Xem cấu trúc dữ liệu và các màn hình gọi RPC ở [ERD](ERD.md) và [Use case](USE_CASE.md).

## Giao dịch VNPay sandbox ngày 29/11/2026

Số liệu lấy từ backend production vào ngày 29–30/11/2026. Giao dịch dùng môi trường sandbox của VNPay.

| Dữ kiện | Giá trị |
|---|---|
| Đơn đầu tiên thanh toán VNPay sandbox thành công | `DH26112900006` |
| Số tiền | 229.000 VND |
| `txn_ref` | `VP6` |
| `vnp_TransactionNo` | `15752868` |
| Ngân hàng | `NCB` |
| `paid_at` | 2026-11-29 11:11:39 UTC, tương ứng 18:11:39 GMT+7 |
| `raw_response` | Lần đầu trường này có dữ liệu trong dự án |
| Lịch sử xác nhận | `pending_payment → confirmed`, ghi chú `IPN VNPay xac nhan thanh cong`, `changed_by=NULL` |
| Hoàn tất use case 5 | Admin chuyển đơn trên trình giả lập Android: packing 21:59:54 → shipping 22:00:16 → delivered 22:00:33 → completed 22:00:48 GMT+7 cùng ngày |

Đơn được tạo lúc 18:10:46 GMT+7 ở trạng thái `pending_payment`, với ghi chú `Khach dat don`. Bốn bước quản trị ghi ID người thao tác. [Lịch sử đơn](USE_CASE.md#5-quản-lý-trạng-thái-đơn).

Các số liệu trên ghi lại một lượt đặt đơn, xác nhận IPN và xử lý đơn của quản trị viên.

## Luồng thanh toán thành công

Luồng thành công áp dụng khi giỏ, địa chỉ và coupon hợp lệ, kho đủ tại lúc cấp hàng, đơn còn hiệu lực và chưa thu tiền. Trong migration 0003, `place_order` gọi `prepare_checkout`. Edge Function dùng JWT của khách để `auth.uid()` là chủ đơn. Các RPC thanh toán nội bộ dùng `service_role`.

```mermaid
sequenceDiagram
    autonumber
    actor K as Khách
    participant App as App Flutter
    participant EF as create-payment
    participant DB as PostgreSQL
    participant RT as Supabase Realtime
    participant WV as WebView VNPay
    participant VP as Hệ thống VNPay
    participant IPN as vnpay-ipn
    K->>App: Xác nhận báo giá và chọn VNPay
    App->>EF: POST address_id, method, coupon_code, note và JWT
    EF->>EF: Xác thực JWT và cấu hình VNPay
    EF->>DB: place_order bằng JWT người dùng
    DB->>DB: prepare_checkout tính giá, ship, coupon; kiểm giỏ và kho
    DB->>DB: Ghi orders, order_items, lịch sử; xóa dòng giỏ đã đặt
    Note over DB: pending_payment / unpaid; chưa trừ kho
    DB-->>EF: order_id, order_code, total_vnd
    EF->>DB: create_payment_attempt bằng service_role
    DB-->>EF: txn_ref, amount_vnd, created_at
    EF->>DB: Đọc lại chủ đơn, trạng thái, expires_at
    EF->>EF: Ký URL PAY bằng HMAC-SHA512
    Note over EF: vnp_Amount = amount_vnd x 100; vnp_CreateDate từ payments.created_at
    EF-->>App: payment_url và mã đơn
    App->>RT: Subscribe orders của đơn
    Note over App,RT: Đợi subscribed tối đa 5 giây, sau đó vẫn mở WebView
    App->>WV: Mở payment_url HTTPS
    K->>WV: Thực hiện thanh toán trên cổng
    WV->>VP: Xác nhận giao dịch
    VP->>IPN: GET callback với vnp_SecureHash
    IPN->>IPN: Kiểm HMAC-SHA512, terminal, txn_ref và định dạng tiền
    IPN->>DB: confirm_payment
    DB->>DB: Khóa orders trước payments; kiểm idempotency
    DB->>DB: Kiểm hai mã 00, số tiền khớp đơn và lần thử
    DB->>DB: payments=success; chốt coupon; cấp kho đúng một lần
    DB->>DB: orders.payment_status=paid, status=confirmed; ghi lịch sử
    DB-->>IPN: ok
    IPN-->>VP: HTTP 200, RspCode 00
    DB-->>RT: UPDATE orders nếu publication được bật
    RT-->>App: Thông báo thay đổi
    App->>DB: SELECT lại trạng thái thật
    DB-->>App: confirmed / paid
    App-->>K: Đặt hàng thành công
```

Ứng dụng gửi định danh và lựa chọn của khách. Backend lấy giá theo thứ tự `product_variations.price_vnd`, `products.sale_price_vnd`, `products.price_vnd`, tra vùng chuẩn và phí trong `shipping_fees`, rồi tính giảm giá từ `coupons`. Bước báo giá chỉ đọc tồn kho. Khi xác nhận tiền, `adjust_order_stock` khóa dòng để kiểm tra và trừ kho, còn `orders.stock_allocated` ngăn trừ lần nữa.

Các kết quả dưới đây do hàm `confirm_payment` xử lý. [Migration 0004](../../supabase/migrations/20261123000004_payment_reconciliation.sql#L196).

| Kết quả | CSDL / phản hồi IPN hiện tại |
|---|---|
| `ok` | Thành công bình thường; `RspCode=00` |
| `already_processed` | Lần thử đã success, không cấp kho lại; `RspCode=02` |
| `gateway_pending` | Ghi mã giao dịch `01`, giữ trạng thái lần thử hiện có (bình thường là pending), xếp đối soát; `RspCode=00` |
| `reversed_transaction` | Lần thử reversed, đơn cần xử lý tay, xếp đối soát; `RspCode=00` |
| `gateway_declined` | Lần thử failed; `orders.payment_status` không tự chuyển failed; `RspCode=00` nghĩa là đã ghi nhận phản hồi |
| `invalid_amount` / `amount_mismatch` | `RspCode=04`; không coi là đã thu thành công |
| `unknown_txn_ref` | `RspCode=01` |
| `paid_out_of_stock` | Ghi nhận khoản thu, đơn paid_out_of_stock/paid, cần xử lý tay; `RspCode=00` |
| `paid_order_cancelled` | Ghi nhận paid nhưng giữ đơn cancelled; cần hoàn tiền, không mở lại đơn; `RspCode=00` |
| `duplicate_payment_for_order` | Lần thử khác cũng đã thu tiền: lưu khoản thu và gắn cờ hoàn khoản trùng; không trừ kho lại |
| `paid_coupon_unavailable` | Lượt giữ coupon không còn dùng được: ghi nhận đã thu, hủy đơn và yêu cầu xử lý hoàn tiền |

Sai chữ ký hoặc terminal trả `97`. Nếu RPC lỗi hoặc trả kết quả chưa nhận diện, IPN trả `99` và thử xếp việc `ipn_failed` bằng một yêu cầu HTTP riêng. Nhờ vậy, rollback giao dịch xử lý IPN không xóa việc đối soát. `RspCode` xác nhận kết quả tiếp nhận IPN, trong khi `vnp_ResponseCode` và `vnp_TransactionStatus` mô tả kết quả do VNPay gửi. `RspCode=00` có thể xuất hiện cả khi giao dịch chưa thành công.

## Hiển thị khi quay lại ứng dụng

```mermaid
sequenceDiagram
    participant VP as VNPay
    participant WV as WebView / Trình duyệt
    participant Ret as vnpay-return
    participant App as App Flutter
    participant DB as PostgreSQL
    VP-->>WV: Redirect về VNP_RETURN_URL với query kết quả
    alt WebView trong app chặn đúng origin và path
        WV->>App: Đóng WebView; không tin query để ghi paid
        App->>DB: Đọc lại orders và lần thử payments mới nhất
        DB-->>App: Trạng thái do IPN / QUERYDR lưu
        App->>App: Hiển thị kết quả hoặc đang xác nhận
    else URL được mở trong trình duyệt
        WV->>Ret: GET Return URL
        Ret->>Ret: Kiểm HMAC và terminal; đọc mã đơn an toàn
        Ret-->>WV: HTML success / failed / pending, không ghi DB
    end
    Note over App,DB: Sau khi WebView đóng: polling 10 giây, tối đa 5 phút và có đọc lại
```

`vnpay-return` trả HTML và không gọi Supabase để ghi đơn. Trang báo thành công vẫn nhắc khách chờ xác nhận. WebView có thể chặn điều hướng trước khi tải endpoint Return. VNPay gửi IPN trực tiếp tới backend để xác nhận giao dịch. QUERYDR đã xác minh chữ ký cũng có thể gọi `confirm_payment` để khôi phục kết quả. Return, nút Back và thao tác đóng WebView chỉ ảnh hưởng màn hình, không mở khóa lần thử hay ghi nhận khoản thu.

Ứng dụng đăng ký Realtime trước khi mở WebView, có giới hạn thời gian chờ và dùng polling hoặc tải lại đơn để nhận kết quả. Các migration chưa thêm bảng vào publication Realtime, nên phần triển khai cần cấu hình publication để sự kiện tới ứng dụng. [Đăng ký Realtime](../../lib/features/shop/screens/order_successful_screen/order_successful.dart#L66), [đọc lại trạng thái](../../lib/features/shop/screens/order_successful_screen/order_successful.dart#L127).

## Đối soát QUERYDR và thanh toán lại

Mỗi dòng trong `payment_reconciliations` là một việc đối soát theo `txn_ref`. Mỗi `txn_ref` có tối đa một việc chưa xử lý xong. `enqueue_reconciliation` dùng `ON CONFLICT DO NOTHING`, nên việc đã mở có thể giữ nguyên lý do ban đầu.

| Khi nào xếp hàng | Lý do |
|---|---|
| IPN báo giao dịch chưa hoàn tất `01` | `gateway_pending` |
| IPN/confirm_payment gặp giao dịch đảo `04` | `reversed` |
| Xử lý IPN lỗi; hoặc worker quét lần thử pending quá 30 phút, chưa có dấu mở khóa và chưa có việc mở | `ipn_failed` |
| Khách thử thanh toán lại nhưng còn lần thử pending chưa được phép cấp URL | `retry_requested`, qua `enqueue_retry_for_order` ở lượt HTTP riêng |

```mermaid
sequenceDiagram
    actor K as Khách
    participant Retry as retry-payment / payment-start
    participant DB as PostgreSQL RPC
    participant Worker as vnpay-reconcile / reconcile.ts
    participant VP as VNPay QUERYDR
    K->>Retry: POST order_id và JWT
    Retry->>DB: Kiểm chủ đơn; create_payment_attempt
    DB-->>Retry: PAYMENT_UNDER_RECONCILIATION nếu còn pending chưa được mở khóa
    Retry->>DB: enqueue_retry_for_order ở giao dịch riêng
    Retry->>Worker: reconcileOrder sau khi xác minh chủ đơn
    Worker->>DB: claim_order_reconciliation
    Note over Worker,DB: Worker vận hành dùng claim_reconciliations sau sweep và flag_exhausted
    DB-->>Worker: Việc mở, query_attempts tăng; cooldown 5 phút, dưới 20 lượt
    Worker->>VP: POST JSON querydr đã ký, TransactionDate từ payments.created_at
    VP-->>Worker: Phản hồi QUERYDR đã ký
    Worker->>Worker: Kiểm HMAC, TmnCode, TxnRef và Command=querydr
    alt Chữ ký / định danh sai hoặc lỗi mạng
        Worker-->>Retry: Giữ việc mở, không áp kết quả
    else ResponseCode=00 và TransactionStatus=01
        Worker->>DB: record_querydr_pending
        DB->>DB: Lưu dấu gateway_risk_seen_at; xóa querydr_not_found_at
        DB->>DB: Ghi 01 nếu payment còn pending; giữ việc mở
        Worker-->>Retry: still_pending
    else ResponseCode=91
        Worker->>DB: mark_querydr_not_found
        alt Chưa từng thấy 01/04, reason hợp lệ và payment còn pending
            DB->>DB: Đặt querydr_not_found_at; đóng việc đối soát
            DB-->>Worker: true
            Worker-->>Retry: resolved_khong_tim_thay
            Retry->>DB: Thử create_payment_attempt lại đúng một lần
            DB->>DB: Kiểm cửa sổ còn mở; tiêu thụ dấu mở khóa
            DB-->>Retry: Cùng txn_ref và created_at cũ
            Retry-->>K: URL được ký lại nếu các guard đều cho phép
        else Có tín hiệu rủi ro hoặc trạng thái không phù hợp
            DB-->>Worker: false; giữ việc và khóa thanh toán lại
        end
    else ResponseCode=00 và có kết quả giao dịch khác
        Worker->>DB: confirm_payment với số tiền và trạng thái đã kiểm
        DB-->>Worker: Kết quả nghiệp vụ
        opt Nằm trong danh sách kết luận được
            Worker->>DB: resolve_reconciliation
        end
    else QUERYDR trả mã lỗi khác
        Worker-->>Retry: Giữ việc mở
    end
```

`startVnpayAttempt` gọi lại chính nó tối đa một lần sau khi đối soát có kết luận. Khi chưa kết luận được, yêu cầu giữ lỗi 409. Nếu đối soát đã ghi `paid` hoặc đơn hết hạn hay bị hủy, RPC báo lý do tương ứng và dừng cấp URL. [Migration 0011](../../supabase/migrations/20261127000011_luu_tin_hieu_querydr.sql), [migration 0012](../../supabase/migrations/20261127000012_doi_soat_khi_thu_lai.sql), [reconcile.ts](../../supabase/functions/_shared/reconcile.ts), [payment-start.ts](../../supabase/functions/_shared/payment-start.ts).

QUERYDR có mã cho kết quả tra cứu và mã cho trạng thái giao dịch.

| Trường / mã | Ý nghĩa và cách code xử lý |
|---|---|
| `vnp_ResponseCode=00` | Câu hỏi QUERYDR được xử lý; còn phải đọc TransactionStatus |
| `vnp_TransactionStatus=00` | Giao dịch thành công; vẫn kiểm tiền khớp ở confirm_payment |
| `vnp_TransactionStatus=01` | Giao dịch chưa hoàn tất; phải ghi nhận bằng record_querydr_pending, không đóng việc |
| `vnp_TransactionStatus=04` | Giao dịch đảo, cần đối soát/xử lý tay; payment reversed; không tự đóng việc |
| `vnp_ResponseCode=91` | Không tìm thấy giao dịch được hỏi; không chứng minh chưa từng trừ tiền |
| `vnp_ResponseCode=94` hoặc lỗi khác | Chưa kết luận; giữ hàng đợi, không mở lại payment |

Nếu QUERYDR trả `01` mà hàm chỉ báo `still_pending`, việc đối soát có thể vẫn mang lý do `retry_requested`. Lần tra cứu sau trả `91` có thể dẫn đến cấp lại URL dù trước đó đã thấy giao dịch. Migration 0011 thêm `payments.gateway_risk_seen_at`, điền dấu hiệu từ dữ liệu cũ và dùng trigger `preserve_gateway_risk` để giữ dấu hiệu qua các lần UPDATE. `record_querydr_pending` kiểm cặp `00/01`, khóa đơn trước và lưu dấu hiệu cả khi callback cuối đến đồng thời. Hàm giữ nguyên trạng thái lần thử đã có kết luận và xóa `querydr_not_found_at` cũ.

Ở migration 0011, `mark_querydr_not_found` chỉ mở khóa khi có việc đối soát chưa đóng với lý do `ipn_failed` hoặc `retry_requested`, lần thử còn `pending`, `gateway_risk_seen_at` chưa có và `transaction_status` khác `01` và `04`. Nếu từng thấy `01` hoặc `04`, mã `91` không mở khóa được dù mã trạng thái lưu hiện tại đã đổi. Hàm khóa lần lượt đơn, lần thử và việc đối soát để đồng bộ với `confirm_payment`.

`querydr_not_found_at` cho cấp lại một URL với cùng lần thử và cùng `txn_ref`, rồi bị xóa. Nếu lần thử trước đã `failed`, RPC có thể tạo lần thử mới khi không còn việc đối soát mở hoặc trạng thái `reversed` chặn. Hạn coupon giữ nguyên khi cấp lại URL. Từ migration 0006, `sweep_stale_payments` và `enqueue_retry_for_order` bỏ qua lần thử đã có dấu mở khóa để tránh khóa lại ngay.

### Khi QUERYDR không phản hồi

Từ Supabase Edge, lệnh QUERYDR tới VNPay sandbox thường hết giờ. Nếu chỉ dựa vào mã 91, khách bấm Back giữa trang VNPay sẽ bị khoá thanh toán lại tới khi đơn hết hạn. Migration 0029 thêm `mark_querydr_unreachable(p_order_id)` (chỉ `service_role` gọi được):

- `reconcileOrder` trả `{ resolved, unreachable }`. `unreachable` chỉ đúng khi chính lượt gọi VNPay lỗi (hết giờ, lỗi mạng, HTTP lỗi, thân rỗng). Phản hồi có chữ ký báo "đang chờ" hoặc lỗi ghi DB không bao giờ được tính là unreachable.
- Hàm chỉ mở khoá khi đơn còn `pending_payment`, chưa bị gắn cờ tra soát, lần thử còn `pending`, việc đối soát sinh từ `retry_requested` và lần thử chưa nhận tín hiệu nào từ cổng (`response_code`, `transaction_status`, `gateway_risk_seen_at` đều trống). Mỗi `txn_ref` mở khoá tối đa 3 lần (migration 0030).
- Mở khoá xong, `create_payment_attempt` ký lại URL trên chính `txn_ref` cũ. VNPay sandbox chấp nhận URL ký lại này, nên khách vẫn có thể trả hai lần. Khi đó IPN thứ hai mang mã giao dịch VNPay khác; `confirm_payment` (bản 0030) gắn cờ "Thu tiền lần thứ hai cùng mã ..." để admin hoàn tiền ở màn Cần tra soát.

`vnpay-reconcile` nhận POST có secret vận hành trong header, do backend giữ. Worker quét lần thử cũ, gắn cờ việc hết 20 lượt và nhận việc bằng `FOR UPDATE SKIP LOCKED`, cách nhau ít nhất 5 phút. Worker chỉ đóng những việc có kết quả thuộc `ketLuanDuocDoiSoat`. `gateway_pending`, `reversed_transaction`, sai tiền và lỗi hệ thống vẫn chờ xử lý. Job `shopflow-vnpay-reconcile` chạy `*/5 * * * *`, gửi POST qua `pg_net` và đọc secret từ Vault khi chạy để tránh lưu giá trị trong `cron.job.command`. Ngày 08/12/2026, `cron.job` trên production có job này. Luồng thanh toán lại cũng có thể hỏi QUERYDR sau khi kiểm quyền chủ đơn. [Migration 0016](../../supabase/migrations/20261130000016_don_cum_cron.sql).

## Vòng đời đơn hàng

```mermaid
stateDiagram-v2
    [*] --> pending_payment: Khách gọi place_order
    pending_payment --> confirmed: IPN hoặc QUERYDR xác nhận và cấp kho
    pending_payment --> confirmed: Admin gọi confirm_cod_order
    pending_payment --> paid_out_of_stock: Đã thu VNPay nhưng thiếu kho
    pending_payment --> cancelled: Cron hết hạn hoặc admin hủy
    pending_payment --> cancelled: Đã thu nhưng coupon không còn dùng được
    confirmed --> packing: Admin advance_order_status
    packing --> shipping: Admin advance_order_status
    shipping --> delivered: Admin; COD đồng thời ghi paid
    delivered --> completed: Admin advance_order_status
    confirmed --> cancelled: Admin; hoàn kho và đánh dấu hoàn tiền nếu đã thu
    packing --> cancelled: Admin; hoàn kho và đánh dấu hoàn tiền nếu đã thu
    paid_out_of_stock --> confirmed: Admin retry_stock và cấp kho thành công
    paid_out_of_stock --> cancelled: Admin request_refund
    cancelled --> cancelled: Khoản thu đến muộn; giữ hủy và đánh dấu hoàn tiền
    completed --> [*]
```

`paid` thuộc `orders.payment_status`. Nếu có khoản thu đến muộn, đơn giữ `cancelled` và ghi `payment_status=paid`, `requires_manual_review=true`. `customer_cancel_order` (0022) cho phép khách hủy đơn `pending_payment` còn `unpaid` hoặc đơn COD `confirmed` còn `unpaid`. Hàm trả `PAYMENT_UNDER_REVIEW` khi đơn đang cần xử lý, đã có payment `success` hay `reversed`, hoặc còn việc đối soát mở. Trạng thái `completed` cần thao tác quản trị. `resolve_paid_out_of_stock(..., 'request_refund')` đánh dấu chờ hoàn tiền, hiện chưa gọi API hoàn tiền.

## Vòng đời lần thử thanh toán

```mermaid
stateDiagram-v2
    [*] --> pending: create_payment_attempt
    pending --> pending: Ghi 01 và chờ đối soát
    pending --> pending: 91 đủ điều kiện cho cấp lại URL một lần
    pending --> failed: Cổng từ chối hoặc số tiền lệch trong confirm_payment
    pending --> reversed: Nhận trạng thái 04
    pending --> success: Nhận 00/00 và số tiền khớp
    reversed --> reversed: Đối soát chưa kết luận
    reversed --> failed: Nhận kết quả từ chối cuối hoặc lệch tiền
    reversed --> success: Kết quả 00/00 đến muộn và tiền khớp
    failed --> reversed: Callback 04 đến sau
    failed --> success: Kết quả 00/00 đến muộn và tiền khớp
    success --> success: already_processed; không cấp kho lại
    state "cancelled" as cancelled
    note right of cancelled
        Enum có cancelled nhưng chưa có nhánh RPC hiện tại gán trạng thái này.
    end note
```

Các trạng thái trên thuộc `payments.status` và dùng enum `payment_attempt_status`. `confirm_payment` giữ nguyên lần thử đã `success`. Khi nhận mã `01`, hàm ghi mã và xếp đối soát, đồng thời giữ nguyên trạng thái của lần thử đã `failed` hoặc `reversed`. Callback có thể đến sai thứ tự.

`orders.payment_status` dùng enum `payment_status_t`.

```mermaid
stateDiagram-v2
    [*] --> unpaid: place_order
    unpaid --> paid: VNPay đã xác nhận hoặc admin giao COD thành công
    state "failed" as failed
    state "refunded" as refunded
    note right of failed
        Có trong enum; RPC hiện tại không gán failed cho đơn khi payment bị từ chối.
    end note
    note right of refunded
        Có trong enum; chưa có luồng API hoàn tiền tự động trong code được đọc.
    end note
```

## Bảo mật chữ ký

HMAC-SHA512 dùng khóa bí mật chung để xác thực bên gửi và phát hiện thông điệp bị sửa. Nội dung thông điệp vẫn đọc được. Code dùng HMAC với SHA-512 qua Web Crypto để tạo chữ ký hex 128 ký tự. Khi xác minh, hàm so sánh đủ 64 byte.

Với URL PAY và callback IPN/Return, `signingQuery` lấy các trường `vnp_`, bỏ `vnp_SecureHash` và `vnp_SecureHashType`, sắp tên A–Z, mã hóa tên và giá trị theo form URL rồi nối các cặp `key=value` bằng `&`. Dấu cách được mã hóa thành `+` thay cho `%20`. Các ký tự đặc biệt cũng dùng cùng quy tắc khi tạo URL và khi xác minh. Callback có trường `vnp_` trùng tên bị từ chối. Backend ký URL theo số tiền trong DB. IPN kiểm terminal và định dạng `txn_ref` trước khi gọi RPC.

QUERYDR nối giá trị bằng `|` theo thứ tự cố định trong `queryDrRequestOrder` và `queryDrResponseOrder`. Các giá trị giữ nguyên khi ký và trường thiếu dùng chuỗi rỗng. Trong phản hồi, `vnp_OrderInfo` đứng sau `vnp_TransactionStatus`. Sau khi kiểm HMAC, backend đối chiếu `vnp_TxnRef`, `vnp_TmnCode` và `vnp_Command` để áp kết quả đúng giao dịch. `vnp_TransactionDate` lấy từ `payments.created_at`, trùng `vnp_CreateDate` của PAY theo UTC+7.

Backend đọc `vnp_HashSecret` từ biến môi trường `VNP_HASH_SECRET` của Edge Function và giữ khóa service_role cùng secret vận hành. Ứng dụng chỉ nhận URL đã ký. Migration 0002 xóa bảng `payment_credentials` cũ và các bảng cấu hình `public` hiện không có cột khóa VNPay.

## Hết hạn đơn

Migration 0010 cài `pg_cron`, thay lịch cùng tên nếu đã có và tạo job `huy_don_het_han`. Job chạy `select public.cancel_expired_orders();` mỗi phút với biểu thức `* * * * *` bằng role DB cài migration. [Migration 0010](../../supabase/migrations/20261127000010_lich_huy_don_het_han.sql).

Ngày 29–30/11/2026, `cron.job` trên production có hai job cùng gọi `select public.cancel_expired_orders();` mỗi phút. Migration 0016 bỏ `huy_don_het_han` và giữ `shopflow-cancel-expired-orders`. Ngày 08/12/2026, hai lịch còn lại là `shopflow-cancel-expired-orders` (`* * * * *`) và `shopflow-vnpay-reconcile` (`*/5 * * * *`). [Migration 0016](../../supabase/migrations/20261130000016_don_cum_cron.sql).

`cancel_expired_orders()` chọn đơn `pending_payment` với `payment_status='unpaid'` và `expires_at <= clock_timestamp()`. Hàm khóa bằng `FOR UPDATE SKIP LOCKED`, chuyển đơn sang `cancelled`, ghi lịch sử và trả lượt coupon. Việc đối soát đang mở vẫn được giữ để xử lý khoản thu có thể đến sau.

Đơn VNPay có hạn ban đầu 30 phút, còn COD chờ admin tối đa 24 giờ. Nếu có coupon, hạn đơn là mốc sớm hơn giữa hạn ban đầu và `coupons.ends_at`. Khi tạo lần thử VNPay mới, `create_payment_attempt` có thể đặt lại `expires_at` thành 30 phút tính từ lúc tạo nếu đơn không có coupon. Với đơn có coupon, hạn vẫn là `coupon_hold_until`. Nếu mã `91` cho phép cấp lại URL của lần thử `pending`, hàm dùng lại `created_at` và giữ nguyên hạn.

Đồng hồ đếm ngược hiển thị thời gian còn lại và dùng mốc đó để bật hoặc tắt nút. Cron và RPC phía server xử lý việc hủy, nên có thể trễ do chu kỳ một phút, khóa hoặc sự cố dịch vụ. Nếu IPN hoặc QUERYDR xác nhận đã thu tiền sau khi hủy, hệ thống ghi nhận khoản thu và gắn cờ hoàn tiền. [payment_expiry_countdown.dart](../../lib/utils/http/payments/payment_expiry_countdown.dart).
