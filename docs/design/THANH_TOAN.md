# Thanh toán và đối soát của ShopFlow VN

## 1. Tóm tắt

ShopFlow VN hỗ trợ COD (thanh toán khi nhận hàng) và VNPay sandbox (thanh toán qua cổng VNPay trong môi trường thử nghiệm). App gửi yêu cầu và đọc trạng thái từ PostgreSQL. Với VNPay, chỉ IPN hoặc phản hồi QUERYDR đã kiểm chữ ký và đối chiếu giao dịch mới được dùng để ghi kết quả. Với COD, PostgreSQL ghi đã thu tiền khi admin xác nhận đơn đã giao.

## 2. Sơ đồ tổng quan

```mermaid
flowchart LR
    App["App Flutter"]
    Start["Edge: create-payment / retry-payment"]
    DB["PostgreSQL trên Supabase"]
    VP["VNPay sandbox"]
    Bank["Ngân hàng"]
    IPN["Edge: vnpay-ipn"]
    Return["Edge: vnpay-return"]
    Worker["Edge: vnpay-reconcile"]
    Admin["Giao diện quản trị"]

    App -->|"Đặt hàng hoặc thanh toán lại"| Start
    Start -->|"Tạo đơn hoặc lần thử"| DB
    Start -->|"Trả đơn COD hoặc URL PAY đã ký"| App
    App -->|"Mở WebView với URL PAY"| VP
    VP <-->|"Giao dịch thanh toán"| Bank
    VP -->|"IPN có chữ ký"| IPN
    IPN -->|"Ghi kết quả đã xác minh"| DB
    VP -->|"Chuyển hướng trình duyệt"| Return
    Return -->|"Trang thông báo kết quả"| App
    Worker <-->|"Tra cứu QUERYDR đã ký"| VP
    Worker -->|"Áp kết quả đã xác minh"| DB
    Admin -->|"Xác nhận và giao đơn COD"| DB
    App -->|"Đọc lại và polling trạng thái đơn"| DB
```

Cả hai phương thức đều gọi `create-payment` để tạo đơn. Sau khi xác thực JWT qua Supabase Auth, Edge gọi `place_order` bằng chính JWT của khách. Hàm `prepare_checkout` khóa và đọc các dòng giỏ có `selected = true`, lấy đơn giá theo thứ tự ưu tiên giá biến thể, giá khuyến mãi rồi giá niêm yết, sau đó tính phí giao hàng và tiền giảm. Mỗi đơn nhận tối đa hai mã: một mã giảm tiền hàng ở `orders.coupon_code` và một mã freeship ở `orders.ship_coupon_code`. Giao dịch ghi `orders`, `order_items` và `order_status_history`, rồi xóa đúng các món đã đặt khỏi `cart_items`. Xem [create-payment/index.ts](../../supabase/functions/create-payment/index.ts) và [20261211000029_hai_ma_va_thanh_toan_lai.sql](../../supabase/migrations/20261211000029_hai_ma_va_thanh_toan_lai.sql).

## 3. COD

```mermaid
flowchart TD
    A["Khách đặt đơn với method = cod"] --> B["create-payment trả mã đơn và payment_url = null"]
    B --> C["Đơn pending_payment, thanh toán unpaid"]
    C --> D["Admin gọi confirm_cod_order"]
    D --> E["Kiểm hạn đơn, chốt mã giảm giá và cấp kho"]
    E --> F["Đơn confirmed, thanh toán vẫn unpaid"]
    F --> G["Admin chuyển packing rồi shipping"]
    G --> H["Admin xác nhận delivered, thanh toán chuyển paid"]
    H --> I["Admin chuyển completed"]
```

`confirm_cod_order` tự kiểm vai trò admin, chốt lượt mã giảm giá và cấp kho trong cùng giao dịch; nếu thiếu tồn kho thì toàn bộ giao dịch hoàn tác. Các bước chuyển tiếp theo đi qua `advance_order_status` và đều ghi vào `order_status_history`. Đơn COD không tạo bản ghi trong `payments` mà lưu tình trạng thu tiền trực tiếp trên `orders.payment_status`. Xem [20261123000001_init_shopflow_vn.sql](../../supabase/migrations/20261123000001_init_shopflow_vn.sql) và [admin_orders.dart](../../lib/features/shop/screens/orders/admin_orders.dart).

