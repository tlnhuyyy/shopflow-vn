# Sơ đồ ShopFlow VN

Sơ đồ dựa trên Flutter, Edge Functions và migration 0001 đến 0023. Bản ngày 27/11/2026 được cập nhật ngày 08/12 và 10/12 để ghi thêm `wishlists`, lịch cron 0016, dữ liệu Mykonos 0019, dung tích 0020, màn admin xem tài khoản, `customer_cancel_order`, ảnh và coupon demo.

| Tiêu chí | Tài liệu đối chiếu |
|---|---|
| 1. Ứng dụng lập trình | [USE_CASE.md](USE_CASE.md) trỏ tới màn hình, controller và RPC theo file và dòng. Kiến trúc nằm ở mục 1. |
| 2. Năm use case | [USE_CASE.md](USE_CASE.md) có sơ đồ tổng, năm sequence và các bảng về điều kiện, luồng, kết quả. |
| 3. Sơ đồ | Trang này có kiến trúc, activity và cách chọn phương thức. Sơ đồ use case và sequence ở [USE_CASE.md](USE_CASE.md), sơ đồ tiền và trạng thái ở [THANH_TOAN.md](THANH_TOAN.md), mô hình dữ liệu ở [ERD.md](ERD.md). |
| 4. Cơ sở dữ liệu | [ERD.md](ERD.md) mô tả khóa, quan hệ, view, RLS và ACL. Mốc production 08/12/2026 có 21 bảng và 167 cột. |
| 5. Thanh toán | [THANH_TOAN.md](THANH_TOAN.md) có PAY, IPN, Return, QUERYDR, thử lại, chữ ký và cron hết hạn. |

Các sơ đồ mô tả đường đi trong code. Kết quả các lượt thử có ghi ngày ở tài liệu tính năng tương ứng.

## 1. Kiến trúc

```mermaid
flowchart TB
    subgraph Client["Ứng dụng Flutter"]
        UI["Screens và Widgets"]
        CTRL["Controllers / trạng thái màn hình"]
        DATA["Repository / Supabase client"]
        WV["WebView Android hoặc iOS"]
        UI --> CTRL --> DATA
        CTRL --> WV
    end
    subgraph Backend["Supabase"]
        Auth["Auth: đăng ký và đăng nhập"]
        PG[("PostgreSQL: 21 bảng public, RLS, RPC")]
        RT["Realtime nếu publication được cấu hình"]
        Create["create-payment"]
        Retry["retry-payment"]
        IPN["vnpay-ipn: GET và kiểm chữ ký"]
        Return["vnpay-return: chỉ HTML hiển thị"]
        Recon["vnpay-reconcile / shared reconcile.ts"]
        Secret["Edge Function secrets"]
        Cron["pg_cron: hủy đơn mỗi phút; gọi vnpay-reconcile mỗi 5 phút"]
    end
    VP["VNPay PAY và QUERYDR"]
    Ops["Tác nhân vận hành có secret"]
    DATA --> Auth
    DATA -->|"SELECT / CRUD được cấp quyền / RPC"| PG
    DATA --> Create
    DATA --> Retry
    Create -->|"place_order / create_payment_attempt"| PG
    Retry -->|"kiểm chủ đơn / thử lại / đối soát"| PG
    Retry --> Recon
    Create --> Secret
    Retry --> Secret
    Recon --> Secret
    IPN --> Secret
    Return --> Secret
    WV --> VP
    VP -->|"IPN server-to-server"| IPN
    VP -.->|"Return; app có thể chặn trước khi tải"| Return
    IPN -->|"confirm_payment"| PG
    Recon -->|"POST querydr"| VP
    Recon -->|"confirm_payment / lưu tín hiệu / đóng việc"| PG
    Ops -->|"POST có secret vận hành"| Recon
    Cron -->|"cancel_expired_orders"| PG
    Cron -->|"pg_net POST, secret đọc từ Vault"| Recon
    PG -.-> RT
    RT -.-> CTRL
    CTRL -->|"đọc lại / polling"| DATA
```

App đọc theo RLS và chỉ ghi vào các cột được cấp ở giỏ hàng, địa chỉ và hồ sơ. Đơn, dòng đơn và lần thanh toán được ghi qua backend. RPC kiểm role khi admin đổi trạng thái. Khách gửi đánh giá qua RPC.

Khóa ký VNPay nằm trong Edge Function secrets. IPN và QUERYDR đã xác minh cùng gọi `confirm_payment`. Return chỉ hiển thị. Ngày 08/12/2026, `cron.job` trên production có `shopflow-cancel-expired-orders` chạy mỗi phút và `shopflow-vnpay-reconcile` chạy mỗi 5 phút. Migration 0016 bỏ job hủy đơn trùng và cấu hình lịch đối soát đọc secret từ Vault khi chạy. App đăng ký Realtime nhưng migration chưa thêm bảng vào publication, nên app vẫn đọc lại dữ liệu và polling.

## 2. Use case

Sơ đồ tổng chia thành khách chưa đăng nhập, khách đã đăng nhập, quản trị và hệ thống VNPay. Tài liệu ghi cụ thể quyền giỏ hàng, đặt đơn và phần app hỗ trợ lọc giá, tìm không dấu. [Năm use case](USE_CASE.md).

