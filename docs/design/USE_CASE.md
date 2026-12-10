# Năm use case của ShopFlow VN

Năm use case dưới đây theo các màn hình Flutter, Edge Functions và migration 0001–0023. Dữ liệu demo từ migration 0019 gồm 18 sản phẩm nước hoa Mykonos trong ba danh mục Nam, Nữ và Unisex. Từ 0020, California Blue, California Signature, Enchanted và Aphrodite yêu cầu chọn dung tích 50ml hoặc 100ml khi xem sản phẩm và thêm vào giỏ. Các migration 0021–0023 bổ sung xem tài khoản cho admin, tự hủy đơn cho khách, ảnh sản phẩm và coupon demo. Phần quản lý đơn có lịch sử đơn `DH26112900006` khi thao tác trên trình giả lập Android. Thông tin triển khai RPC cấp và thu quyền admin từ 0014 nằm trong [Kiến trúc](../../ARCHITECTURE.md). Xem thêm [ERD](ERD.md) và [Thanh toán](THANH_TOAN.md).

## Sơ đồ use case tổng

Sơ đồ Mermaid dùng nút bo tròn cho use case. Khách đã đăng nhập có thể duyệt sản phẩm. Màn quản trị dành cho tài khoản có `profiles.role = 'admin'`, và DB kiểm quyền mỗi khi thực hiện thao tác quản trị.

```mermaid
flowchart LR
    Guest["Khách chưa đăng nhập"]
    Customer["Khách đã đăng nhập"]
    Admin["Quản trị"]
    VNPay["Hệ thống VNPay"]
    subgraph SF["ShopFlow VN"]
        U1(["1. Đăng ký / Đăng nhập"])
        U2(["2. Duyệt sản phẩm / Tìm kiếm / Lọc"])
        U3(["3. Quản lý giỏ hàng"])
        U4(["4. Đặt hàng và Thanh toán"])
        U5(["5. Quản lý trạng thái đơn"])
        Address(["Quản lý địa chỉ giao hàng"])
        Verify(["Nhận IPN và hỏi QUERYDR"])
    end
    Guest --> U1
    Customer --> U2
    Customer --> U3
    Customer --> U4
    Customer --> U5
    Customer --> Address
    Admin --> U1
    Admin --> U5
    U4 -.-> Address
    U4 -.-> Verify
    VNPay --> Verify
    Verify -.-> U5
```

## 1. Đăng ký và đăng nhập

```mermaid
sequenceDiagram
    actor K as Khách
    participant UI as SignupScreen / LoginScreen
    participant Auth as Supabase Auth
    participant DB as PostgreSQL
    alt Đăng ký
        K->>UI: Nhập thông tin và xác nhận mật khẩu
        UI->>UI: Kiểm form và hai mật khẩu khớp
        UI->>Auth: signUp(email, password, metadata)
        Auth->>DB: Tạo auth.users
        DB->>DB: Trigger provision_profile tạo profiles
        Auth-->>UI: user và session nếu có
        alt Có session
            UI-->>K: Mở NavigationMenu
        else Có user nhưng chưa có session
            UI-->>K: Về đăng nhập, yêu cầu xác nhận email
        end
    else Đăng nhập
        K->>UI: Nhập email và mật khẩu
        UI->>Auth: signInWithPassword
        Auth-->>UI: Session hoặc AuthException
        UI-->>K: Mở NavigationMenu hoặc thông báo lỗi
    end
```

| Mục | Mô tả |
|---|---|
| Tiền điều kiện | Kết nối Supabase; đăng ký cần form hợp lệ, mật khẩu ít nhất 6 ký tự và xác nhận khớp; đăng nhập cần tài khoản hợp lệ |
| Luồng chính | Auth tạo user, trigger tạo hồ sơ với vai trò mặc định `customer`; đăng nhập nhận session và mở giao diện mua sắm |
| Luồng thay thế | Không có session sau đăng ký: hướng dẫn xác nhận email. AuthException: hiển thị thông báo tiếng Việt. Form sai: chưa gọi Auth |
| Hậu điều kiện | Có hồ sơ tương ứng user khi đăng ký; chỉ có quyền authenticated sau khi có session. App không tự cấp vai trò admin |