## 4. VNPay thành công

```mermaid
sequenceDiagram
    autonumber
    actor C as "Khách"
    participant App as "App Flutter"
    participant Start as "create-payment"
    participant DB as "PostgreSQL"
    participant RT as "Supabase Realtime"
    participant WV as "WebView"
    participant VP as "VNPay"
    participant B as "Ngân hàng"
    participant IPN as "vnpay-ipn"
    participant Ret as "vnpay-return"

    C->>App: Xác nhận báo giá và chọn VNPay
    App->>Start: Gửi JWT và thông tin checkout
    Start->>Start: Xác thực JWT và kiểm cấu hình VNPay
    Start->>DB: Gọi place_order bằng JWT của khách
    DB-->>Start: Đơn pending_payment và tổng tiền
    Start->>DB: Kiểm chủ đơn rồi gọi create_payment_attempt bằng service_role
    DB-->>Start: Trả txn_ref, amount_vnd và created_at
    Start->>DB: Đọc lại trạng thái và expires_at của đơn
    Start->>Start: Ký URL PAY bằng HMAC-SHA512
    Start-->>App: Trả payment_url và thông tin đơn
    App->>RT: Đăng ký kênh UPDATE trên bảng orders (chờ tối đa 5 giây)
    Note over App,RT: Publication supabase_realtime trên production chưa có bảng nên kênh không phát sự kiện
    App->>WV: Mở URL PAY
    C->>WV: Nhập thông tin thanh toán
    WV->>VP: Gửi yêu cầu thanh toán
    VP->>B: Xử lý giao dịch
    B-->>VP: Trả kết quả thanh toán
    par Xác nhận từ máy chủ
        VP->>IPN: Gửi GET IPN có chữ ký
        IPN->>IPN: Kiểm chữ ký, vnp_TmnCode và mẫu vnp_TxnRef
        IPN->>DB: Gọi confirm_payment bằng service_role
        DB->>DB: Khóa orders rồi khóa payments
        DB->>DB: Kiểm cặp mã 00/00 và số tiền khớp
        DB->>DB: Ghi payments = success, chốt mã và cấp kho
        DB->>DB: Chuyển orders sang confirmed, paid và ghi lịch sử
        DB-->>IPN: Trả ok
        IPN-->>VP: HTTP 200 với RspCode 00
    and Điều hướng trình duyệt
        VP-->>WV: Chuyển hướng về vnp_ReturnUrl
        alt WebView khớp origin và path của vnp_ReturnUrl
            WV-->>App: Chặn điều hướng và đóng WebView
        else Mở trực tiếp Return URL ngoài WebView
            VP->>Ret: Tải Return URL
            Ret->>Ret: Kiểm chữ ký và vnp_TmnCode
            Ret-->>C: Trả trang HTML thông báo
        end
    end
    App->>DB: Đọc lại orders và payments khi đóng WebView (kèm polling mỗi 10 giây)
    DB-->>App: Trạng thái đã lưu của đơn
    App-->>C: Hiển thị xác nhận hoặc tiếp tục chờ
```

Hai nhánh IPN và Return chạy độc lập; `vnpay-return` chỉ trả trang HTML khi URL được mở trực tiếp ngoài WebView và không ghi cơ sở dữ liệu. Trước khi mở WebView, `OrderSuccessfulScreen` đăng ký kênh Supabase Realtime trên bảng `orders` (chờ xác nhận đăng ký tối đa 5 giây); màn chi tiết đơn `OrderItemDetailScreen` cũng đăng ký kênh trên `orders` và `order_status_history`. Tuy nhiên, theo truy vấn production ngày 11/12/2026, publication `supabase_realtime` chưa có bảng nào nên ứng dụng hiện không nhận được sự kiện Realtime; trạng thái được cập nhật nhờ đọc lại `orders` (và lần thử `payments` mới nhất nếu đơn còn `pending_payment`) ngay khi WebView đóng, kết hợp polling mỗi 10 giây trong tối đa 5 phút ở màn kết quả thanh toán và mỗi 15 giây ở màn chi tiết đơn. Xem [payment_gateway.dart](../../lib/utils/http/payments/payment_gateway.dart), [order_successful.dart](../../lib/features/shop/screens/order_successful_screen/order_successful.dart), [ordered_item_detail.dart](../../lib/features/shop/screens/orders/ordered_item_detail.dart/ordered_item_detail.dart) và [vnpay-return/index.ts](../../supabase/functions/vnpay-return/index.ts).