## 3. Đặt hàng và thanh toán

```mermaid
flowchart TD
    A(["Khách mở checkout"]) --> B{"Có session?"}
    B -->|"Không"| Login["Báo lỗi phiên (UNAUTHENTICATED), khách tự đăng nhập lại"]
    Login --> B
    B -->|"Có"| C["Chọn địa chỉ, coupon, phương thức"]
    C --> Q["quote_checkout trả tiền và vnpay_available"]
    Q --> D["Khách xác nhận; app lấy lại báo giá"]
    D --> E{"Giá còn như đã hiển thị?"}
    E -->|"Không"| Q
    E -->|"Có"| F["POST create-payment; không gửi tiền"]
    F --> G["place_order gọi prepare_checkout kiểm và ghi snapshot"]
    G --> H{"Hợp lệ?"}
    H -->|"Không"| Err["Hiển thị lỗi giỏ, kho, địa chỉ hoặc coupon"]
    H -->|"Có"| I{"COD hay VNPay?"}
    I -->|"COD"| Cod["pending_payment / unpaid; chờ confirm_cod_order"]
    I -->|"VNPay"| Att["create_payment_attempt; đọc lại đơn; ký URL"]
    Att --> Sub["Subscribe Realtime; đợi tối đa 5 giây"]
    Sub --> Web["Mở WebView VNPay"]
    Web --> Close["Return bị chặn hoặc khách đóng WebView"]
    Close --> Read["Đọc lại DB; polling 10 giây tối đa 5 phút"]
    Read --> Status{"Trạng thái DB?"}
    Status -->|"paid và không cần xử lý tay"| OK(["Hiển thị thành công"])
    Status -->|"cancelled hoặc cần xử lý tay"| Review["Hiện trạng thái và hướng dẫn xử lý"]
    Status -->|"chưa kết luận"| Wait["Đang xác nhận; cho kiểm tra lại"]
    Wait --> Retry{"Khách thử thanh toán lại khi còn hạn?"}
    Retry -->|"Có"| Guard["retry-payment kiểm chủ đơn và guard đối soát"]
    Guard --> GR{"Được cấp URL?"}
    GR -->|"Có"| Sub
    GR -->|"Không"| Review
    Retry -->|"Không"| Exp["Cron hủy đơn pending unpaid hết hạn"]
    Exp --> Review
```

Ghi đơn, tạo lần thử và xử lý IPN là các giao dịch riêng. Đơn có thể đã tạo trong lúc URL thanh toán chưa sẵn sàng. IPN và QUERYDR chạy độc lập với WebView. RPC khóa đơn trước, rồi khóa lần thanh toán. Khi cấp kho, RPC còn khóa coupon, biến thể và sản phẩm theo thứ tự trong hàm. [Xác minh tiền và mã phản hồi](THANH_TOAN.md).

## 4. Trình tự thanh toán và Return

IPN có thể tới trước hoặc sau Return. Edge gọi `create_payment_attempt` để ghi lần thử. App chờ đăng ký Realtime tối đa 5 giây rồi mở WebView. IPN trùng trả `RspCode=02`. [Sơ đồ thành công, Return, QUERYDR và thử lại](THANH_TOAN.md).

## 5. Trạng thái đơn và payment

Sơ đồ tiền theo dõi riêng `orders.status`, `orders.payment_status` và `payments.status`, gồm `paid_out_of_stock`, `reversed`, thu muộn và cờ cần xử lý. COD xác nhận bằng `confirm_cod_order`; `advance_order_status` dùng cho các bước giao hàng. Từ migration 0022, khách tự hủy được đơn chưa thu tiền bằng `customer_cancel_order`. App chưa tự chuyển đơn sang `completed` sau N ngày và chưa tự hoàn tiền. [Trạng thái thanh toán](THANH_TOAN.md), [UC5](USE_CASE.md#5-quản-lý-trạng-thái-đơn).

## 6. Phương thức thanh toán

```mermaid
flowchart LR
    Choose{"Phương thức checkout"}
    Choose -->|"Mặc định"| COD["COD"]
    Choose -->|"Android/iOS và tiền trong giới hạn"| VNPay["VNPay qua WebView"]
    COD --> Pending["Đặt đơn; admin xác nhận và cấp kho"]
    Pending --> Delivered["Admin giao thành công; ghi paid"]
    VNPay --> URL["create-payment ký URL PAY"]
    URL --> Callback["IPN kiểm chữ ký và xác nhận"]
    URL --> Recover["QUERYDR phục hồi kết quả chưa rõ"]
    Callback --> DB["confirm_payment ghi kết quả DB"]
    Recover --> DB
```

COD cho phép xử lý đơn và thu tiền khi giao. VNPay dùng URL đã ký và `webview_flutter`, không cần SDK ví riêng. App hỗ trợ VNPay trên Android/iOS với số tiền 5.000 đến 9.999.999.999 VND. Enum có `cod` và `vnpay`. Migration 0002 bỏ bảng thông tin xác thực PayHere.
