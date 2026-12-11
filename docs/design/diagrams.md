# Hệ thống sơ đồ thiết kế của ShopFlow VN

Tài liệu tập hợp sơ đồ kiến trúc, hoạt động, tuần tự và trạng thái của ShopFlow VN.

## Bảng đối chiếu tiêu chí chấm điểm và vị trí sơ đồ

| Loại sơ đồ (Tiêu chí 3 và liên quan) | Sơ đồ cụ thể | Vị trí tài liệu |
|---|---|---|
| Architecture Diagram | Kiến trúc phân tầng và triển khai | [Mục 1](#1-kiến-trúc-hệ-thống-và-triển-khai) |
| Use Case Diagram | Sơ đồ tổng quan 4 tác nhân và 5 nhóm use case (kèm `include` / `extend`) | [USE_CASE.md](USE_CASE.md#sơ-đồ-use-case-tổng) |
| Flowchart / Activity Diagram | Luồng mua hàng đầu cuối và hoạt động của 5 use case | [Mục 2](#2-activity-diagram-luồng-mua-hàng-đầu-cuối), [USE_CASE.md](USE_CASE.md) |
| Sequence Diagram | Đăng nhập, đặt đơn COD hoặc VNPay và các luồng chi tiết | [Mục 3](#3-sequence-diagram), [USE_CASE.md](USE_CASE.md), [THANH_TOAN.md](THANH_TOAN.md) |
| State Diagram | Vòng đời `orders.status` và `payments.status` | [Mục 4](#4-state-diagram-trạng-thái-đơn-hàng-và-thanh-toán), [THANH_TOAN.md](THANH_TOAN.md#8-vòng-đời-đơn-lần-thử-và-lượt-mã) |
| ERD (Tiêu chí 4) | Bốn sơ đồ quan hệ của 21 bảng, lược đồ, view `shipping_provinces` và RLS | [ERD.md](ERD.md#sơ-đồ-erd) |

---

## 1. Kiến trúc hệ thống và triển khai

### Kiến trúc phân tầng (Architecture Diagram)

Ứng dụng Flutter dùng GetX để điều hướng và quản lý trạng thái, gọi Supabase qua HTTPS và gửi JWT cho các thao tác cần đăng nhập. PostgreSQL lưu dữ liệu nghiệp vụ. Theo số liệu ngày 11/12/2026, production có 21 bảng và 43 hàm trong schema `public`. Các migration bật RLS cho 21 bảng. Năm Edge Function chạy trên Deno xử lý tạo đơn, thanh toán VNPay và đối soát.

```mermaid
flowchart TB
    subgraph Client["Tầng ứng dụng Flutter (Android / iOS)"]
        Screens["Screens & Widgets<br/>(HomeScreen_2, StoreScreen, CartScreen, CheckoutScreen, AdminShell...)"]
        Controllers["GetX Controllers<br/>(StoreController, ProductSearchController, CartController, OrderController...)"]
        Repos["Repositories & Gateways<br/>(ProductRepository, CodGateway, VnpayGateway, SupabaseClient)"]
        WV["WebView (webview_flutter)<br/>Mở trang VNPay và chặn Return URL"]

        Screens --> Controllers
        Screens --> Repos
        Controllers --> Repos
        Screens --> WV
    end

    subgraph Supabase["Nền tảng Supabase"]
        Auth["Supabase Auth<br/>(Đăng ký, đăng nhập, cấp JWT, deep link)"]
        PG[("PostgreSQL<br/>21 bảng public có RLS và 43 hàm")]
        Storage["Supabase Storage<br/>(Bucket product-images, avatars)"]
        RT["Supabase Realtime<br/>Publication có orders, order_status_history"]

        subgraph Edge["Supabase Edge Functions (Deno)"]
            EFCreate["create-payment"]
            EFRetry["retry-payment"]
            EFIpn["vnpay-ipn"]
            EFReturn["vnpay-return"]
            EFRecon["vnpay-reconcile"]
            Shared["_shared/<br/>(vnpay.ts, payment-start.ts, reconcile.ts, ipn-results.ts)"]
        end

        Cron["pg_cron + pg_net<br/>Hủy đơn mỗi phút, đối soát mỗi 5 phút khi đã cấu hình Vault"]
        Vault["Supabase Vault<br/>reconcile_secret"]
        Secrets["Biến môi trường của Edge Functions"]
    end

    subgraph External["Dịch vụ bên ngoài"]
        VNPay["Cổng VNPay Sandbox<br/>(PAY vpcpay.html & API QUERYDR)"]
        SMTP["Dịch vụ gửi email xác nhận và đặt lại mật khẩu"]
    end

    Repos -->|"HTTPS + anon key / JWT"| Auth
    Auth -->|"Gửi email"| SMTP
    Auth -->|"Trigger provision_profile"| PG

    Repos -->|"HTTPS PostgREST (SELECT / CRUD theo RLS / RPC)"| PG
    Repos -->|"HTTPS tải ảnh sản phẩm / upload avatar (JWT)"| Storage
    Screens -.->|"Đăng ký kênh cho orders và order_status_history"| RT
    Screens -->|"Đọc lại và polling trạng thái đơn"| Repos

    Repos -->|"HTTPS POST + Bearer JWT"| EFCreate
    Repos -->|"HTTPS POST + Bearer JWT"| EFRetry

    EFCreate --> Shared
    EFRetry --> Shared
    EFIpn --> Shared
    EFReturn --> Shared
    EFRecon --> Shared
    EFCreate -->|"RPC place_order (JWT) & create_payment_attempt (service_role)"| PG
    EFRetry -->|"Kiểm chủ đơn (JWT), create_payment_attempt & đối soát (service_role)"| PG

    WV -->|"HTTPS GET URL PAY đã ký HMAC-SHA512"| VNPay
    VNPay -->|"HTTPS GET IPN server-to-server + vnp_SecureHash"| EFIpn
    WV -.->|"Chặn điều hướng về URL Return"| Screens
    VNPay -.->|"Chuyển hướng trình duyệt nếu mở ngoài app"| EFReturn
    EFRecon -->|"HTTPS POST JSON querydr đã ký HMAC-SHA512"| VNPay
    EFRecon -->|"RPC claim_reconciliations, confirm_payment và các hàm đối soát"| PG
    Cron -->|"SQL nội bộ mỗi phút: cancel_expired_orders()"| PG
    Cron -->|"Đọc reconcile_secret khi chạy"| Vault
    Cron -->|"pg_net HTTPS POST + x-reconcile-secret"| EFRecon
    Edge -->|"Đọc biến môi trường"| Secrets
```

- Flutter lấy `SUPABASE_URL` và `SUPABASE_ANON_KEY` từ `--dart-define`. PostgreSQL dùng GRANT và RLS để giới hạn quyền đọc và ghi. Khách ghi giỏ hàng, yêu thích và các trường hồ sơ được cấp quyền, quản lý địa chỉ qua RPC địa chỉ. Luồng tạo đơn, thanh toán, hủy đơn và gửi đánh giá dùng RPC. [env_config.dart](../../lib/utils/constants/env_config.dart), [migration 0001](../../supabase/migrations/20261123000001_init_shopflow_vn.sql), [migration 0003](../../supabase/migrations/20261123000003_support_schema.sql)
- Edge Functions đọc `VNP_HASH_SECRET`, `SUPABASE_SERVICE_ROLE_KEY` và `RECONCILE_SECRET` từ biến môi trường. Cron đọc `reconcile_secret` từ Vault để gọi `vnpay-reconcile`. [payment-start.ts](../../supabase/functions/_shared/payment-start.ts), [vnpay-reconcile/index.ts](../../supabase/functions/vnpay-reconcile/index.ts), [migration 0016](../../supabase/migrations/20261130000016_don_cum_cron.sql)
- WebView dùng Return URL để quay lại ứng dụng. Backend kiểm chữ ký và dữ liệu IPN hoặc QUERYDR trước khi gọi `confirm_payment`. Từ migration `0032` (12/12/2026), publication `supabase_realtime` có hai bảng `orders` và `order_status_history`, nên app nhận thay đổi trạng thái qua kênh Realtime; polling vẫn giữ làm đường dự phòng. [Luồng thanh toán](USE_CASE.md#4-đặt-hàng-và-thanh-toán)

### Sơ đồ triển khai (Deployment View)

```mermaid
flowchart LR
    subgraph Device["Thiết bị người dùng (Android / iOS)"]
        APK["Ứng dụng Flutter APK / IPA<br/>(GetStorage, SharedPreferences, WebView)"]
        MailClient["Ứng dụng Email trên máy<br/>(Mở deep link vn.shopflow.app://login-callback)"]
    end

    subgraph SupaCloud["Supabase Cloud"]
        Gateway["API Gateway qua HTTPS"]
        GoTrue["Supabase Auth"]
        PostgREST["PostgREST"]
        Realtime["Realtime (orders, order_status_history)"]
        StorageSvc["Storage API<br/>(product-images, avatars)"]
        DenoEdge["Deno Edge Runtime<br/>(5 functions)"]
        DBNode[("PostgreSQL<br/>pg_cron, pg_net, pg_trgm, unaccent, Vault")]
    end

    subgraph ThirdParty["Hạ tầng đối tác"]
        VnpHost["VNPay sandbox (PAY và QUERYDR)"]
        SMTP["Dịch vụ gửi email xác thực"]
    end

    MailClient -->|"Intent / Deep link"| APK
    APK -->|"Yêu cầu HTTPS"| Gateway
    APK -.->|"Đăng ký kênh qua WebSocket"| Realtime
    Gateway --> GoTrue
    Gateway --> PostgREST
    Gateway --> StorageSvc
    Gateway --> DenoEdge
    GoTrue --> DBNode
    PostgREST --> DBNode
    StorageSvc --> DBNode
    DenoEdge -->|"REST nội bộ (JWT / service_role)"| PostgREST
    DBNode -->|"pg_net HTTP POST"| DenoEdge
    GoTrue -->|"Gửi email"| SMTP
    APK -->|"HTTPS WebView"| VnpHost
    VnpHost -->|"HTTPS GET IPN"| DenoEdge
    DenoEdge -->|"HTTPS POST QUERYDR"| VnpHost
```

---

## 2. Activity diagram: Luồng mua hàng đầu cuối

Sơ đồ đi từ đăng nhập, chọn sản phẩm và đặt đơn đến giao hàng và gửi đánh giá. Các nhánh thanh toán thể hiện cách COD và VNPay xác nhận đơn.

```mermaid
flowchart TD
    Start(["Khách mở ứng dụng ShopFlow VN"]) --> HasSession{"Đã có phiên đăng nhập?"}
    HasSession -->|"Chưa"| AuthFlow["Đăng ký + xác nhận email hoặc Đăng nhập"]
    AuthFlow --> RoleCheck{"RoleGate kiểm profiles.role"}
    HasSession -->|"Đã có"| RoleCheck

    RoleCheck -->|"admin"| AdminSwitch["Vào AdminShell (có thể bấm Xem như khách)"]
    RoleCheck -->|"customer"| Browse["Duyệt Trang chủ / Cửa hàng, Tìm kiếm & Lọc sản phẩm Mykonos"]
    AdminSwitch --> Browse

    Browse --> ViewDetail["Mở trang chi tiết sản phẩm (ảnh, tháp hương, đánh giá)"]
    ViewDetail --> HasVar{"Sản phẩm có biến thể dung tích?"}
    HasVar -->|"Có (50ml / 100ml)"| PickVar["Chọn dung tích và số lượng"]
    HasVar -->|"Không"| PickQty["Chọn số lượng"]
    PickVar --> AddCart["Thêm vào giỏ hàng trên server (cart_items)"]
    PickQty --> AddCart

    AddCart --> OpenCart["Mở CartScreen: tích chọn món muốn mua, chỉnh số lượng"]
    OpenCart --> OpenCheckout["Mở CheckoutScreen: chọn địa chỉ, nhập tối đa 2 mã (freeship + sản phẩm)"]
    OpenCheckout --> Quote["Server chạy quote_checkout tính tiền hàng, phí ship, giảm giá"]
    Quote --> ConfirmOrder["Khách xác nhận -> create-payment gọi place_order chụp đơn (pending_payment / unpaid)"]

    ConfirmOrder --> PayMethod{"Phương thức thanh toán?"}

    PayMethod -->|"COD"| WaitCod["Đơn COD chờ xác nhận (tối đa 24 giờ)"]
    WaitCod --> CodDecision{"Quản trị xử lý hoặc quá hạn?"}
    CodDecision -->|"Quá hạn / Khách hoặc Admin hủy"| Cancelled(["Đơn chuyển sang cancelled, trả lượt mã"])
    CodDecision -->|"Admin gọi confirm_cod_order"| Confirmed["Đơn confirmed (đã chốt mã và trừ kho)"]

    PayMethod -->|"VNPay"| OpenVnpay["Tạo lần thử và mở URL PAY (hạn tối đa 30 phút)"]
    OpenVnpay --> VnpOutcome{"Kết quả từ IPN / QUERYDR?"}
    VnpOutcome -->|"Chưa xác nhận thu tiền"| Pending["Đơn vẫn chờ thanh toán"]
    Pending -->|"Còn hạn và đủ điều kiện thanh toán lại"| OpenVnpay
    Pending -->|"Quá hạn và còn unpaid"| Cancelled
    VnpOutcome -->|"Đã thu nhưng không chốt được lượt mã"| Refund["Bật cờ tra soát để xử lý hoàn tiền"] --> Cancelled
    VnpOutcome -->|"Đã thu, chốt được lượt mã nhưng thiếu kho"| OutOfStock["paid_out_of_stock (bật cờ cần tra soát)"]
    VnpOutcome -->|"Đã thu, chốt được lượt mã và đủ kho"| Confirmed
    OutOfStock -->|"Admin nhập hàng và cấp lại"| Confirmed
    OutOfStock -->|"Admin đánh dấu cần hoàn tiền"| Refund

    Confirmed --> Packing["Admin chuyển sang packing (đóng gói)"]
    Packing --> Shipping["Admin chuyển sang shipping (đang giao)"]
    Shipping --> Delivered["Admin chuyển sang delivered (đơn COD ghi paid)"]
    Delivered --> Completed["Admin chuyển sang completed (hoàn tất đơn)"]
    Delivered -.->|"Có thể đánh giá từ lúc đã giao"| ReviewOpt
    Completed --> ReviewOpt{"Khách đánh giá sản phẩm?"}
    ReviewOpt -->|"Có"| SubmitReview["Gửi sao & nhận xét (submit_product_review -> cập nhật điểm sản phẩm)"] --> Done(["Kết thúc hành trình mua hàng"])
    ReviewOpt -->|"Không"| Done
```

---

## 3. Sequence diagram

### 3.1. Đăng nhập và phân luồng vai trò (Login + RoleGate)

`RoleGate` trong [admin_shell.dart](../../lib/features/admin/admin_shell.dart) phân màn hình theo `profiles.role`. PostgreSQL kiểm quyền đọc bằng RLS và kiểm vai trò trong các RPC quản trị.

```mermaid
sequenceDiagram
    autonumber
    actor U as "Người dùng"
    participant Login as "LoginScreen"
    participant Auth as "Supabase Auth"
    participant Storage as "GetStorage (Local)"
    participant Gate as "RoleGate"
    participant DB as "PostgreSQL (profiles + RLS)"
    participant Shell as "AdminShell / NavigationMenu"

    U->>Login: Nhập email, mật khẩu và bấm Đăng nhập
    Login->>Login: Kiểm tra form và tạm tắt cờ dangChoXacNhanEmail
    Login->>Auth: signInWithPassword(email, password)
    alt Thông tin đăng nhập sai
        Auth-->>Login: AuthException
        Login-->>U: Hiện thông báo tiếng Việt (TText.authErrorMessage)
    else Đăng nhập hợp lệ
        Auth-->>Login: AuthResponse (User + Session JWT)
        Login->>Storage: Ghi khóa UID = currentUser.id
        Login->>Gate: Get.offAll RoleGate
        Gate->>DB: canManageOrders đọc profiles.role theo auth.uid()
        DB-->>Gate: Dòng hồ sơ theo policy p_self
        alt profiles.role == 'admin'
            Gate->>Shell: Dựng AdminShell (Tổng quan, Đơn hàng, Khách hàng, Mã giảm giá, Tài khoản)
            Shell-->>U: Hiển thị Chế độ quản trị
        else Vai trò khác hoặc lỗi đọc
            Gate->>Shell: Dựng NavigationMenu (Trang chủ, Cửa hàng, Yêu thích, Tài khoản)
            Shell-->>U: Hiển thị giao diện mua sắm
        end
    end
```

### 3.2. Đặt hàng và thanh toán (COD & VNPay)

Luồng đặt đơn đi từ màn checkout qua `create-payment`. Với VNPay, sơ đồ minh họa nhánh IPN xác nhận thành công và đủ kho. [checkout.dart](../../lib/features/shop/screens/checkout/checkout.dart), [create-payment/index.ts](../../supabase/functions/create-payment/index.ts), [vnpay-ipn/index.ts](../../supabase/functions/vnpay-ipn/index.ts), [THANH_TOAN.md](THANH_TOAN.md)

```mermaid
sequenceDiagram
    autonumber
    actor K as "Khách"
    participant App as "CheckoutScreen / OrderSuccessfulScreen"
    participant PayFn as "create-payment"
    participant DB as "PostgreSQL RPC"
    participant RT as "Supabase Realtime"
    participant WV as "WebView VNPay"
    participant VP as "VNPay Sandbox"
    participant IPN as "vnpay-ipn"

    K->>App: Chọn địa chỉ, nhập mã freeship + mã sản phẩm, chọn COD hoặc VNPay
    App->>DB: quote_checkout(p_address_id, p_coupon_code, p_ship_coupon_code)
    DB-->>App: Tiền hàng, phí ship, tiền giảm, tổng thanh toán, vnpay_available

    K->>App: Bấm Đặt hàng COD hoặc Thanh toán bằng VNPay
    App->>DB: quote_checkout (đối chiếu báo giá không đổi trước khi gửi)
    DB-->>App: Báo giá khớp
    App->>PayFn: POST address_id, method, coupon_code, ship_coupon_code, note + Bearer JWT
    PayFn->>PayFn: Xác thực JWT qua /auth/v1/user và kiểm cấu hình nếu chọn VNPay
    PayFn->>DB: RPC place_order (JWT khách) gọi prepare_checkout
    DB->>DB: Khóa món cart_items (selected=true), kiểm kho, địa chỉ, phân loại 2 mã
    DB->>DB: INSERT orders (pending_payment/unpaid), order_items, order_status_history và xóa món đã đặt khỏi giỏ
    DB-->>PayFn: order_id, order_code, total_vnd

    alt Khách chọn COD
        PayFn-->>App: order_id, order_code, total_vnd, payment_url = null
        App->>DB: SELECT orders (hiển thị trạng thái chờ xác nhận)
        App-->>K: Đã đặt đơn COD (chờ Admin gọi confirm_cod_order)
    else Khách chọn VNPay
        PayFn->>DB: Kiểm chủ đơn rồi gọi create_payment_attempt với p_order_id bằng service_role
        DB-->>PayFn: txn_ref (VP...), amount_vnd, created_at
        PayFn->>DB: Đọc expires_at, status, payment_status của đơn
        PayFn->>PayFn: Ký URL PAY bằng HMAC-SHA512 (vnp_Amount = amount_vnd * 100)
        PayFn-->>App: order_id, order_code, total_vnd, payment_url
        App->>RT: Đăng ký kênh cho dòng orders, đợi tối đa 5 giây
        Note over App,RT: Từ migration 0032, kênh phát sự kiện, app vẫn đọc lại qua PostgREST để dự phòng
        App->>WV: Mở payment_url trên WebView
        K->>WV: Thực hiện thanh toán trên VNPay sandbox
        WV->>VP: Gửi thông tin thanh toán
        par IPN xác nhận đã thu tiền và đủ kho
            VP->>IPN: GET /vnpay-ipn kèm tham số vnp_* và vnp_SecureHash
            IPN->>IPN: Kiểm HMAC-SHA512, vnp_TmnCode và định dạng txn_ref
            IPN->>DB: confirm_payment bằng service_role
            DB->>DB: Khóa orders rồi payments, kiểm hai mã 00 và đối chiếu số tiền
            DB->>DB: Ghi success, chốt mã nếu có, trừ kho và chuyển sang confirmed / paid
            DB-->>IPN: ok
            IPN-->>VP: HTTP 200 với RspCode = 00 và Message = Confirm Success
        and Trình duyệt quay lại ứng dụng
            VP-->>WV: Redirect về VNP_RETURN_URL
            WV-->>App: Chặn Return URL và đóng WebView
            App->>DB: Đọc lại orders, đọc lần thử mới nhất nếu đơn còn pending_payment
            loop Mỗi 10 giây, tối đa 5 phút khi còn chờ
                App->>DB: Đọc lại trạng thái đơn
            end
        end
        DB-->>App: status = confirmed, payment_status = paid
        App-->>K: Hiển thị Đặt hàng thành công
    end
```

---

## 4. State diagram: Trạng thái đơn hàng và thanh toán

### 4.1. Trạng thái xử lý đơn hàng (`orders.status`)

`orders.status` dùng enum `public.order_status` với tám giá trị trong sơ đồ. `orders.payment_status` dùng enum `public.payment_status_t` với `unpaid`, `paid`, `failed` và `refunded`. [Migration 0001](../../supabase/migrations/20261123000001_init_shopflow_vn.sql)

```mermaid
stateDiagram-v2
    [*] --> pending_payment : place_order tạo đơn mới (payment_status = unpaid)

    pending_payment --> confirmed : confirm_payment khi đã thu tiền, chốt được lượt mã và đủ kho
    pending_payment --> confirmed : confirm_cod_order (Admin xác nhận COD, trừ kho, unpaid)
    pending_payment --> paid_out_of_stock : confirm_payment khi đã thu tiền, chốt được lượt mã nhưng thiếu kho
    pending_payment --> cancelled : Khách hủy đơn đủ điều kiện hoặc admin gọi advance_order_status
    pending_payment --> cancelled : cancel_expired_orders (pg_cron hủy đơn quá hạn)
    pending_payment --> cancelled : confirm_payment khi lượt mã không còn dùng được

    paid_out_of_stock --> confirmed : resolve_paid_out_of_stock (retry_stock, cấp kho thành công)
    paid_out_of_stock --> cancelled : resolve_paid_out_of_stock (request_refund, bật cờ chờ hoàn tiền)

    confirmed --> packing : advance_order_status (Admin đóng gói)
    confirmed --> cancelled : customer_cancel_order (chỉ đơn COD còn unpaid)
    confirmed --> cancelled : advance_order_status (Admin hủy, hoàn kho, bật tra soát nếu đã paid)

    packing --> shipping : advance_order_status (Admin giao cho vận chuyển)
    packing --> cancelled : advance_order_status (Admin hủy, hoàn kho, bật tra soát nếu đã paid)

    shipping --> delivered : advance_order_status (Admin xác nhận đã giao, COD ghi paid)
    delivered --> completed : advance_order_status (Admin hoàn tất đơn)

    cancelled --> cancelled : Thu tiền muộn, ghi paid và bật cờ tra soát
```

### 4.2. Trạng thái lần thử thanh toán (`payments.status`)

`payments.status` dùng enum `public.payment_attempt_status` gồm `pending`, `success`, `failed`, `cancelled` và `reversed`. Chỉ mục `payments_one_pending_per_order` giới hạn mỗi đơn có tối đa một lần thử `pending`. [Migration 0001](../../supabase/migrations/20261123000001_init_shopflow_vn.sql), [migration 0004](../../supabase/migrations/20261123000004_payment_reconciliation.sql)

```mermaid
stateDiagram-v2
    [*] --> pending : create_payment_attempt sinh txn_ref mới

    pending --> pending : Trạng thái giao dịch 01, lưu tín hiệu và xếp việc đối soát
    pending --> pending : QUERYDR mở khóa ký lại URL khi đủ điều kiện
    pending --> success : confirm_payment nhận 00/00 và số tiền khớp
    pending --> failed : Cổng từ chối hoặc số tiền lệch ở nhánh 00/00
    pending --> reversed : Nhận trạng thái giao dịch đảo 04 (gắn cờ tra soát)

    reversed --> reversed : Đối soát QUERYDR chưa có kết luận cuối
    reversed --> success : Kết quả 00/00 đến muộn và số tiền khớp
    reversed --> failed : Kết quả từ chối cuối hoặc lệch số tiền

    failed --> reversed : Kết quả trạng thái giao dịch 04 đến sau
    failed --> success : Kết quả 00/00 đến muộn và số tiền khớp

    success --> success : IPN trùng (already_processed) hoặc thu trùng mã (duplicate_payment_for_order)

    state "cancelled" as attempt_cancelled
    note right of attempt_cancelled
        Enum có giá trị này.
        Các luồng thanh toán trong repo
        dùng bốn trạng thái còn lại.
    end note
```

---

## 5. Ghi chú cách xem sơ đồ

- GitHub hiển thị sơ đồ từ các khối Mermaid trong Markdown. Có thể mở bản xem trước Mermaid trong VS Code khi xem cục bộ.