## 5. Xử lý IPN

`RspCode` báo cách ShopFlow tiếp nhận IPN, còn `vnp_ResponseCode` và `vnp_TransactionStatus` báo kết quả giao dịch từ VNPay. Phản hồi IPN luôn trả JSON qua HTTP 200. Bảng dưới đây liệt kê đúng thứ tự kiểm tra của `vnpay-ipn` và hàm `confirm_payment`.

| Tình huống | Kết quả RPC / `Message` | `RspCode` | Thay đổi trong PostgreSQL |
|---|---|---|---|
| Phương thức HTTP khác `GET` | `Unsupported method` | `99` | Edge dừng ngay trước khi đọc tham số truy vấn. |
| Chữ ký sai hoặc sai `vnp_TmnCode` | `Invalid signature` | `97` | Edge dừng trước khi gọi RPC. |
| Thiếu `vnp_TxnRef` hoặc sai mẫu `^VP\d{1,19}$` | `Order not found` | `01` | Edge dừng trước khi gọi RPC. |
| Số tiền thiếu, không dương hoặc sai định dạng VNPay | `invalid_amount` | `04` | RPC trả về trước khi tìm lần thử. Edge chỉ quy đổi sang VND khi `vnp_Amount` gồm 1 đến 12 chữ số dương và chia hết cho 100. |
| Mã hợp lệ nhưng không tìm thấy lần thử hoặc đơn | `unknown_txn_ref` | `01` | Không ghi dữ liệu. |
| Lần thử đã `success`, nhận thêm cặp `00/00` với hai `vnp_TransactionNo` khác `NULL` và khác nhau | `duplicate_payment_for_order` | `00` | Bật `requires_manual_review = true` kèm mã giao dịch mới và số tiền callback trong `manual_review_reason`. Giữ nguyên bản ghi `payments` đã lưu. |
| IPN lặp cho lần thử đã `success` (ngoài trường hợp thu lần hai ở trên) | `already_processed` | `02` | Không ghi lại khoản thu, kho hay lượt mã. |
| `vnp_TransactionStatus = '01'` | `gateway_pending` | `00` | Lưu mã và dữ liệu phản hồi, giữ trạng thái lần thử, xếp việc `gateway_pending`. |
| `vnp_TransactionStatus = '04'` | `reversed_transaction` | `00` | Chuyển lần thử sang `reversed`, lưu phản hồi, gắn cờ tra soát trên đơn và xếp việc `reversed`. |
| Kết quả còn lại không phải cặp `00/00` | `gateway_declined` | `00` | Ghi lần thử `failed` và lưu phản hồi; giữ nguyên `orders.payment_status`. |
| Kết quả `00/00` nhưng số tiền lệch tổng đơn hoặc số tiền lần thử | `amount_mismatch` | `04` | Ghi lần thử `failed` và lưu phản hồi. |
| Cặp `00/00` đúng tiền nhưng đơn đang ở `cancelled` | `paid_order_cancelled` | `00` | Ghi lần thử `success` và đơn `paid`, giữ `status = 'cancelled'`, gắn cờ cần hoàn tiền. |
| Cặp `00/00` đúng tiền nhưng đơn đã cấp kho hoặc đã `paid` từ một lần thử khác | `duplicate_payment_for_order` | `00` | Ghi lần thử mới `success`, giữ kho chỉ cấp một lần, gắn cờ cần hoàn tiền trên đơn. |
| Cặp `00/00` đúng tiền nhưng không chốt được lượt mã giảm giá | `paid_coupon_unavailable` | `00` | Ghi lần thử `success`, nhả lượt giữ mã, chuyển đơn sang `cancelled` / `paid`, ghi lịch sử và gắn cờ cần hoàn tiền. |
| Cặp `00/00` đúng tiền, chốt được mã nhưng thiếu tồn kho | `paid_out_of_stock` | `00` | Ghi lần thử `success`, chuyển đơn sang `paid_out_of_stock` / `paid`, ghi lịch sử và gắn cờ chờ cấp hàng hoặc hoàn tiền. |
| Cặp `00/00` đúng tiền, chốt được mã và cấp đủ kho | `ok` | `00` | Ghi `payments.status = 'success'` kèm `paid_at`, chốt mã, trừ kho (`stock_allocated = true`), cập nhật `orders` sang `confirmed` / `paid` và ghi lịch sử. |
| RPC báo lỗi hoặc trả mã kết quả Edge không nhận diện | `Processing error` | `99` | Khi đã đọc được `vnp_TxnRef`, Edge thử gọi `enqueue_reconciliation(..., 'ipn_failed')` ở giao dịch riêng. |