Hai màn hình gọi Auth API để đăng ký và đăng nhập. Khi có tài khoản mới, trigger `provision_profile` tạo hồ sơ. [handleSignUp](../../lib/features/authentication/screens/signup/signup.dart#L54), [_signIn](../../lib/features/authentication/screens/login/login.dart#L34), [provision_profile](../../supabase/migrations/20261123000003_support_schema.sql#L118).

Migration 0001 giới hạn các cột hồ sơ ứng dụng được sửa. Trigger `trg_guard_profile_role` chặn thay đổi vai trò trái phép, còn RPC `set_profile_role` chỉ cấp EXECUTE cho `service_role`. Từ 08/12/2026, màn đăng nhập dùng email và mật khẩu. Nút Google và Facebook đã được gỡ vì chưa cấu hình OAuth ở phía nhà cung cấp. Mã giao diện cũ còn trong `social_buttons.dart` và hiện không có màn hình nào gọi. Chức năng quên mật khẩu dùng `resetPasswordForEmail` với liên kết `vn.shopflow.app://login-callback`. Khi đăng ký, Supabase Auth gửi email xác nhận qua SMTP Gmail. Sau đăng nhập, `RoleGate` đưa admin vào `AdminShell` (Tổng quan, Đơn hàng, Khách hàng, Mã giảm giá, Tài khoản) và đưa khách vào `NavigationMenu`. Khách cần đăng nhập để vào màn duyệt sản phẩm. [Migration 0001](../../supabase/migrations/20261123000001_init_shopflow_vn.sql), [đăng nhập](../../lib/features/authentication/screens/login/login.dart), [nút đăng nhập mạng xã hội](../../lib/features/authentication/screens/login/widgets/social_buttons.dart), [khôi phục mật khẩu](../../lib/features/authentication/screens/login/password_recovery.dart), [phân màn theo vai trò](../../lib/features/admin/admin_shell.dart).

## 2. Duyệt, tìm kiếm và lọc sản phẩm

```mermaid
sequenceDiagram
    actor K as Khách
    participant UI as Danh sách / SearchScreen
    participant C as Repository / ProductSearchController
    participant DB as Supabase PostgREST và RLS
    K->>UI: Mở danh sách sản phẩm
    UI->>C: fetchProducts
    C->>DB: SELECT products, product_variations, brands; is_active=true
    DB-->>UI: Sản phẩm theo created_at rồi id giảm dần
    K->>UI: Nhập tên, chọn danh mục hoặc thương hiệu
    UI->>C: updateSearch / updateFilters
    C->>DB: SELECT với ILIKE trên title HOẶC description và bộ lọc tên quan hệ
    Note over C,DB: Dùng inner join khi lọc quan hệ; giới hạn 20 kết quả
    DB-->>C: Các dòng được RLS cho đọc
    C-->>UI: searchResults
    UI-->>K: Danh sách hoặc không tìm thấy sản phẩm
```

| Mục | Mô tả |
|---|---|
| Tiền điều kiện | Có dữ liệu sản phẩm đang hoạt động; các bảng danh mục cho anon/authenticated SELECT |
| Luồng chính | Duyệt danh sách theo `created_at` rồi `id` giảm dần để phân trang không trùng hay sót. Tìm với ILIKE trên `products.title` hoặc `products.description`. Bộ lọc dùng tên danh mục và thương hiệu, chỉ liệt kê mục còn sản phẩm đang bán (`products!inner`, `is_active = true`). Tìm kiếm trả tối đa 20 kết quả |
| Luồng thay thế | Không khớp: màn hình rỗng có hướng dẫn đổi từ khóa. Lỗi truy vấn: controller ghi lỗi ra log và tắt loading; chưa có thông báo lỗi tìm kiếm riêng |
| Hậu điều kiện | Chỉ đọc dữ liệu; không thay đổi giá hoặc tồn kho |

Màn tìm kiếm truy vấn trực tiếp, hiện lọc theo danh mục và thương hiệu. `priceRange` chưa được dùng trong truy vấn. DB có `vn_normalize`, `trg_products_search` và chỉ mục `search_text`, còn màn hình hiện dùng ILIKE trên tên và mô tả. [product_repository.dart](../../lib/utils/repository/product_repository.dart#L7), [search_screen.dart](../../lib/features/shop/screens/search_screen/search_screen.dart#L11), [search_controller.dart](../../lib/features/shop/screens/search_screen/controller/search_controller.dart#L38), [filer_drawer.dart](../../lib/features/shop/screens/search_screen/widgets/filer_drawer.dart), [migration 0001](../../supabase/migrations/20261123000001_init_shopflow_vn.sql).

`prod_read` cho khách đọc sản phẩm đang hoạt động, còn `var_read` kiểm quyền đọc sản phẩm cha trước khi trả biến thể. Role `anon` được SELECT danh mục, thương hiệu, sản phẩm, biến thể và biểu phí vận chuyển. Với coupon, policy `coup_admin` cho admin SELECT. Khách kiểm mã qua RPC checkout. [Migration 0001](../../supabase/migrations/20261123000001_init_shopflow_vn.sql).

Từ danh sách, khách mở chi tiết để xem ảnh, mô tả, chọn biến thể và đọc đánh giá nếu cấu hình cho phép. Bộ lọc tìm kiếm hiện chưa có tiêu chí đánh giá. [product_detail.dart](../../lib/features/shop/products/product_detail.dart).

## 3. Quản lý giỏ hàng

```mermaid
sequenceDiagram
    actor K as Khách đã đăng nhập
    participant UI as Sản phẩm / CartScreen
    participant C as CartController
    participant DB as PostgREST và PostgreSQL
    K->>UI: Chọn biến thể và số lượng để thêm
    UI->>C: addToCart
    C->>C: Kiểm session, tuần tự hóa thao tác
    C->>DB: Đọc products và biến thể để xác định dòng
    C->>DB: SELECT cart_items của mình
    alt Chưa có dòng
        C->>DB: INSERT user_id, product_id, variation_id, quantity
    else Đã có dòng
        C->>DB: UPDATE quantity với điều kiện quantity cũ
    end
    Note over C,DB: CHECK 1..999; unique dòng; FK biến thể đúng sản phẩm; RLS c_own
    C->>DB: Tải lại giỏ cùng giá sản phẩm / biến thể
    DB-->>UI: Giỏ đã đồng bộ
    opt Xóa sản phẩm
        K->>C: removeFromCart
        C->>DB: DELETE theo user_id và dòng / sản phẩm
        C->>DB: Tải lại giỏ
    end
```

| Mục | Mô tả |
|---|---|
| Tiền điều kiện | Có session; sản phẩm còn hoạt động, chọn đúng biến thể khi bắt buộc |
| Luồng chính | Xác định biến thể, tìm dòng của chủ giỏ; thêm mới hoặc cộng số lượng đã chọn vào dòng có sẵn rồi đọc lại. Thao tác xóa cũng đi tới server |
| Luồng thay thế | Chưa đăng nhập: yêu cầu đăng nhập. Số lượng ngoài 1–999 hoặc biến thể sai: từ chối. Xung đột INSERT/UPDATE: thử lại tối đa 4 lượt. Giỏ cũ trong local được nhập có nhật ký tiến độ, dòng chưa ánh xạ được còn giữ lại |
| Hậu điều kiện | Giỏ lưu trong `cart_items`, mỗi người/sản phẩm/biến thể một dòng. Giá hiển thị được đọc từ DB; thêm vào giỏ chưa giữ hay trừ kho. CartScreen hiện có xem/xóa/đặt hàng; chưa nối nút sửa số lượng trực tiếp trên từng dòng |

`addToCart` và `removeFromCart` thao tác trực tiếp trên `cart_items` qua RLS. Migration 0001 khai báo `fk_cart_variation`, `cart_items_unique_line` và policy `c_own`. [Màn giỏ](../../lib/features/shop/screens/cart/cart.dart#L14), [thêm vào giỏ](../../lib/features/shop/screens/cart/controller/cart_controller.dart#L97), [xóa khỏi giỏ](../../lib/features/shop/screens/cart/controller/cart_controller.dart#L175), [migration 0001](../../supabase/migrations/20261123000001_init_shopflow_vn.sql).

## 4. Đặt hàng và thanh toán

```mermaid
sequenceDiagram
    actor K as Khách đã đăng nhập
    participant UI as CheckoutScreen
    participant EF as create-payment
    participant DB as PostgreSQL RPC
    participant Pay as VNPay và xử lý IPN
    K->>UI: Chọn địa chỉ, coupon, phương thức
    UI->>DB: quote_checkout
    DB-->>UI: Tiền hàng, phí ship, giảm, tổng và vnpay_available
    K->>UI: Xác nhận đặt hàng
    UI->>DB: Lấy lại báo giá
    alt Báo giá đã đổi
        UI-->>K: Hiển thị giá mới, cần xác nhận lại
    else Báo giá không đổi
        UI->>EF: POST địa chỉ, method, coupon_code, ship_coupon_code, note; kèm JWT
        EF->>DB: place_order bằng JWT người dùng
        DB->>DB: prepare_checkout kiểm lại và ghi đơn, dòng đơn, lịch sử; xóa dòng giỏ
        DB-->>EF: order_id, order_code, total_vnd
        alt COD
            EF-->>UI: Đơn pending_payment / unpaid, không có payment_url
            UI-->>K: Đã đặt đơn COD, chờ admin xác nhận
        else VNPay
            EF->>DB: create_payment_attempt bằng service_role
            EF->>EF: Ký URL từ tiền và thời gian lưu ở DB
            EF-->>UI: payment_url và mã đơn
            UI->>UI: Sang màn xác nhận, đăng ký Realtime rồi mở WebView
            UI->>Pay: Thanh toán
            Pay->>DB: IPN xác minh rồi confirm_payment
            UI->>DB: Đọc lại đơn và lần thử
            DB-->>UI: Kết quả lưu ở DB
        end
    end
```

| Mục | Mô tả |
|---|---|
| Tiền điều kiện | Session hợp lệ, giỏ có sản phẩm hợp lệ/đủ kho khi kiểm, địa chỉ thuộc khách và có vùng/phí cấu hình. VNPay chỉ mở trên Android/iOS, tổng 5.000–9.999.999.999 VND |
| Luồng chính | Báo giá từ server, lấy lại trước submit; Edge xác thực và gọi `place_order` bằng JWT. RPC tính lại tiền và tạo snapshot, chưa trừ kho. COD chờ admin; VNPay có lần thử, URL đã ký và WebView; DB quyết định kết quả |
| Luồng thay thế | Coupon/địa chỉ/giỏ/kho không hợp lệ: RPC báo lỗi. Đã có đơn nhưng tạo URL lỗi: trả kèm mã đơn để phục hồi. Đóng WebView hoặc Return chưa có IPN: đọc lại DB, không tự đánh dấu paid. Lần thử pending bị chặn khi chưa đối soát; xem tài liệu thanh toán |
| Hậu điều kiện | `orders`, `order_items`, `order_status_history` lưu snapshot; chỉ xóa dòng giỏ đã đưa vào đơn. VNPay bình thường thành confirmed/paid sau xác nhận đã kiểm chứng; thiếu hàng/thu muộn được gắn cờ xử lý |

Xem luồng trên ứng dụng và Edge Function ở [checkout.dart:93](../../lib/features/shop/screens/checkout/checkout.dart#L93), [checkout.dart:114](../../lib/features/shop/screens/checkout/checkout.dart#L114), [payment_gateway.dart](../../lib/utils/http/payments/payment_gateway.dart), [order_successful.dart:85](../../lib/features/shop/screens/order_successful_screen/order_successful.dart#L85), [create-payment/index.ts](../../supabase/functions/create-payment/index.ts). Các RPC liên quan gồm [0003:260](../../supabase/migrations/20261123000003_support_schema.sql#L260) (`prepare_checkout`), [0003:458](../../supabase/migrations/20261123000003_support_schema.sql#L458) (`place_order`), [0003:466](../../supabase/migrations/20261123000003_support_schema.sql#L466) (`quote_checkout`), [0005:72](../../supabase/migrations/20261124000005_fix_retry_enqueue.sql#L72) (`create_payment_attempt` hiện hành), [0004:196](../../supabase/migrations/20261123000004_payment_reconciliation.sql#L196) (`confirm_payment` hiện hành).

### Quy tắc thanh toán

- `create-payment` nhận `address_id`, `method`, `coupon_code`, `ship_coupon_code` và `note`. Màn đặt hàng có hai ô: mã miễn phí vận chuyển và mã giảm giá sản phẩm. Mỗi đơn dùng tối đa 2 mã, mỗi loại 1 mã. Server xếp mã theo loại chứ không theo ô; hai mã cùng loại trả `COUPON_SAME_TYPE`. `prepare_checkout` lấy giá, phí và khoản giảm từ DB. Thiếu biểu phí trả `SHIPPING_FEE_UNAVAILABLE`. Coupon không áp được trả `COUPON_INVALID`. [create-payment](../../supabase/functions/create-payment/index.ts), [migration 0003](../../supabase/migrations/20261123000003_support_schema.sql).
- Đơn VNPay có hạn ban đầu 30 phút, đơn COD có hạn 24 giờ. Nếu dùng coupon, hạn đơn lấy mốc sớm hơn giữa hạn ban đầu và `coupons.ends_at`. Mỗi khách chỉ có một đơn đang giữ mã (chưa chốt, chưa giải phóng, còn hạn); đơn đó có thể giữ cả hai mã. Các lần thử thanh toán giữ nguyên `coupon_hold_until`. Hủy đơn gọi `release_coupon_hold` để trả lượt đúng một lần. Xem `prepare_checkout` ở migration 0003, `release_coupon_hold` ở [0001](../../supabase/migrations/20261123000001_init_shopflow_vn.sql) và `create_payment_attempt` ở [0005](../../supabase/migrations/20261124000005_fix_retry_enqueue.sql).
- Khi IPN lặp lại sau một lần thử đã `success` (cùng mã giao dịch VNPay), `confirm_payment` trả `already_processed` và handler phản hồi `RspCode=02`. Nếu cùng `txn_ref` nhưng mã giao dịch VNPay khác (khách trả hai lần qua URL ký lại), từ migration 0030 đơn được gắn cờ cần hoàn tiền kèm mã giao dịch. Kho chỉ cấp một lần. Nếu khoản thu lệch số tiền của đơn hoặc lần thử, RPC trả `amount_mismatch`, chuyển lần thử sang `failed` và giữ nguyên đơn. Handler trả `RspCode=04`. Chữ ký sai trả `97` trước khi gọi RPC. [vnpay-ipn](../../supabase/functions/vnpay-ipn/index.ts), [ipn-results.ts](../../supabase/functions/_shared/ipn-results.ts), [migration 0004](../../supabase/migrations/20261123000004_payment_reconciliation.sql).
- Nếu VNPay đã thu tiền mà thiếu kho, đơn chuyển sang `paid_out_of_stock`, giữ `paid` và bật `requires_manual_review`. Khi có khoản thu đến sau lúc hủy, đơn giữ `cancelled`, ghi `paid` và bật cờ xử lý. `stock_allocated` ngăn cấp kho lặp. Với COD, admin xác nhận thì cấp kho và đơn vẫn `unpaid`. Các nhánh này nằm trong `confirm_payment` (0004), `confirm_cod_order` và `resolve_paid_out_of_stock` (0001).
- Tiền trong DB là BIGINT theo VND. URL PAY dùng `vnp_Amount` bằng số tiền nhân 100. Backend giữ `VNP_HASH_SECRET` để ký URL. Return trả HTML cho khách. IPN hoặc QUERYDR đã xác minh mới ghi nhận kết quả thanh toán. [vnpay.ts](../../supabase/functions/_shared/vnpay.ts), [vnpay-return](../../supabase/functions/vnpay-return/index.ts), [Thanh toán](THANH_TOAN.md).
- Ứng dụng cập nhật đơn và thanh toán qua RPC. Role `authenticated` được gọi `place_order` và các RPC admin. Các hàm chạy SECURITY DEFINER và tự kiểm quyền. Chỉ `service_role` có EXECUTE cho `confirm_payment`, `create_payment_attempt` và `cancel_expired_orders`. Ứng dụng có thể sửa giỏ, địa chỉ và những cột hồ sơ được ACL/RLS cho phép trong migration 0001. Đơn đánh dấu chờ hoàn tiền vẫn là `paid`. Hiện chưa có API hoàn tiền hoặc RPC admin đặt `refunded`; admin hoàn tiền trên cổng VNPay rồi ghi lại ở màn Cần tra soát.

Năm Edge Function dùng `index.ts` làm entry point. Thư mục `_shared` chứa thư viện dùng chung. [create-payment](../../supabase/functions/create-payment/index.ts), [retry-payment](../../supabase/functions/retry-payment/index.ts), [vnpay-return](../../supabase/functions/vnpay-return/index.ts), [vnpay-ipn](../../supabase/functions/vnpay-ipn/index.ts), [vnpay-reconcile](../../supabase/functions/vnpay-reconcile/index.ts).

## 5. Quản lý trạng thái đơn

### Lịch sử đơn hàng trên trình giả lập Android

Bảng dưới đây lấy từ `order_status_history` trên production ngày 29–30/11/2026. Đơn `DH26112900006` có sáu mốc vào ngày 29/11/2026 theo GMT+7. Bốn bước quản trị được thực hiện trên màn Quản trị đơn hàng bằng trình giả lập Android.

| Từ trạng thái | Sang trạng thái | Giờ GMT+7 | Ghi chú lưu trong lịch sử | `changed_by` |
|---|---|---|---|---|
| (mới tạo) | `pending_payment` | 18:10:46 | Khach dat don | Không nêu trong số liệu được cung cấp |
| `pending_payment` | `confirmed` | 18:11:39 | IPN VNPay xac nhan thanh cong | NULL (hệ thống xử lý IPN) |
| `confirmed` | `packing` | 21:59:54 | Không ghi chú | ID người dùng quản trị |
| `packing` | `shipping` | 22:00:16 | Không ghi chú | ID người dùng quản trị |
| `shipping` | `delivered` | 22:00:33 | Không ghi chú | ID người dùng quản trị |
| `delivered` | `completed` | 22:00:48 | Không ghi chú | ID người dùng quản trị |

Thông tin về giao dịch `VP6` nằm trong [Thanh toán](THANH_TOAN.md).

### Xem và cập nhật trạng thái

```mermaid
sequenceDiagram
    actor K as Khách đã đăng nhập
    actor A as Quản trị
    participant UI as OrderScreen / Chi tiết đơn
    participant AU as AdminOrdersScreen
    participant DB as PostgreSQL và Realtime
    K->>UI: Xem đơn của mình
    UI->>DB: SELECT orders, order_items, order_status_history
    DB-->>UI: Trạng thái, dòng hàng và timeline theo RLS
    UI->>DB: Subscribe orders; polling / đọc lại
    A->>AU: Mở quản trị đơn và chọn thao tác
    AU->>DB: Đọc profiles.role; tải đơn theo bộ lọc
    alt Xác nhận COD
        AU->>DB: confirm_cod_order
        DB->>DB: Kiểm admin, hạn đơn, coupon, cấp kho; confirmed và unpaid
    else Chuyển trạng thái thông thường
        AU->>DB: advance_order_status
        DB->>DB: Kiểm admin và cặp chuyển hợp lệ; ghi lịch sử
        Note over DB: COD sang delivered thì payment_status=paid
    else Đã thu tiền nhưng thiếu hàng
        AU->>DB: resolve_paid_out_of_stock
        DB->>DB: Thử cấp kho hoặc hủy và đánh dấu chờ hoàn tiền
    end
    DB-->>AU: Kết quả hoặc lỗi nghiệp vụ
    AU->>DB: Tải lại danh sách
    DB-->>UI: Event orders nếu Realtime được cấu hình
    UI->>DB: Đọc lại đơn và lịch sử
    UI-->>K: Timeline mới
```

| Mục | Mô tả |
|---|---|
| Tiền điều kiện | Khách có session để đọc đơn mình; quản trị có role admin trong DB |
| Luồng chính | Khách xem danh sách/chi tiết/lịch sử. Admin xác nhận COD, chuyển confirmed → packing → shipping → delivered → completed qua RPC; lịch sử có actor |
| Luồng thay thế | Tài khoản không phải admin hoặc chuyển sai: DB từ chối. Admin có thể hủy pending_payment/confirmed/packing; nếu đã cấp kho thì hoàn kho, đã thu tiền thì gắn cờ chờ xử lý. Khách tự huỷ đơn của mình qua RPC `customer_cancel_order` (migration 0022) khi đơn pending_payment chưa thu tiền, hoặc confirmed + COD chưa thu; bị chặn (`PAYMENT_UNDER_REVIEW`) nếu khoản VNPay đang đối soát/cần xử lý. Huỷ trả lượt coupon, hoàn kho nếu đã cấp, ghi lịch sử "Khách tự huỷ đơn". Thiếu hàng sau thu tiền: thử cấp hàng hoặc yêu cầu hoàn. Mất Realtime vẫn có polling/đọc lại |
| Hậu điều kiện | Trạng thái và lịch sử cập nhật trong giao dịch. COD chỉ paid khi giao thành công. Hủy không đồng nghĩa đã hoàn tiền. Chưa có job tự completed. Đơn delivered/completed hiện nút "Đánh giá sản phẩm" cho chính chủ đơn |

Ứng dụng tải trạng thái và lịch sử qua các màn danh sách, chi tiết và quản trị đơn hàng. [order.dart](../../lib/features/shop/screens/orders/order.dart#L5), [order_controller.dart](../../lib/features/shop/screens/order_successful_screen/controllers/order_controller.dart#L13), [chi tiết đơn](../../lib/features/shop/screens/orders/ordered_item_detail.dart/ordered_item_detail.dart#L76), [admin_orders.dart](../../lib/features/shop/screens/orders/admin_orders.dart#L137). Các RPC quản trị gồm [confirm_cod_order](../../supabase/migrations/20261123000001_init_shopflow_vn.sql#L878), [resolve_paid_out_of_stock](../../supabase/migrations/20261123000001_init_shopflow_vn.sql#L910) và [advance_order_status](../../supabase/migrations/20261123000001_init_shopflow_vn.sql#L963). Lịch hủy quá hạn được tạo ở migration 0010. Từ 0016, job `shopflow-cancel-expired-orders` gọi `cancel_expired_orders` mỗi phút. [cancel_expired_orders](../../supabase/migrations/20261123000001_init_shopflow_vn.sql#L853), [migration 0010](../../supabase/migrations/20261127000010_lich_huy_don_het_han.sql), [migration 0016](../../supabase/migrations/20261130000016_don_cum_cron.sql).

`orders.status` lưu tình trạng xử lý đơn và `orders.payment_status` lưu tình trạng thanh toán, gồm `paid`. IPN và chức năng hủy hết hạn ghi lịch sử với `changed_by` là NULL. Các RPC admin ghi `auth.uid()`. Khi xóa hồ sơ của người thao tác, khóa ngoại `ON DELETE SET NULL` cũng có thể chuyển `changed_by` thành NULL. Xem `order_status_history`, `cancel_expired_orders` và `advance_order_status` ở migration 0001, cùng `confirm_payment` ở migration 0004.

Ứng dụng dùng Realtime để tải lại trạng thái sớm hơn và vẫn đọc lại qua polling. Các migration chưa thêm bảng vào publication `supabase_realtime`, nên phần triển khai cần cấu hình publication để ứng dụng nhận sự kiện.

### Mã giảm giá và đơn cần tra soát

Từ migration 0031 vỏ quản trị có thêm hai màn:

- Tab **Mã giảm giá** ([admin_coupons.dart](../../lib/features/admin/admin_coupons.dart)) liệt kê mọi mã kèm số lượt đã dùng và số đơn đang giữ mã. Admin tạo mã mới, sửa giá trị, hạn dùng, đơn tối thiểu, tổng số lượt, và bật tắt mã. Mã đã có người dùng thì không đổi loại được; tổng số lượt không được nhỏ hơn số lượt đã dùng.
- Bấm ô **Cần tra soát** ở Tổng quan mở danh sách đơn bị gắn `requires_manual_review` hoặc còn việc đối soát VNPay chưa đóng ([admin_review.dart](../../lib/features/admin/admin_review.dart)). Mỗi đơn hiện lý do, các lần thử thanh toán và việc đối soát đang mở. Admin xử lý ngoài app (hoàn tiền trên cổng VNPay, liên hệ khách), rồi bấm **Đã xử lý** và ghi lại đã làm gì. Ghi chú vào `order_status_history`, cờ tra soát được tắt và các việc đối soát còn mở của đơn được đóng với `resolution = 'admin_xu_ly'`.

Các RPC đều tự kiểm `is_admin()`; tài khoản khách gọi thẳng nhận `FORBIDDEN`.