Nhánh kiểm lần thử đã `success` đứng trước bước so khớp số tiền với đơn; nhờ vậy nếu cùng `txn_ref` phát sinh khoản thu thứ hai với `vnp_TransactionNo` khác, hàm ghi lại đúng số tiền callback vào lý do tra soát và giữ nguyên bản ghi khoản thu đầu. Xem [vnpay-ipn/index.ts](../../supabase/functions/vnpay-ipn/index.ts), [ipn-results.ts](../../supabase/functions/_shared/ipn-results.ts) và [20261211000030_sua_sau_review.sql](../../supabase/migrations/20261211000030_sua_sau_review.sql).

## 6. Ký và kiểm chữ ký HMAC-SHA512

- URL PAY dùng `vnp_Version = 2.1.0`, `vnp_Command = pay` và `vnp_CurrCode = VND`. Các trường còn lại là `vnp_TmnCode`, `vnp_Amount`, `vnp_TxnRef`, `vnp_OrderInfo`, `vnp_OrderType`, `vnp_Locale`, `vnp_ReturnUrl`, `vnp_IpAddr`, `vnp_CreateDate` và `vnp_ExpireDate`. Số tiền lấy từ DB và nhân 100 cho VNPay. Hai mốc thời gian lấy từ `payments.created_at` và `orders.expires_at`, định dạng theo UTC+7.
- Với PAY, IPN và Return, hàm lấy các trường bắt đầu bằng `vnp_`, loại `vnp_SecureHash` và `vnp_SecureHashType`, sắp tên trường tăng dần rồi mã hóa cả tên và giá trị theo form URL. Dấu cách thành `+`. Các cặp `key=value` nối bằng `&`. Edge ký bằng HMAC-SHA512, biểu diễn chữ ký bằng 128 ký tự hex và so sánh đủ 64 byte khi xác minh. Callback có tên trường `vnp_` lặp bị từ chối.
- QUERYDR ký chuỗi giá trị nối bằng `|` theo đúng thứ tự cố định trong `queryDrRequestOrder` và `queryDrResponseOrder`, dùng chuỗi rỗng cho trường thiếu. `vnp_TransactionDate` lấy từ `payments.created_at` để khớp ngày giờ tạo PAY. Sau khi kiểm chữ ký phản hồi, Edge còn đối chiếu `vnp_TmnCode`, `vnp_TxnRef` và `vnp_Command = querydr`.
- Edge đọc khóa ký từ `VNP_HASH_SECRET`. App nhận URL PAY đã ký và dùng JWT của khách để gọi backend. [vnpay.ts](../../supabase/functions/_shared/vnpay.ts), [payment-start.ts](../../supabase/functions/_shared/payment-start.ts), [reconcile.ts](../../supabase/functions/_shared/reconcile.ts)

## 7. Đối soát QUERYDR và thanh toán lại

`payment_reconciliations` giữ tối đa một việc mở cho mỗi `txn_ref`. Nguồn xếp việc gồm IPN chưa hoàn tất (`gateway_pending`), giao dịch đảo (`reversed`), lỗi ghi IPN hoặc lần thử treo quá 30 phút đủ điều kiện quét (`ipn_failed`), và yêu cầu thanh toán lại (`retry_requested`). Lịch `shopflow-vnpay-reconcile` chạy 5 phút một lần, gọi Edge qua `pg_net` với `reconcile_secret` đọc từ Vault. Worker quét lần thử quá hạn, gắn cờ tra soát cho việc đã chạm ngưỡng 20 lượt hỏi, rồi nhận việc bằng `for update skip locked` với khoảng giãn cách tối thiểu 5 phút giữa hai lần hỏi cùng một `txn_ref`. Xem [20261123000004_payment_reconciliation.sql](../../supabase/migrations/20261123000004_payment_reconciliation.sql), [20261124000006_fix_unlock_guard.sql](../../supabase/migrations/20261124000006_fix_unlock_guard.sql), [20261130000016_don_cum_cron.sql](../../supabase/migrations/20261130000016_don_cum_cron.sql) và [vnpay-reconcile/index.ts](../../supabase/functions/vnpay-reconcile/index.ts).

Khi khách bấm thanh toán lại từ màn kết quả hoặc màn chi tiết đơn, `retry-payment` kiểm tra quyền chủ đơn. Nếu `create_payment_attempt` trả `PAYMENT_UNDER_RECONCILIATION`, Edge gọi `enqueue_retry_for_order` ở giao dịch riêng rồi gọi `reconcileOrder` (qua `claim_order_reconciliation`, tuân thủ cùng điều kiện dưới 20 lượt và cách lần hỏi trước ít nhất 5 phút). Nếu QUERYDR trả kết luận đóng được việc hoặc SQL cho phép mở khóa, Edge gọi lại `create_payment_attempt` đúng một lần trong cùng yêu cầu để cấp URL hoặc trả lỗi trạng thái đơn tương ứng; đơn đã trả tiền, đã hủy, hết hạn hoặc còn đang chờ đối soát sẽ không được cấp URL mới. Xem [retry-payment/index.ts](../../supabase/functions/retry-payment/index.ts), [payment-start.ts](../../supabase/functions/_shared/payment-start.ts), [order_payment_retry.dart](../../lib/features/shop/screens/orders/widgets/order_payment_retry.dart) và [20261127000012_doi_soat_khi_thu_lai.sql](../../supabase/migrations/20261127000012_doi_soat_khi_thu_lai.sql).

| Phản hồi QUERYDR | Cách xử lý |
|---|---|
| `vnp_ResponseCode = '00'`, trạng thái `01` | `record_querydr_pending` lưu `gateway_risk_seen_at`, xóa dấu mở khóa và giữ việc đối soát. |
| `vnp_ResponseCode = '00'`, kết quả khác `01` có dữ liệu hợp lệ | Gọi `confirm_payment`. Kết quả thuộc `ketLuanDuocDoiSoat` đóng việc. Giao dịch đảo hoặc sai tiền tiếp tục chờ xử lý. |
| `vnp_ResponseCode = '91'` | `mark_querydr_not_found` có thể mở khóa lần thử `pending` nếu việc có lý do `retry_requested` hoặc `ipn_failed` và lần thử chưa từng có dấu hiệu `01` hoặc `04`. |
| Mã khác, chữ ký sai hoặc định danh phản hồi lệch | Giữ việc để xử lý sau. |

Dấu mở khóa `querydr_not_found_at` được xóa ngay khi cấp lại URL trên cùng `txn_ref` và `created_at`. Nếu lần thử trước đã `failed`, hệ thống tạo bản ghi `payments` mới với `txn_ref` mới khi đơn còn hạn, không có việc đối soát mở và chưa có lần thử `reversed`. Xem [20261124000005_fix_retry_enqueue.sql](../../supabase/migrations/20261124000005_fix_retry_enqueue.sql), [20261127000011_luu_tin_hieu_querydr.sql](../../supabase/migrations/20261127000011_luu_tin_hieu_querydr.sql) và [reconcile.ts](../../supabase/functions/_shared/reconcile.ts).

### Khi QUERYDR không phản hồi

`reconcileOrder` chỉ đánh dấu `unreachable` khi chính lượt gọi HTTP tới VNPay lỗi mạng, quá hạn chờ 8 giây, trả mã HTTP không thành công hoặc không trả về một JSON object; các trường hợp sai chữ ký, giao dịch đang chờ hay lỗi ghi cơ sở dữ liệu đi theo nhánh riêng và không mở khóa.

`mark_querydr_unreachable` chỉ mở khóa khi đơn còn hạn ở `pending_payment`, chưa `paid`, chưa bật `requires_manual_review` và có việc đối soát mở với lý do `retry_requested`. Lần thử `pending` phải chưa có `response_code`, `transaction_status`, `gateway_risk_seen_at` hay `querydr_not_found_at`, đồng thời đơn chưa có lần thử nào `success` hoặc `reversed`. RPC đóng việc với `resolution = 'querydr_khong_phan_hoi'` và giới hạn tối đa 3 lần mở khóa dạng này cho mỗi `txn_ref`; URL cấp lại vẫn dùng `txn_ref` đó.

Nếu về sau cùng `txn_ref` nhận thêm khoản thu thứ hai hoặc đơn phát sinh cờ tra soát, đơn sẽ hiện ở màn Cần tra soát (mở từ ô "Cần tra soát" trên tab Tổng quan của admin). Sau khi hoàn tiền hoặc đối soát thủ công bên ngoài ứng dụng, admin nhập ghi chú tối thiểu 5 ký tự qua `admin_resolve_review` để đóng các việc đối soát đang mở (`resolution = 'admin_xu_ly'`), tắt `requires_manual_review` và lưu biên bản vào `order_status_history`. Xem [reconcile.ts](../../supabase/functions/_shared/reconcile.ts), [admin_review.dart](../../lib/features/admin/admin_review.dart), [20261211000030_sua_sau_review.sql](../../supabase/migrations/20261211000030_sua_sau_review.sql) và [20261211000031_admin_ma_giam_gia_va_tra_soat.sql](../../supabase/migrations/20261211000031_admin_ma_giam_gia_va_tra_soat.sql).

## 8. Vòng đời đơn, lần thử và lượt mã

### Trạng thái đơn

```mermaid
stateDiagram-v2
    [*] --> pending_payment : Khách đặt đơn
    pending_payment --> confirmed : Admin xác nhận COD hoặc backend xác nhận VNPay
    pending_payment --> paid_out_of_stock : Đã thu VNPay nhưng thiếu hàng
    pending_payment --> cancelled : Hết hạn hoặc hủy hoặc lượt mã hết hiệu lực sau khi thu
    confirmed --> packing : Admin chuyển đang đóng gói
    packing --> shipping : Admin chuyển đang giao
    shipping --> delivered : Admin xác nhận đã giao và ghi paid cho COD
    delivered --> completed : Admin hoàn tất
    confirmed --> cancelled : Admin hoặc khách đủ điều kiện
    packing --> cancelled : Admin hủy
    paid_out_of_stock --> confirmed : Admin cấp lại được hàng
    paid_out_of_stock --> cancelled : Admin đánh dấu chờ hoàn tiền
    cancelled --> cancelled : Thu VNPay đến muộn và gắn cờ hoàn tiền
```

Khách chỉ hủy được đơn của mình khi đang `pending_payment` / `unpaid` hoặc là đơn COD `confirmed` / `unpaid`. Với đơn VNPay, cờ `requires_manual_review`, việc đối soát đang mở hoặc lần thử `success` / `reversed` đều chặn hủy từ phía khách (`PAYMENT_UNDER_REVIEW`). Nhánh hủy hoàn lại tồn kho nếu đơn đã được cấp kho. Xem [20261123000001_init_shopflow_vn.sql](../../supabase/migrations/20261123000001_init_shopflow_vn.sql) và [20261210000022_khach_huy_don.sql](../../supabase/migrations/20261210000022_khach_huy_don.sql).

### Trạng thái lần thử VNPay

```mermaid
stateDiagram-v2
    [*] --> pending : Tạo lần thử
    pending --> pending : Giao dịch 01 hoặc cấp lại URL cùng mã
    pending --> failed : Bị từ chối hoặc sai tiền
    pending --> reversed : Giao dịch 04
    pending --> success : Kết quả 00 và 00 đúng tiền
    failed --> reversed : Kết quả tiếp theo là 04
    failed --> success : Kết quả đến sau xác nhận đúng tiền
    reversed --> failed : Kết quả tiếp theo bị từ chối hoặc sai tiền
    reversed --> success : Kết quả đến sau xác nhận đúng tiền
    success --> success : IPN lặp hoặc gắn cờ thu lần hai cùng mã
```

Khi tạo lần thử mới sau một lần `failed`, PostgreSQL chèn dòng `pending` với `txn_ref` mới. Enum `payment_attempt_status` có giá trị `cancelled`, còn các RPC hủy đơn chỉ cập nhật trạng thái trên bảng `orders`. Xem [20261124000005_fix_retry_enqueue.sql](../../supabase/migrations/20261124000005_fix_retry_enqueue.sql) và [20261211000030_sua_sau_review.sql](../../supabase/migrations/20261211000030_sua_sau_review.sql).

### Hết hạn đơn và trả lượt mã

Hạn ban đầu là 30 phút cho đơn VNPay và 24 giờ cho đơn COD chờ xác nhận. Nếu đơn có áp mã giảm giá, `expires_at` lấy mốc sớm nhất giữa hạn ban đầu và `ends_at` của các mã, đồng thời lưu chung ở `coupon_hold_until`. Tạo lần thử VNPay mới có thể đặt lại hạn 30 phút cho đơn không dùng mã và đang còn trong cửa sổ thanh toán; cấp lại URL trên cùng lần thử giữ nguyên hạn cũ.

Mỗi phút, job `shopflow-cancel-expired-orders` gọi `cancel_expired_orders()` để khóa (`for update skip locked`) và hủy các đơn `pending_payment` / `unpaid` đã quá `expires_at`, ghi lịch sử và gọi `release_coupon_hold`. Hàm đánh dấu nhả cả hai mã trên đơn nếu có, và giảm `used_count` đúng một lần khi hủy đơn đã chốt lượt. Khoản thu VNPay được xác minh sau khi đơn đã hủy vẫn được ghi nhận để admin xử lý hoàn tiền. Xem [20261130000016_don_cum_cron.sql](../../supabase/migrations/20261130000016_don_cum_cron.sql), [20261211000029_hai_ma_va_thanh_toan_lai.sql](../../supabase/migrations/20261211000029_hai_ma_va_thanh_toan_lai.sql) và [20261211000030_sua_sau_review.sql](../../supabase/migrations/20261211000030_sua_sau_review.sql).

## 9. Bằng chứng VNPay sandbox

| Dữ kiện | Giá trị |
|---|---|
| Mã đơn | `DH26112900006` |
| Số tiền | 229.000 VND |
| Ngân hàng | NCB |
| `txn_ref` | `VP6` |
| Mã giao dịch VNPay | `15752868` |
| Thời điểm ghi nhận thu tiền | 11:11:39 UTC ngày 29/11/2026, tức 18:11:39 giờ Việt Nam |
| Trạng thái | IPN chuyển đơn sang `confirmed`. Admin chuyển qua `packing`, `shipping`, `delivered` rồi `completed`. |

Đây là giao dịch VNPay sandbox ghi trong dữ liệu đơn của dự án. Các mốc chuyển trạng thái có trong phần quản lý đơn của [Use case](USE_CASE.md#5-quản-lý-trạng-thái-đơn).

## 10. Cách tự thử VNPay sandbox

1. Đăng nhập bằng tài khoản khách. Thêm sản phẩm, tích chọn dòng cần mua và chọn địa chỉ có phí giao hàng.
2. Mở checkout, kiểm tra tổng tiền và chọn VNPay. Backend cho phép VNPay khi tổng từ 5.000 đến 9.999.999.999 VND.
3. Trong WebView, dùng thẻ test NCB do VNPay công bố trong tài liệu sandbox và làm theo hướng dẫn xác thực trên cổng.
4. Khi quay lại app, đơn chuyển sang `confirmed` và hiển thị đã thanh toán sau khi backend nhận IPN (cập nhật qua lần đọc lại khi đóng WebView hoặc các lượt polling 10 giây tiếp theo).
5. Đăng nhập tài khoản admin, vào tab Đơn hàng để kiểm tra đơn vừa đặt rồi chuyển lần lượt qua Đang đóng gói (`packing`), Đang giao (`shipping`), Đã giao (`delivered`) và Hoàn tất (`completed`). Xem [checkout.dart](../../lib/features/shop/screens/checkout/checkout.dart), [order_successful.dart](../../lib/features/shop/screens/order_successful_screen/order_successful.dart), [admin_shell.dart](../../lib/features/admin/admin_shell.dart) và [admin_orders.dart](../../lib/features/shop/screens/orders/admin_orders.dart).
