# Đặc tả Use Case của ShopFlow VN

Tài liệu mô tả năm nhóm chức năng của ứng dụng mua sắm nước hoa Mykonos ShopFlow VN. Xem [mô hình dữ liệu](ERD.md), [sơ đồ thiết kế](diagrams.md) và [luồng thanh toán](THANH_TOAN.md).

## Sơ đồ use case tổng

Bốn tác nhân gồm khách, quản trị viên, cổng VNPay và hệ thống hẹn giờ. `pg_cron` chạy tác vụ hủy đơn quá hạn và dùng `pg_net` để gọi Edge Function đối soát.

```mermaid
flowchart LR
    Customer["Khách"]
    Admin["Quản trị"]
    VNPay["VNPay"]
    Cron["Hệ thống hẹn giờ (pg_cron)"]

    subgraph System["Hệ thống ShopFlow VN"]
        UC1(["UC1: Đăng ký / Đăng nhập"])
        UC1_Reset(["Khôi phục mật khẩu"])
        UC1_Gate(["Phân luồng vai trò (RoleGate)"])

        UC2(["UC2: Duyệt sản phẩm / Tìm kiếm / Lọc"])
        UC2_Detail(["Xem chi tiết và chọn dung tích"])

        UC3(["UC3: Quản lý giỏ hàng"])

        UC4(["UC4: Đặt hàng và Thanh toán"])
        UC4_Addr(["Quản lý địa chỉ giao hàng"])
        UC4_Quote(["Báo giá đơn hàng và kiểm mã"])
        UC4_Retry(["Thanh toán lại VNPay"])
        UC4_Verify(["Xác nhận IPN / Đối soát QUERYDR"])

        UC5(["UC5: Quản lý trạng thái đơn"])
        UC5_Cancel(["Khách tự hủy đơn"])
        UC5_Review(["Đánh giá sản phẩm đã nhận"])
        UC5_AdminOrder(["Xác nhận COD, giao hàng, tra soát"])
        UC5_Coupon(["Quản lý mã giảm giá"])
        UC5_Expire(["Tự hủy đơn quá hạn"])
    end

    Customer --> UC1
    Admin --> UC1
    UC1 -.->|"include"| UC1_Gate
    Customer --> UC1_Reset
    UC1_Reset -.->|"extend"| UC1

    Customer --> UC2
    UC2_Detail -.->|"extend"| UC2

    Customer --> UC3

    Customer --> UC4
    Customer --> UC4_Addr
    UC4 -.->|"include"| UC4_Quote
    UC4_Addr -.->|"extend"| UC4
    UC4_Retry -.->|"extend"| UC4
    UC4_Verify -.->|"extend (đơn VNPay)"| UC4
    VNPay --> UC4_Verify

    Customer --> UC5
    UC5_Cancel -.->|"extend"| UC5
    UC5_Review -.->|"extend"| UC5

    Admin --> UC5
    Admin --> UC5_AdminOrder
    Admin --> UC5_Coupon
    UC5_AdminOrder -.->|"extend"| UC5

    Cron --> UC5_Expire
    Cron --> UC4_Verify
    UC5_Expire -.->|"extend"| UC5
```

## Bảng tóm tắt 5 use case

| Mã UC | Tên use case | Tác nhân | Màn hình chính (file Dart) | RPC / Edge Function / Truy vấn chính |
|---|---|---|---|---|
| UC1 | Đăng ký và đăng nhập | Khách, Quản trị | `splash_screen.dart`, `onBoarding.dart`, `signup.dart`, `login.dart`, `password_recovery.dart`, `admin_shell.dart`, `admin_accounts.dart` | Supabase Auth (`signUp`, `signInWithPassword`, `resetPasswordForEmail`, `updateUser`), trigger `provision_profile`, `trg_guard_profile_role`, RPC `admin_list_accounts`, `set_profile_role_by_email` |
| UC2 | Duyệt, tìm kiếm và lọc sản phẩm | Khách | `home_2.dart`, `store.dart`, `sub_categories.dart`, `search_screen.dart`, `filer_drawer.dart`, `product_detail.dart`, `wishlists.dart` | PostgREST `SELECT` trên `products`, `product_variations`, `categories`, `brands`, `banners`, `tab_config`, `tab_categories`. `UPSERT` / `DELETE` trên `wishlists` |
| UC3 | Quản lý giỏ hàng | Khách | `product_detail.dart`, `bottom_add_card.dart`, `cart.dart`, `cart_line.dart` | PostgREST `SELECT` / `INSERT` / `UPDATE` / `DELETE` trên `cart_items` theo RLS `c_own` (kèm cột `selected`) |
| UC4 | Đặt hàng và thanh toán | Khách, VNPay, Hệ thống hẹn giờ | `checkout.dart`, `address.dart`, `add_new_address.dart`, `order_successful.dart`, `order_payment_retry.dart` | RPC `quote_checkout`, `place_order`, `prepare_checkout`, `save_shipping_address`, `set_default_address`, `delete_shipping_address`, `create_payment_attempt`, `confirm_payment`, `mark_querydr_not_found`, `mark_querydr_unreachable`. Edge Functions `create-payment`, `retry-payment`, `vnpay-ipn`, `vnpay-return`, `vnpay-reconcile` |
| UC5 | Quản lý trạng thái đơn | Khách, Quản trị, Hệ thống hẹn giờ | `order.dart`, `ordered_item_detail.dart`, `product_review_screen.dart`, `admin_dashboard.dart`, `admin_orders.dart`, `admin_review.dart`, `admin_coupons.dart` | RPC `customer_cancel_order`, `confirm_cod_order`, `advance_order_status`, `resolve_paid_out_of_stock`, `cancel_expired_orders`, `admin_review_queue`, `admin_resolve_review`, `admin_list_coupons`, `admin_upsert_coupon`, `admin_set_coupon_active`, `has_product_review`, `submit_product_review` |

---

## 1. Đăng ký và đăng nhập

### Mô tả ngắn
Cho phép người dùng tạo tài khoản bằng email và mật khẩu, xác nhận email qua liên kết deep link, đăng nhập, khôi phục mật khẩu và tự động phân luồng vào giao diện khách hàng (`NavigationMenu`) hoặc giao diện quản trị (`AdminShell`) dựa trên cột `profiles.role`.

### Tác nhân
- Khách
- Quản trị

### Tiền điều kiện
- Ứng dụng được truyền `SUPABASE_URL` và `SUPABASE_ANON_KEY` hợp lệ khi build (nếu thiếu, `main.dart` mở `ConfigurationErrorApp`).
- Thiết bị kết nối được với Supabase Auth. Luồng email cần dịch vụ gửi thư và URL chuyển hướng `vn.shopflow.app://login-callback`.

### Luồng chính
1. Người dùng mở ứng dụng. `SplashScreen` kiểm tra phiên hiện tại sau 3 giây: nếu chưa có phiên thì chuyển tới `OnBoardingScreen` (lần đầu) hoặc `LoginScreen`.
2. Để tạo tài khoản mới, người dùng mở `SignupScreen`, nhập họ tên, email, mã vùng và số điện thoại, mật khẩu (tối thiểu 6 ký tự), nhập lại mật khẩu và tích đồng ý điều khoản sử dụng.
3. Ứng dụng kiểm tra form, thử đăng xuất nếu còn phiên rồi gọi `supabase.auth.signUp` với `emailRedirectTo: 'vn.shopflow.app://login-callback'` và metadata `full_name`, `phone`. Số điện thoại được ghép với mã vùng sau khi bỏ các số `0` ở đầu số nội địa.
4. Supabase Auth tạo bản ghi trong `auth.users`. Trigger `provision_profile` tạo hồ sơ trong `public.profiles` với vai trò mặc định `customer`. Nếu bật xác nhận email, Supabase Auth gửi thư xác nhận.
5. Nếu Supabase yêu cầu xác nhận email trước khi cấp phiên (`response.session == null`), ứng dụng bật cờ `dangChoXacNhanEmail = true`, điều hướng về `LoginScreen` và nhắc người dùng kiểm tra hộp thư.
6. Người dùng bấm liên kết xác nhận trong email. Deep link mở lại ứng dụng, `App` nhận sự kiện `AuthChangeEvent.signedIn` khi `dangChoXacNhanEmail` đang bật và chuyển thẳng tới `RoleGate`.
7. Khi đăng nhập từ `LoginScreen`, người dùng nhập email và mật khẩu, ứng dụng gọi `signInWithPassword`, lưu `UID` vào `GetStorage` và điều hướng tới `RoleGate`.
8. `RoleGate` gọi `canManageOrders` để đọc `profiles.role` theo ID người dùng hiện tại. Admin vào `AdminShell` với các tab Tổng quan, Đơn hàng, Khách hàng, Mã giảm giá và Tài khoản. Nút "Xem như khách" mở `NavigationMenu`. Khách hoặc người dùng có vai trò không đọc được vào `NavigationMenu` với các tab Trang chủ, Cửa hàng, Yêu thích và Tài khoản.

### Luồng thay thế và ngoại lệ
1. Dữ liệu đăng ký không hợp lệ: thiếu trường bắt buộc, mật khẩu dưới 6 ký tự, hai ô mật khẩu không khớp hoặc chưa tích đồng ý điều khoản. Ứng dụng báo lỗi tại chỗ và không gọi Supabase Auth.
2. Nếu `signUp` cấp phiên ngay, ứng dụng mở `RoleGate`.
3. Khi đang chờ xác nhận email, nếu `onAuthStateChange` nhận `AuthException`, ứng dụng nhắc người dùng đăng nhập lại hoặc đăng ký để nhận liên kết mới.
4. Sai email/mật khẩu hoặc lỗi mạng khi đăng nhập: Supabase ném `AuthException` (ứng dụng dịch sang tiếng Việt qua `TText.authErrorMessage`) hoặc lỗi kết nối. Ứng dụng khôi phục giá trị của cờ `dangChoXacNhanEmail` và giữ màn hình `LoginScreen`.
5. Quên mật khẩu: từ `LoginScreen`, người dùng mở `PasswordRecoveryScreen`, nhập email để gọi `resetPasswordForEmail` với `redirectTo: 'vn.shopflow.app://login-callback'`. Khi bấm liên kết trong email, ứng dụng nhận `AuthChangeEvent.passwordRecovery`, mở `PasswordRecoveryScreen(setPassword: true)` để người dùng nhập mật khẩu mới, gọi `auth.updateUser`, sau đó `signOut` và quay về `LoginScreen`.
6. Bảo vệ phân quyền: ứng dụng không có màn hình tự nâng quyền. Cột `profiles.role` được khóa bởi GRANT cấp cột và trigger `trg_guard_profile_role`. Việc cấp hoặc thu quyền admin chỉ thực hiện qua SQL Editor hoặc RPC `set_profile_role_by_email` (chỉ cấp `EXECUTE` cho `service_role`). Trong `AdminShell`, quản trị viên có thể mở tab Khách hàng (`AdminAccountsScreen`) gọi RPC `admin_list_accounts` để xem danh sách tài khoản, trạng thái xác nhận email và vai trò.

### Hậu điều kiện
- Tài khoản mới có mặt trong `auth.users` và có đúng một hồ sơ `public.profiles` với vai trò mặc định `customer`.
- Khi có phiên hợp lệ, ứng dụng điều hướng theo `profiles.role`.

### Activity diagram

```mermaid
flowchart TD
    Start(["Mở ứng dụng"]) --> CheckSession{"Có phiên đăng nhập?"}
    CheckSession -->|"Có"| Gate["RoleGate đọc profiles.role"]
    CheckSession -->|"Không"| FirstTime{"Mở app lần đầu?"}
    FirstTime -->|"Có"| Onboard["OnBoardingScreen"] --> Login["LoginScreen"]
    FirstTime -->|"Không"| Login

    Login --> Action{"Chọn thao tác"}
    Action -->|"Tạo tài khoản"| Signup["Nhập form tại SignupScreen"]
    Signup --> ValidForm{"Form hợp lệ và đồng ý điều khoản?"}
    ValidForm -->|"Không"| SignupErr["Hiện thông báo lỗi"] --> Signup
    ValidForm -->|"Có"| CallSignUp["Auth signUp + trigger provision_profile"]
    CallSignUp --> HasSession{"Có session ngay?"}
    HasSession -->|"Có"| Gate
    HasSession -->|"Không"| WaitMail["Bật cờ chờ, về LoginScreen nhắc xác nhận email"]
    WaitMail --> ClickMail["Mở deep link xác nhận trong email"]
    ClickMail --> MailValid{"Liên kết còn hiệu lực?"}
    MailValid -->|"Không"| MailErr["Báo link hết hạn"] --> Login
    MailValid -->|"Có"| Gate

    Action -->|"Đăng nhập"| CallSignIn["Auth signInWithPassword"]
    CallSignIn --> SignInOk{"Thành công?"}
    SignInOk -->|"Không"| LoginErr["Hiện lỗi tiếng Việt"] --> Login
    SignInOk -->|"Có"| Gate

    Action -->|"Quên mật khẩu"| SendReset["resetPasswordForEmail"]
    SendReset --> OpenResetLink["Mở deep link khôi phục"]
    OpenResetLink --> NewPass["Nhập mật khẩu mới (updateUser) rồi signOut"]
    NewPass --> Login

    Gate --> IsAdmin{"role == admin?"}
    IsAdmin -->|"Có"| AdminUI(["Vào AdminShell"])
    IsAdmin -->|"Không"| CustomerUI(["Vào NavigationMenu"])
```

### Sequence diagram

```mermaid
sequenceDiagram
    actor U as "Người dùng"
    participant App as "Flutter (Signup / Login / App)"
    participant Gate as "RoleGate"
    participant Auth as "Supabase Auth / SMTP"
    participant DB as "PostgreSQL (profiles)"

    alt Đăng ký tài khoản mới
        U->>App: Nhập họ tên, email, SĐT, mật khẩu, tích điều khoản
        App->>App: Kiểm tra form và hai mật khẩu khớp
        App->>Auth: signUp(email, password, metadata, emailRedirectTo)
        Auth->>DB: INSERT auth.users
        DB->>DB: Trigger provision_profile tạo profiles (role = customer)
        Auth-->>U: Gửi email nếu bật xác nhận tài khoản
        alt Supabase cấp phiên ngay
            Auth-->>App: User và session
            App->>Gate: Mở RoleGate
        else Supabase yêu cầu xác nhận email
            Auth-->>App: User với session = null
            App-->>U: Về LoginScreen và nhắc xác nhận email
            U->>App: Mở deep link login-callback
            Auth-->>App: AuthChangeEvent.signedIn
            App->>Gate: Mở RoleGate
        end
    else Đăng nhập bằng mật khẩu
        U->>App: Nhập email và mật khẩu
        App->>Auth: signInWithPassword(email, password)
        Auth-->>App: Session (JWT) hoặc AuthException
        App->>Gate: Mở RoleGate (khi có user)
    else Khôi phục mật khẩu
        U->>App: Nhập email tại PasswordRecoveryScreen
        App->>Auth: resetPasswordForEmail(email, redirectTo)
        Auth-->>U: Gửi email đặt lại mật khẩu
        U->>App: Mở deep link khôi phục
        Auth-->>App: AuthChangeEvent.passwordRecovery
        U->>App: Nhập mật khẩu mới
        App->>Auth: updateUser(password) rồi signOut()
        App-->>U: Quay về LoginScreen
    end

    opt Luồng đã mở RoleGate
        Gate->>DB: canManageOrders đọc profiles.role theo ID người dùng
        DB-->>Gate: Trả dòng hồ sơ nếu đọc được
        alt role == admin
            Gate-->>U: Mở AdminShell
        else Vai trò khác hoặc lỗi đọc
            Gate-->>U: Mở NavigationMenu
        end
    end
```

### Liên kết tới code
- Khởi tạo và lắng nghe sự kiện Auth / deep link: [main.dart](../../lib/main.dart), [app.dart](../../lib/app.dart), [splash_screen.dart](../../lib/features/splash_screen/splash_screen.dart), [trang_thai_xac_nhan_email.dart](../../lib/features/authentication/trang_thai_xac_nhan_email.dart), [social_buttons.dart](../../lib/features/authentication/screens/login/widgets/social_buttons.dart).
- Màn hình đăng ký, đăng nhập, quên mật khẩu: [signup.dart](../../lib/features/authentication/screens/signup/signup.dart), [sign_up_controller.dart](../../lib/features/authentication/screens/signup/controller/sign_up_controller.dart), [login.dart](../../lib/features/authentication/screens/login/login.dart), [password_recovery.dart](../../lib/features/authentication/screens/login/password_recovery.dart).
- Phân luồng vai trò và quản lý tài khoản phía admin: [admin_shell.dart](../../lib/features/admin/admin_shell.dart), [navigation_menu.dart](../../lib/navigation_menu.dart), [admin_accounts.dart](../../lib/features/admin/admin_accounts.dart).
- Schema, trigger và RPC phân quyền: [20261123000001_init_shopflow_vn.sql](../../supabase/migrations/20261123000001_init_shopflow_vn.sql), [20261123000003_support_schema.sql](../../supabase/migrations/20261123000003_support_schema.sql), [20261129000014_cap_thu_quyen_admin.sql](../../supabase/migrations/20261129000014_cap_thu_quyen_admin.sql), [20261208000021_admin_xem_tai_khoan.sql](../../supabase/migrations/20261208000021_admin_xem_tai_khoan.sql).

---

## 2. Duyệt, tìm kiếm và lọc sản phẩm

### Mô tả ngắn
Khách duyệt danh mục nước hoa Mykonos trên Trang chủ và Cửa hàng, xem theo danh mục hoặc thương hiệu, tìm kiếm theo từ khóa trong tên và mô tả mùi hương, lọc kết quả, xem trang chi tiết sản phẩm (ảnh, tháp hương, đánh giá, sản phẩm tương tự) và chọn biến thể dung tích (50ml / 100ml).

### Tác nhân
- Khách

### Tiền điều kiện
- Khách đã đăng nhập và vào `NavigationMenu` (hoặc quản trị viên bấm "Xem như khách" từ `AdminShell`).
- Cơ sở dữ liệu có sản phẩm đang bán (`products.is_active = true`), danh mục, thương hiệu, cấu hình tab và banner. Các policy đọc công khai (`prod_read`, `var_read`, `cat_read`, `brand_read`) đang bật.

### Luồng chính
1. Trang chủ (`HomeScreen_2`) và Cửa hàng (`StoreScreen`) dùng `StoreController` để tải danh sách sản phẩm đang bán kèm `product_variations` và `brands`. Kết quả sắp theo `created_at DESC, id DESC` và phân trang bằng `range(start, end)`.
2. `TTabViewICategory` tải các tab từ `tab_config` và danh mục thuộc từng tab từ `tab_categories` nối `categories` (Nước hoa nam, Nước hoa nữ, Nước hoa unisex).
3. Khách chạm một danh mục để mở `SubCategoriesScreen`: màn hình tải banner theo danh mục, các thương hiệu có sản phẩm thuộc danh mục đó (`brands` nối `products!inner`), dải sản phẩm trong danh mục và các danh mục liên quan. Khi chạm vào một thương hiệu trên `TBrandSlider`, ứng dụng mở `SearchScreen` kèm bộ lọc `initialBrand` và `initialCategory`.
4. Để tìm kiếm, khách chạm thanh tìm kiếm trên `HomeScreen_2` để mở `SearchScreen` và gõ từ khóa (ví dụ tên dòng nước hoa hoặc nốt hương như vani, biển, cà phê).
5. `ProductSearchController` trì hoãn 300ms (debounce), làm sạch ký tự đặc biệt và gửi truy vấn PostgREST trên `products` với `is_active = true`, điều kiện `title.ilike.%tuKhoa%` hoặc `description.ilike.%tuKhoa%`, giới hạn tối đa 20 kết quả. Chỉ phản hồi của lượt tìm mới nhất được cập nhật lên màn hình.
6. Để lọc, khách mở ngăn kéo `FilterDrawer`, chọn Danh mục và/hoặc Thương hiệu (danh sách tùy chọn chỉ lấy những mục đang có sản phẩm `is_active = true` qua `products!inner`) rồi bấm "Áp dụng bộ lọc". Controller dùng `!inner` join tương ứng và lọc theo `categories.name`, `brands.name`.
7. `ProductDetailScreen` đọc ảnh từ `products.images` và dùng `thumbnail_url` nếu thiếu ảnh. Màn hình dùng dữ liệu sản phẩm để hiển thị giá, tồn kho, điểm đánh giá và `ScentProfile` từ `products.scent`. Khi chưa có `scent`, màn hình có thể hiển thị mô tả văn bản. Danh sách gợi ý tối đa 6 sản phẩm đang bán, loại sản phẩm đang xem và lọc theo `category_id` nếu có.
8. Nếu thẻ mở màn chi tiết yêu cầu chọn biến thể hoặc sản phẩm có nhiều hơn một biến thể, khách phải chọn dung tích trên `ProductVariationSelector`. Khi đã chọn, màn hình hiện `TBottomAddCart` và bật nút "Mua ngay" nếu biến thể còn hàng. Migration `0020` khai báo hai dung tích 50ml và 100ml cho bốn dòng Mykonos.

### Luồng thay thế và ngoại lệ
1. Không có sản phẩm khớp từ khóa hoặc bộ lọc: `SearchScreen` hiển thị `AppEmptyState` "Không tìm thấy sản phẩm" và gợi ý đổi từ khóa hoặc bộ lọc.
2. Xóa trắng ô tìm kiếm khi chưa chọn bộ lọc: controller xóa danh sách kết quả mà không gửi truy vấn lên server.
3. Khi tải danh sách hoặc tìm kiếm thất bại, `StoreScreen` và `SearchScreen` hiển thị lỗi kèm nút "Thử lại".
4. Biến thể hoặc sản phẩm hết hàng (`stock <= 0`): trang chi tiết hiển thị "Hết hàng", khóa nút "Mua ngay", và thanh dưới đáy chuyển nút "Thêm vào giỏ" thành nút lưu "Yêu thích" (`TAddToWishlist` đồng bộ bảng `wishlists`).
5. Xem đánh giá sản phẩm: khi cấu hình `Enable Product Review` trong `app_config` bật, khách chạm mục điểm sao trên `TProductMetaData` để mở `ProductReviewsScreen` đọc danh sách đánh giá từ bảng `reviews`.
6. Chế độ bảo trì dùng dòng `app_config` có `title = 'maintenanceMode'`. Khi giá trị bật, `HomeScreen_2` mở `MaintenenceModeScreen`.

### Hậu điều kiện
- Các thao tác duyệt, tìm kiếm, lọc và xem chi tiết chỉ đọc dữ liệu, không làm thay đổi giá hay tồn kho.
- Nếu khách bấm biểu tượng trái tim yêu thích, trạng thái được lưu cục bộ và đồng bộ lên bảng `public.wishlists`.

### Activity diagram

```mermaid
flowchart TD
    Start(["Khách vào Trang chủ / Cửa hàng"]) --> LoadCatalog["Tải banner, tab danh mục và sản phẩm phân trang"]
    LoadCatalog --> BrowseWay{"Cách tìm sản phẩm"}

    BrowseWay -->|"Chọn danh mục"| SubCat["Mở SubCategoriesScreen: xem sản phẩm và thương hiệu"]
    SubCat --> PickBrand{"Chạm thương hiệu?"}
    PickBrand -->|"Có"| SearchInit["Mở SearchScreen kèm bộ lọc sẵn"]
    PickBrand -->|"Không"| SelectProd["Chạm một sản phẩm"]

    BrowseWay -->|"Mở thanh tìm kiếm"| Search["Mở SearchScreen"]
    SearchInit --> DoQuery
    Search --> Input["Nhập từ khóa (debounce 300ms) hoặc mở FilterDrawer"]
    Input --> DoQuery["Truy vấn products (is_active = true, ILIKE title/description, lọc category/brand, limit 20)"]
    DoQuery --> QueryOk{"Tải thành công?"}
    QueryOk -->|"Lỗi mạng"| ShowErr["Hiện trạng thái lỗi + nút Thử lại"] --> DoQuery
    QueryOk -->|"Thành công"| HasResult{"Có kết quả?"}
    HasResult -->|"Không"| Empty["Hiện Không tìm thấy sản phẩm"] --> Input
    HasResult -->|"Có"| SelectProd

    BrowseWay -->|"Chạm trực tiếp thẻ sản phẩm"| SelectProd

    SelectProd --> Detail["Mở ProductDetailScreen: tải ảnh, giá, tháp hương, sản phẩm tương tự"]
    Detail --> NeedVar{"Màn hình yêu cầu chọn hoặc có nhiều biến thể?"}
    NeedVar -->|"Có"| ChooseVar["Khách chọn dung tích (50ml / 100ml)"]
    ChooseVar --> CheckStock{"Còn tồn kho?"}
    NeedVar -->|"Không"| CheckStock

    CheckStock -->|"Còn hàng"| ReadyBuy(["Hiện thanh chọn số lượng, Thêm vào giỏ và Mua ngay"])
    CheckStock -->|"Hết hàng"| OutStock(["Khóa Mua ngay, hiện nút lưu Yêu thích"])
```

### Sequence diagram

```mermaid
sequenceDiagram
    actor K as "Khách"
    participant Home as "HomeScreen_2 / StoreScreen"
    participant Search as "SearchScreen / FilterDrawer"
    participant Ctrl as "ProductSearchController"
    participant Detail as "ProductDetailScreen"
    participant DB as "Supabase PostgREST (RLS)"

    K->>Home: Mở Trang chủ hoặc Cửa hàng
    Home->>DB: SELECT tab_config, tab_categories, banners, products + product_variations + brands
    DB-->>Home: Danh sách sản phẩm (created_at DESC, id DESC)

    K->>Search: Mở tìm kiếm, nhập từ khóa hoặc chọn Danh mục / Thương hiệu
    Search->>Ctrl: updateSearch(query) / updateFilters(category, brand)
    Note over Search,Ctrl: Chờ ngừng gõ 300 ms và bỏ qua phản hồi lỗi thời
    Ctrl->>DB: Đọc products kèm biến thể và thương hiệu, lọc danh mục khi có chọn, limit 20
    DB-->>Ctrl: Các dòng thỏa điều kiện và RLS prod_read / var_read
    Ctrl-->>Search: Cập nhật searchResults hoặc loiTimKiem

    K->>Detail: Chạm sản phẩm để xem chi tiết
    Detail->>DB: Đọc mảng ảnh (products.images), app_config và tối đa 6 sản phẩm cùng category_id
    DB-->>Detail: Dữ liệu ảnh, cấu hình đánh giá và sản phẩm gợi ý
    opt Sản phẩm có biến thể dung tích (50ml / 100ml)
        K->>Detail: Chọn chip dung tích trên ProductVariationSelector
        Detail->>Detail: Cập nhật giá, tồn kho theo biến thể và mở TBottomAddCart
    end
```

### Liên kết tới code
- Trang chủ, cửa hàng và danh mục con: [home_2.dart](../../lib/features/shop_2/screens/home/home_2.dart), [t_tab_bar_view_cat.dart](../../lib/features/shop_2/screens/home/widgets/t_tab_bar_view_cat.dart), [store.dart](../../lib/features/shop/screens/store/store.dart), [store_controller.dart](../../lib/features/shop/screens/store/controller/store_controller.dart), [sub_categories.dart](../../lib/features/shop/screens/sub_category/sub_categories.dart), [brand_slider.dart](../../lib/features/shop/screens/sub_category/widgets/brand_slider.dart), [product_repository.dart](../../lib/utils/repository/product_repository.dart).
- Tìm kiếm và lọc: [search_screen.dart](../../lib/features/shop/screens/search_screen/search_screen.dart), [search_controller.dart](../../lib/features/shop/screens/search_screen/controller/search_controller.dart), [filer_drawer.dart](../../lib/features/shop/screens/search_screen/widgets/filer_drawer.dart).
- Chi tiết sản phẩm, biến thể, mùi hương, đánh giá và yêu thích: [product_detail.dart](../../lib/features/shop/products/product_detail.dart), [product_attributes.dart](../../lib/features/shop/products/widgets/product_attributes.dart), [t_product_meta_data.dart](../../lib/features/shop/products/widgets/t_product_meta_data.dart), [scent_profile.dart](../../lib/features/shop/products/widgets/scent_profile.dart), [bottom_add_card.dart](../../lib/features/shop/products/widgets/bottom_add_card.dart), [product_reviews.dart](../../lib/features/shop/products/widgets/product_reviews/product_reviews.dart), [wishlists.dart](../../lib/features/shop/screens/wishlists/wishlists.dart).
- Dữ liệu Mykonos, biến thể dung tích và nốt hương: [20261208000019_doi_sang_nuoc_hoa_mykonos.sql](../../supabase/migrations/20261208000019_doi_sang_nuoc_hoa_mykonos.sql), [20261208000020_bien_the_dung_tich.sql](../../supabase/migrations/20261208000020_bien_the_dung_tich.sql), [20261210000025_not_huong_nuoc_hoa.sql](../../supabase/migrations/20261210000025_not_huong_nuoc_hoa.sql).

---

## 3. Quản lý giỏ hàng

### Mô tả ngắn
Khách thêm sản phẩm (kèm biến thể dung tích nếu có) vào giỏ hàng lưu trên server (`public.cart_items`), tăng/giảm số lượng, tích chọn hoặc bỏ chọn từng món để đưa vào đơn, và xóa món khỏi giỏ.

### Tác nhân
- Khách

### Tiền điều kiện
- Khách đã có phiên đăng nhập hợp lệ (`auth.uid()` khác null).
- Sản phẩm đang hoạt động (`is_active = true`), đã chọn biến thể hợp lệ nếu `requires_variation = true`, và còn tồn kho.

### Luồng chính
1. Tại `ProductDetailScreen`, khách chọn dung tích (nếu có), chỉnh số lượng trên `TBottomAddCart` rồi bấm "Thêm vào giỏ" (hoặc bấm "Mua ngay" để thêm 1 sản phẩm rồi mở thẳng `CartScreen`).
2. `CartController.addToCart` xếp thao tác vào hàng đợi `_enqueue`, đồng bộ dữ liệu giỏ trên máy qua `_migrate` nếu có rồi gọi `_resolveVariation`. Hàm kiểm sản phẩm còn bán, tìm biến thể theo ID thuộc sản phẩm hoặc theo bộ thuộc tính.
3. Controller tìm dòng giỏ theo `(user_id, product_id, variation_id)`. Dòng mới có `selected = true` theo mặc định. Với dòng đã có, controller cộng `quantity` và chỉ cập nhật nếu số lượng cũ vẫn khớp. `_writeQuantity` giới hạn tổng từ 1 đến 999, với tối đa 4 lượt ghi.
4. Controller tải lại giỏ (`_load`) bằng câu `SELECT` nối `products` và `product_variations` để lấy giá hiện hành (ưu tiên `product_variations.price_vnd`, rồi đến `products.sale_price_vnd` và `products.price_vnd`), tồn kho và trạng thái bán.
5. Khách mở `CartScreen` để xem danh sách món. Trên mỗi dòng `CartLine`, khách có thể:
   - Tích hoặc bỏ tích ô chọn món (`setSelected`), hoặc bấm ô "Tất cả" ở thanh đáy (`setAllSelected`) để cập nhật cột `cart_items.selected` trên server.
   - Bấm nút `+` / `-` trên bộ đếm số lượng (`changeQuantity`) để cập nhật `cart_items.quantity` trong giới hạn tồn kho hiện tại và tối đa 999.
   - Vuốt dòng sang trái (hoặc bấm nút `-` khi số lượng đang là 1) và xác nhận hộp thoại để xóa món (`removeFromCart` gửi `DELETE` lên `cart_items`).
6. Thanh đáy `CartScreen` tính lại tổng tiền tạm tính và khoản tiết kiệm chỉ trên các món đang được tích chọn và còn mua được (`selectedItems`), sẵn sàng chuyển sang `CheckoutScreen` khi bấm "Mua hàng".

### Luồng thay thế và ngoại lệ
1. Chưa đăng nhập khi bấm thêm vào giỏ: `CartController` từ chối thao tác và hiện thông báo yêu cầu đăng nhập.
2. Sản phẩm thiếu biến thể bắt buộc, biến thể không khớp sản phẩm hoặc tổng số lượng vượt `999`: thao tác bị chặn ở controller hoặc bởi ràng buộc CSDL (`fk_cart_variation`, `check (quantity > 0 and quantity <= 999)`), ứng dụng báo không thể thêm sản phẩm.
3. Tăng số lượng trên `CartScreen` vượt tồn kho hiện có: `changeQuantity` chặn trước khi gọi DB và báo số lượng còn lại trong kho.
4. Sản phẩm trong giỏ bị ngừng bán hoặc hết hàng sau khi thêm: khi tải giỏ, `_load` phát hiện dòng `!purchasable` đang có `selected = true` thì tự động bỏ tích và gửi `UPDATE cart_items SET selected = false`, đồng thời khóa ô chọn trên `CartLine`.
5. Khi lưu lựa chọn hoặc số lượng thất bại, controller báo lỗi và thử tải lại giỏ. Nếu lần tải lại lỗi, controller hoàn tác trên giao diện. Khi xóa món thất bại, controller báo lỗi và thử tải lại giỏ.
6. Nếu còn dữ liệu giỏ trong `SharedPreferences`, `_migrate` ghi tiến độ khi chuyển từng dòng để tránh cộng lại số lượng khi chạy lại. Dòng chưa chuyển được vẫn lưu trên máy và `CartScreen` hiện cảnh báo.

### Hậu điều kiện
- Dữ liệu giỏ hàng được lưu bền vững trên `public.cart_items` theo từng tài khoản, tuân thủ chỉ mục duy nhất `cart_items_unique_line` và RLS `c_own`.
- Việc thêm hoặc sửa giỏ hàng chưa giữ lượt coupon và chưa trừ tồn kho.

### Activity diagram

```mermaid
flowchart TD
    Start(["Khách ở trang sản phẩm hoặc Giỏ hàng"]) --> Action{"Thao tác giỏ hàng"}

    Action -->|"Thêm vào giỏ / Mua ngay"| HasAuth{"Đã đăng nhập?"}
    HasAuth -->|"Không"| AskLogin["Báo vui lòng đăng nhập"] --> End(["Kết thúc"])
    HasAuth -->|"Có"| CheckVar["Kiểm tra is_active và biến thể hợp lệ"]
    CheckVar --> VarOk{"Biến thể và số lượng 1..999 hợp lệ?"}
    VarOk -->|"Không"| AddErr["Báo lỗi biến thể hoặc số lượng"] --> End
    VarOk -->|"Có"| UpsertLine["Tìm dòng cart_items: chưa có thì INSERT, đã có thì cộng quantity"]
    UpsertLine --> Reload["Tải lại giỏ kèm giá và tồn kho từ DB"]

    Action -->|"Đổi số lượng (+/-)"| QtyOne{"Giảm khi SL == 1?"}
    QtyOne -->|"Có"| ConfirmDel["Hộp thoại xác nhận xóa"]
    QtyOne -->|"Không"| CheckLimit{"Vượt tồn kho hoặc > 999?"}
    CheckLimit -->|"Có"| LimitMsg["Báo số lượng tồn kho tối đa"] --> End
    CheckLimit -->|"Không"| UpdateQty["UPDATE cart_items SET quantity"] --> Reload

    Action -->|"Tích chọn / Chọn tất cả"| UpdateSel["UPDATE cart_items SET selected"] --> Recalc["Tính lại tổng tiền các món đã chọn"] --> End

    Action -->|"Vuốt sang trái xóa món"| ConfirmDel
    ConfirmDel --> AgreeDel{"Đồng ý xóa?"}
    AgreeDel -->|"Không"| End
    AgreeDel -->|"Có"| DeleteRow["DELETE FROM cart_items"] --> Reload

    Reload --> UnselectStale["Tự bỏ chọn món ngừng bán hoặc hết hàng (nếu có)"]
    UnselectStale --> Recalc
```

### Sequence diagram

```mermaid
sequenceDiagram
    actor K as "Khách"
    participant Detail as "ProductDetailScreen / TBottomAddCart"
    participant CartUI as "CartScreen / CartLine"
    participant Ctrl as "CartController"
    participant DB as "PostgREST (cart_items, products, product_variations)"

    K->>Detail: Chọn dung tích, số lượng và bấm Thêm vào giỏ
    Detail->>Ctrl: addToCart(item)
    Ctrl->>DB: SELECT products (requires_variation, is_active) và product_variations
    DB-->>Ctrl: Thông tin biến thể hợp lệ
    Ctrl->>DB: SELECT id, quantity FROM cart_items (user_id, product_id, variation_id)
    alt Chưa có dòng trong giỏ
        Ctrl->>DB: INSERT cart_items (user_id, product_id, variation_id, quantity)
    else Đã có dòng trong giỏ
        Ctrl->>DB: UPDATE cart_items SET quantity = old + added WHERE id = ... AND quantity = old
    end
    Ctrl->>DB: SELECT cart_items JOIN products, product_variations
    DB-->>Ctrl: Dữ liệu giỏ mới nhất
    Ctrl-->>CartUI: Cập nhật danh sách và tổng tạm tính

    opt Tích chọn món trên CartScreen
        K->>CartUI: Bấm ô chọn món hoặc Tất cả
        CartUI->>Ctrl: setSelected / setAllSelected
        Ctrl->>DB: UPDATE cart_items SET selected = true/false
    end

    opt Đổi số lượng trên CartScreen
        K->>CartUI: Bấm + hoặc -
        CartUI->>Ctrl: changeQuantity(item, quantity)
        Ctrl->>DB: UPDATE cart_items SET quantity = newQty
    end

    opt Xóa món khỏi giỏ
        K->>CartUI: Vuốt trái (hoặc giảm từ 1) và xác nhận Xoá
        CartUI->>Ctrl: removeFromCart(id, rowId: rowId)
        Ctrl->>DB: DELETE FROM cart_items WHERE user_id = ... AND id = rowId
        Ctrl->>DB: Tải lại giỏ hàng
    end
```

### Liên kết tới code
- Giao diện giỏ hàng và dòng sản phẩm: [cart.dart](../../lib/features/shop/screens/cart/cart.dart), [cart_line.dart](../../lib/features/shop/screens/cart/widgets/cart_line.dart), [bottom_add_card.dart](../../lib/features/shop/products/widgets/bottom_add_card.dart), [product_detail.dart](../../lib/features/shop/products/product_detail.dart).
- Logic đồng bộ giỏ hàng: [cart_controller.dart](../../lib/features/shop/screens/cart/controller/cart_controller.dart), [cart_item_model.dart](../../lib/features/shop/screens/cart/controller/cart_item_model.dart).
- Bảng, ràng buộc và cột chọn món: [20261123000001_init_shopflow_vn.sql](../../supabase/migrations/20261123000001_init_shopflow_vn.sql), [20261210000024_gio_hang_chon_mon.sql](../../supabase/migrations/20261210000024_gio_hang_chon_mon.sql).

---

## 4. Đặt hàng và thanh toán

### Mô tả ngắn
Khách chọn địa chỉ giao hàng, nhập tối đa 2 mã khuyến mãi (1 mã miễn phí vận chuyển và 1 mã giảm giá sản phẩm), xem báo giá từ server, chọn phương thức COD hoặc VNPay, tạo đơn hàng, thực hiện thanh toán VNPay qua WebView và thanh toán lại khi lần thử trước chưa hoàn tất.

### Tác nhân
- Khách
- VNPay
- Hệ thống hẹn giờ (`pg_cron` gọi `vnpay-reconcile`)

### Tiền điều kiện
- Khách đã đăng nhập, trong giỏ có ít nhất một món được tích chọn (`cart_items.selected = true`), đang bán và đủ tồn kho.
- Khách có thể chọn hoặc thêm địa chỉ qua `UserAddressScreen` và `AddNewAddressScreen`. RPC đối chiếu địa chỉ với `shipping_areas` và mức phí trong `shipping_fees`.
- Với phương thức VNPay: ứng dụng chạy trên Android hoặc iOS và tổng thanh toán nằm trong khoảng `5.000` đến `9.999.999.999` VND (`vnpay_available = true`).

### Luồng chính
1. Khách bấm "Mua hàng" từ `CartScreen` để mở `CheckoutScreen`. Màn hình làm mới giỏ, tải danh sách địa chỉ của khách (ưu tiên `is_default = true`) và gọi RPC `quote_checkout(p_address_id, p_coupon_code, p_ship_coupon_code)`.
2. Khách chọn địa chỉ, nhập ghi chú, chọn COD hoặc VNPay và có thể nhập hai ô mã "Mã miễn phí vận chuyển" và "Mã giảm giá sản phẩm". Màn hình gợi ý `FREESHIP`, `GIAM20K`, `CHAOBAN5` và `MYKONOS15`. `UserAddressScreen` hỗ trợ thêm, sửa, xóa và đặt mặc định qua `save_shipping_address`, `delete_shipping_address` và `set_default_address`. Đổi địa chỉ hoặc ngừng gõ mã 700 ms sẽ kích hoạt báo giá lại.
3. Trước khi gửi yêu cầu đặt hàng, `CheckoutScreen` gọi lại `quote_checkout` và đối chiếu từng giá trị với báo giá đang hiện.
4. Ứng dụng gọi Edge Function `create-payment` kèm Bearer JWT và dữ liệu `{ address_id, method, coupon_code, ship_coupon_code, note }` (không gửi số tiền từ client).
5. `create-payment` xác thực JWT, kiểm cấu hình nếu chọn VNPay rồi gọi `place_order` bằng JWT của khách. `place_order` gọi `prepare_checkout` với `p_quote = false`. Hàm khóa theo người dùng và khóa các dòng giỏ đã chọn, kiểm kho và địa chỉ rồi phân loại tối đa hai mã. Mã `freeship` vào `orders.ship_coupon_code`, mã `fixed` hoặc `percent` vào `orders.coupon_code`. Hàm tạo đơn `pending_payment` / `unpaid` với hạn 30 phút cho VNPay hoặc 24 giờ cho COD, có thể rút ngắn theo `coupons.ends_at`. Cùng giao dịch lưu `order_items`, ghi `order_status_history` với ghi chú "Khách đặt đơn" và xóa các dòng giỏ dùng để tạo đơn. Tồn kho được trừ ở bước xác nhận COD hoặc xác nhận đã thu tiền VNPay.
6. Nếu phương thức là `COD`: `create-payment` trả về `{ order_id, order_code, total_vnd, payment_url: null }`. Ứng dụng mở `OrderSuccessfulScreen` thông báo đã đặt đơn COD và chờ cửa hàng xác nhận.
7. Nếu phương thức là `VNPay`: `create-payment` kiểm tra chủ đơn rồi gọi `startVnpayAttempt`: dùng `service_role` gọi RPC `create_payment_attempt` sinh bản ghi `payments` (`status = 'pending'`, `txn_ref = 'VP...'`), đọc lại `expires_at` của đơn và ký URL thanh toán VNPay bằng HMAC-SHA512 (`vnp_Amount = amount_vnd * 100`).
8. `OrderSuccessfulScreen` đăng ký kênh Realtime cho dòng `orders`, chờ xác nhận đăng ký tối đa 5 giây rồi mở `payment_url` trong `_VnpayWebView`.
9. Khách thực hiện thanh toán trên trang VNPay sandbox:
   - VNPay gửi GET đến `vnpay-ipn`. Edge Function kiểm chữ ký HMAC-SHA512, `vnp_TmnCode` và định dạng `vnp_TxnRef` trước khi gọi `confirm_payment` bằng `service_role`. Với giao dịch mới có `vnp_ResponseCode = '00'`, `vnp_TransactionStatus = '00'` và số tiền khớp cả đơn lẫn lần thử, hàm ghi `payments.status = 'success'`. Nếu đơn chưa bị hủy, chưa cấp kho, chưa ghi nhận đã thu tiền, đồng thời chốt được lượt mã và đủ kho, hàm đặt `stock_allocated = true`, chuyển đơn sang `confirmed` / `paid` và ghi lịch sử. IPN trả `RspCode = '00'` cho kết quả `ok`.
   - Khi điều hướng chính khớp origin và path của URL Return, `_VnpayWebView` chặn điều hướng và đóng WebView. Nếu URL Return được mở trực tiếp bằng trình duyệt, `vnpay-return` trả trang HTML. Trạng thái thu tiền do backend ghi nhận.
10. Sau khi WebView đóng, `OrderSuccessfulScreen` đọc ngay `orders` và chỉ đọc trạng thái lần thử `payments` mới nhất nếu đơn VNPay còn `pending_payment`. Màn hình polling mỗi 10 giây, tối đa 5 phút, và dừng sớm nếu đơn đã thu tiền, đã hủy hoặc có cờ tra soát. Từ migration `0032`, bảng `orders` nằm trong publication `supabase_realtime` nên màn hình nhận trạng thái mới qua Realtime; polling là đường dự phòng.

### Luồng thay thế và ngoại lệ
1. Báo giá thay đổi ngay trước lúc đặt: ở bước 3, nếu kết quả `quote_checkout` mới khác số đang hiện trên màn hình, ứng dụng cập nhật lại bảng tiền và yêu cầu khách xem lại rồi bấm xác nhận lần nữa.
2. `prepare_checkout` từ chối giỏ trống (`CART_EMPTY`), món ngừng bán (`CART_ITEMS_UNAVAILABLE`), thiếu biến thể (`VARIATION_REQUIRED`), vượt tồn kho (`CART_STOCK_UNAVAILABLE`), địa bàn chưa có mức phí (`SHIPPING_FEE_UNAVAILABLE`), hai mã cùng loại hoặc trùng mã (`COUPON_SAME_TYPE`), mã không hợp lệ (`COUPON_INVALID`) và tổng VNPay ngoài ngưỡng khi đặt đơn (`VNPAY_AMOUNT_OUT_OF_RANGE`). `COUPON_INVALID` cũng áp dụng khi khách còn đơn đang giữ lượt mã. Đơn và giỏ giữ nguyên nếu giao dịch tạo đơn thất bại. Tùy lỗi, giao diện cho bỏ mã hoặc kiểm tra lại giỏ.
3. Nếu lỗi cấp URL VNPay sau khi tạo đơn có kèm `order_code`, `CheckoutScreen` hiện mã đơn và nút "Xem đơn hàng" để khách mở đơn đã tạo.
4. Khi đơn VNPay còn chờ thanh toán, còn hạn và không bị gắn cờ tra soát, trang chi tiết đơn có thể hiện "Thanh toán lại". Màn kết quả còn yêu cầu lần thử đã thất bại, khách đóng WebView trước Return hoặc hết thời gian chờ 5 phút. Thao tác gọi Edge Function `retry-payment`.
   - Nếu lần thử trước là `failed` và đơn đủ điều kiện, `create_payment_attempt` tạo `txn_ref` mới. Hạn thanh toán và hạn giữ mã của đơn giữ nguyên.
   - Nếu nhận `PAYMENT_UNDER_RECONCILIATION`, `payment-start.ts` gọi `enqueue_retry_for_order` rồi chạy `reconcileOrder` từ thư viện dùng chung. Phản hồi QUERYDR mã `91` đã xác minh có thể mở khóa lần thử `pending` qua `mark_querydr_not_found` nếu chưa thấy tín hiệu rủi ro và lý do đối soát phù hợp. Nếu lượt hỏi cổng gặp lỗi mạng, hết giờ, lỗi HTTP hoặc phản hồi không đọc được, `mark_querydr_unreachable` có thể mở khóa ký lại trên cùng `txn_ref`, tối đa 3 lần, nếu đơn và lần thử thỏa điều kiện trong SQL. Nếu vẫn vướng đối soát, Edge Function trả HTTP `409`.
5. Bất thường khi `confirm_payment` xử lý IPN hoặc QUERYDR:
   - IPN trên `txn_ref` đã `success` trả `already_processed` (`RspCode = '02'`), trừ trường hợp báo khoản thu thành công với mã giao dịch VNPay khác.
   - Nếu có khoản thu thành công thứ hai trên cùng `txn_ref` hoặc một `txn_ref` khác của đơn đã thu tiền, hàm trả `duplicate_payment_for_order`, bật cờ tra soát để xử lý hoàn tiền và giữ nguyên tồn kho đã cấp. IPN trả `RspCode = '00'`.
   - Đã thu tiền nhưng lúc cấp kho hết hàng: đơn chuyển sang `paid_out_of_stock`, `payment_status = 'paid'`, bật `requires_manual_review = true`.
   - Khoản thu đến sau khi đơn đã hủy hoặc khi lượt giữ mã không còn dùng được sẽ được ghi `payment_status = 'paid'`. Đơn ở `cancelled` và được gắn cờ tra soát để xử lý hoàn tiền.
   - `vnp_TransactionStatus = '01'` (chưa hoàn tất) hoặc `'04'` (đảo giao dịch) được đưa vào hàng đợi và IPN trả `RspCode = '00'`. Khi RPC lỗi, IPN thử xếp việc đối soát riêng và trả `RspCode = '99'`. Theo migration `0016`, lịch đối soát dùng Vault chạy mỗi 5 phút khi đã cấu hình secret. Worker xét ngưỡng 20 lượt hỏi QUERYDR để gắn cờ tra soát. Xem [bảng mã IPN](THANH_TOAN.md#5-xử-lý-ipn).

### Hậu điều kiện
- Bản ghi `orders`, `order_items` và `order_status_history` được lưu cùng giao dịch tạo đơn. `cart_items` giữ các món chưa chọn.
- Đơn COD ở trạng thái `pending_payment` / `unpaid` chờ quản trị xác nhận. Đơn VNPay đã thu tiền, chốt được lượt mã và đủ kho ở trạng thái `confirmed` / `paid` với `stock_allocated = true`.

### Activity diagram

```mermaid
flowchart TD
    Start(["Khách bấm Mua hàng từ Giỏ"]) --> LoadCheckout["Mở CheckoutScreen: tải địa chỉ và gọi quote_checkout"]
    LoadCheckout --> HasAddr{"Có địa chỉ hợp lệ?"}
    HasAddr -->|"Không"| ManageAddr["Mở UserAddressScreen / AddNewAddressScreen lưu địa chỉ"] --> LoadCheckout
    HasAddr -->|"Có"| InputOpt["Chọn địa chỉ, nhập tối đa 2 mã (freeship + sản phẩm), chọn COD / VNPay"]
    InputOpt --> Quote["Gọi quote_checkout lấy tiền hàng, phí ship, giảm giá, tổng tiền"]
    Quote --> QuoteOk{"Báo giá hợp lệ?"}
    QuoteOk -->|"Lỗi mã / giỏ / kho"| ShowQuoteErr["Hiện lỗi và cho bỏ mã hoặc sửa giỏ"] --> InputOpt
    QuoteOk -->|"Hợp lệ"| Submit["Khách xác nhận, app gọi lại quote_checkout"]
    Submit --> SameQuote{"Báo giá khớp với màn hình?"}
    SameQuote -->|"Không"| RefreshUI["Cập nhật giá mới, yêu cầu xác nhận lại"] --> Submit
    SameQuote -->|"Có"| CallCreate["POST Edge Function create-payment (kèm JWT)"]
    CallCreate --> PlaceOrder["place_order gọi prepare_checkout để tạo đơn, lưu món và xóa món đã đặt khỏi giỏ"]
    PlaceOrder --> Method{"Phương thức?"}

    Method -->|"COD"| CodDone(["Mở OrderSuccessfulScreen: Đã đặt đơn COD (pending_payment / unpaid)"])

    Method -->|"VNPay"| CreateAttempt["create_payment_attempt + ký URL PAY HMAC-SHA512"]
    CreateAttempt --> OpenWV["Đăng ký Realtime, đợi tối đa 5 giây rồi mở WebView"]
    OpenWV --> PayAction["Khách giao dịch trên VNPay. WebView chặn Return URL rồi đóng"]
    PayAction --> WaitIPN["Backend xác nhận qua IPN hoặc QUERYDR. App đọc lại DB và polling mỗi 10 giây"]
    WaitIPN --> CheckDB{"Trạng thái đơn trong DB?"}
    CheckDB -->|"paid, không có cờ tra soát và chưa hủy"| VnpayOK(["Hiển thị Đặt hàng thành công"])
    CheckDB -->|"requires_manual_review"| Manual(["Hiện Đơn cần nhân viên xác nhận"])
    CheckDB -->|"cancelled, không có cờ tra soát"| CancelledEnd(["Hiện Đơn hàng đã bị hủy"])
    CheckDB -->|"pending_payment, chưa paid và không có cờ tra soát"| CanRetry{"Còn hạn và khách bấm Thanh toán lại?"}
    CanRetry -->|"Có"| RetryEF["POST retry-payment: kiểm đối soát QUERYDR / cấp lại URL"]
    RetryEF --> RetryAllowed{"Được cấp URL?"}
    RetryAllowed -->|"Có"| OpenWV
    RetryAllowed -->|"Đang đối soát (409)"| WaitRecon(["Nhắc khách chờ đối soát VNPay"])
    RetryAllowed -->|"Lỗi khác"| RetryError(["Hiện lỗi thanh toán lại"])
    CanRetry -->|"Không"| PendingEnd(["Đơn chờ thanh toán hoặc tự hủy khi hết hạn"])
```

### Sequence diagram

```mermaid
sequenceDiagram
    actor K as "Khách"
    participant UI as "CheckoutScreen / OrderSuccessfulScreen"
    participant EF as "create-payment / retry-payment"
    participant DB as "PostgreSQL RPC"
    participant RT as "Supabase Realtime"
    participant WV as "WebView VNPay"
    participant VP as "VNPay Sandbox"
    participant IPN as "vnpay-ipn"

    K->>UI: Chọn địa chỉ, nhập mã freeship và mã sản phẩm
    UI->>DB: quote_checkout(p_address_id, p_coupon_code, p_ship_coupon_code)
    DB-->>UI: subtotal_vnd, shipping_fee_vnd, discount_vnd, total_vnd, vnpay_available

    K->>UI: Bấm xác nhận đặt hàng
    UI->>DB: quote_checkout (kiểm tra báo giá không đổi)
    DB-->>UI: Báo giá khớp
    UI->>EF: POST /create-payment (address_id, method, coupon_code, ship_coupon_code, note, JWT)
    EF->>DB: place_order (bằng JWT khách) gọi prepare_checkout
    DB->>DB: Kiểm giỏ (selected=true), kho, địa chỉ, 2 mã rồi tạo orders, order_items, history và xóa món khỏi giỏ
    DB-->>EF: order_id, order_code, total_vnd

    alt Phương thức COD
        EF-->>UI: order_id, order_code, total_vnd, payment_url = null
        UI-->>K: Hiển thị Đã đặt đơn COD
    else Phương thức VNPay
        EF->>DB: Kiểm chủ đơn rồi gọi create_payment_attempt với p_order_id bằng service_role
        DB-->>EF: txn_ref, amount_vnd, created_at
        EF->>DB: Đọc lại expires_at, status và payment_status của đơn
        EF->>EF: Ký URL PAY bằng HMAC-SHA512
        EF-->>UI: payment_url và thông tin đơn
        UI->>RT: Đăng ký kênh cho dòng orders và đợi tối đa 5 giây
        Note over UI,RT: Từ migration 0032, kênh phát sự kiện, polling là đường dự phòng
        UI->>WV: Mở payment_url
        K->>WV: Thực hiện thanh toán trên VNPay sandbox
        WV->>VP: Gửi giao dịch
        par IPN xác nhận đã thu tiền và đủ kho
            VP->>IPN: GET /vnpay-ipn kèm vnp_SecureHash
            IPN->>IPN: Xác minh HMAC-SHA512, vnp_TmnCode và txn_ref
            IPN->>DB: confirm_payment bằng service_role
            DB->>DB: Khóa orders rồi payments, chốt mã nếu có, trừ kho và chuyển đơn sang confirmed / paid
            DB-->>IPN: ok
            IPN-->>VP: HTTP 200 với RspCode = 00
        and Trình duyệt quay lại ứng dụng
            VP-->>WV: Redirect về VNP_RETURN_URL
            WV-->>UI: Chặn điều hướng Return và đóng WebView
            UI->>DB: Đọc lại orders, đọc lần thử mới nhất nếu đơn còn pending_payment
            loop Mỗi 10 giây, tối đa 5 phút khi còn chờ
                UI->>DB: Đọc lại trạng thái đơn
            end
        end
        DB-->>UI: Đã ghi nhận confirmed / paid
        UI-->>K: Hiển thị Đặt hàng thành công
    end

    opt Khách bấm Thanh toán lại khi đơn VNPay còn pending_payment và còn hạn
        K->>UI: Bấm Thanh toán lại
        UI->>EF: POST /retry-payment (order_id, JWT)
        EF->>DB: Kiểm chủ đơn rồi gọi create_payment_attempt
        alt Còn lần thử pending chưa mở khóa
            DB-->>EF: PAYMENT_UNDER_RECONCILIATION
            EF->>DB: enqueue_retry_for_order
            Note over EF: retry-payment gọi reconcileOrder trong thư viện dùng chung
            EF->>VP: POST QUERYDR
            Note over EF,DB: Có thể mở khóa từ mã 91 đã xác minh hoặc khi lượt hỏi cổng lỗi và đủ điều kiện
            EF->>DB: Nếu đối soát có kết luận hoặc mở khóa được, gọi lại create_payment_attempt
        end
        EF-->>UI: URL thanh toán hoặc lỗi theo kết quả, gồm HTTP 409 nếu còn đối soát
    end
```

### Liên kết tới code
- Màn hình đặt hàng, địa chỉ, kết quả và thanh toán lại: [checkout.dart](../../lib/features/shop/screens/checkout/checkout.dart), [address.dart](../../lib/features/personailization/screens/address/address.dart), [add_new_address.dart](../../lib/features/personailization/screens/address/add_new_address.dart), [address_add_controller.dart](../../lib/features/personailization/controllers/address_add_controller.dart), [payment_gateway.dart](../../lib/utils/http/payments/payment_gateway.dart), [order_successful.dart](../../lib/features/shop/screens/order_successful_screen/order_successful.dart), [order_payment_retry.dart](../../lib/features/shop/screens/orders/widgets/order_payment_retry.dart), [payment_expiry_countdown.dart](../../lib/utils/http/payments/payment_expiry_countdown.dart).
- 5 Edge Functions và thư viện dùng chung: [create-payment/index.ts](../../supabase/functions/create-payment/index.ts), [retry-payment/index.ts](../../supabase/functions/retry-payment/index.ts), [vnpay-ipn/index.ts](../../supabase/functions/vnpay-ipn/index.ts), [vnpay-return/index.ts](../../supabase/functions/vnpay-return/index.ts), [vnpay-reconcile/index.ts](../../supabase/functions/vnpay-reconcile/index.ts), [payment-start.ts](../../supabase/functions/_shared/payment-start.ts), [reconcile.ts](../../supabase/functions/_shared/reconcile.ts), [vnpay.ts](../../supabase/functions/_shared/vnpay.ts), [ipn-results.ts](../../supabase/functions/_shared/ipn-results.ts).
- Migration của luồng thanh toán và giữ lượt mã: [20261123000001_init_shopflow_vn.sql](../../supabase/migrations/20261123000001_init_shopflow_vn.sql), [20261123000003_support_schema.sql](../../supabase/migrations/20261123000003_support_schema.sql), [20261123000004_payment_reconciliation.sql](../../supabase/migrations/20261123000004_payment_reconciliation.sql), [20261124000005_fix_retry_enqueue.sql](../../supabase/migrations/20261124000005_fix_retry_enqueue.sql), [20261127000011_luu_tin_hieu_querydr.sql](../../supabase/migrations/20261127000011_luu_tin_hieu_querydr.sql), [20261210000027_ma_freeship_moi_don.sql](../../supabase/migrations/20261210000027_ma_freeship_moi_don.sql), [20261211000029_hai_ma_va_thanh_toan_lai.sql](../../supabase/migrations/20261211000029_hai_ma_va_thanh_toan_lai.sql), [20261211000030_sua_sau_review.sql](../../supabase/migrations/20261211000030_sua_sau_review.sql), [lịch đối soát 0016](../../supabase/migrations/20261130000016_don_cum_cron.sql).

---

## 5. Quản lý trạng thái đơn

### Mô tả ngắn
Khách theo dõi đơn, tự hủy đơn đủ điều kiện và gửi đánh giá sau khi nhận hàng. Quản trị viên theo dõi thống kê, xác nhận COD, cập nhật giao hàng, xử lý đơn thiếu hàng hoặc cần tra soát và quản lý mã giảm giá.

### Tác nhân
- Khách
- Quản trị
- Hệ thống hẹn giờ (`pg_cron` chạy `shopflow-cancel-expired-orders`)

### Tiền điều kiện
- Khách có phiên đăng nhập để đọc đơn của chính mình (`user_id = auth.uid()`).
- RPC quản trị kiểm tra quyền trong PostgreSQL. Nhóm tài khoản, mã giảm giá và tra soát gọi `is_admin()`. Các RPC `confirm_cod_order`, `advance_order_status` và `resolve_paid_out_of_stock` kiểm tra vai trò trực tiếp trong `profiles`.

### Luồng chính
1. `OrderScreen` có bảy tab lọc gồm Tất cả, Chờ thanh toán, Chờ giao hàng, Đang giao, Đã giao, Đã hủy và Đã trả tiền, thiếu hàng. Chạm vào đơn để mở `OrderItemDetailScreen`, tải `orders` kèm `order_items` và `order_status_history`. Màn chi tiết đăng ký Realtime cho `orders` và `order_status_history`. Hai bảng này nằm trong publication `supabase_realtime` từ migration `0032`, nên màn hình cập nhật ngay khi admin đổi trạng thái; polling mỗi 15 giây là đường dự phòng.
2. `AdminDashboardScreen` hiển thị số đơn hôm nay, tổng tiền của các đơn `paid`, tổng số đơn, số đơn có cờ tra soát và thống kê theo trạng thái. Các số liệu được tính trên tập đơn do màn hình tải.
3. Quản trị viên chuyển sang tab Đơn hàng (`AdminOrdersScreen`), lọc đơn theo trạng thái (đơn có `requires_manual_review = true` được đẩy lên đầu).
4. Với đơn COD đang ở `pending_payment` và còn hạn `expires_at`, quản trị viên bấm "Xác nhận đơn COD" gọi RPC `confirm_cod_order`: hàm kiểm quyền admin, chốt lượt mã giảm giá, trừ tồn kho (`stock_allocated = true`), chuyển `orders.status` sang `confirmed` (giữ `payment_status = 'unpaid'`) và ghi lịch sử.
5. Quản trị viên lần lượt cập nhật tiến độ giao hàng qua RPC `advance_order_status` theo thứ tự hợp lệ: `confirmed` sang `packing`, `packing` sang `shipping`, `shipping` sang `delivered`, và `delivered` sang `completed` (có thể nhập ghi chú cho từng bước). Khi đơn COD chuyển sang `delivered`, RPC đồng thời cập nhật `orders.payment_status = 'paid'`.
6. Chủ đơn ở `delivered` hoặc `completed` có thể mở `ProductReviewScreen` từ nút "Đánh giá sản phẩm". Màn hình hiển thị sản phẩm trong đơn để chọn số sao từ 1 đến 5 và nhập nhận xét. `submit_product_review(p_product_id, p_rating, p_comment, p_order_code)` kiểm tra cấu hình đánh giá và đơn đã nhận. Trigger `refresh_product_rating` tính lại `products.rating_avg` và `products.rating_count`.
7. Tại tab Mã giảm giá (`AdminCouponsScreen`), quản trị viên gọi `admin_list_coupons` để xem mọi mã kèm số lượt đã dùng và số đơn đang giữ mã, gọi `admin_upsert_coupon` để tạo mã mới hoặc sửa giá trị, hạn dùng, đơn tối thiểu, giới hạn lượt (3 loại `fixed`, `percent`, `freeship`), và gạt công tắc gọi `admin_set_coupon_active` để bật/tắt mã.

### Luồng thay thế và ngoại lệ
1. Khách có thể hủy đơn `pending_payment` còn `unpaid` hoặc đơn COD `confirmed` còn `unpaid`. Màn hình ẩn nút hủy nếu đơn có cờ tra soát. `customer_cancel_order` gọi `release_coupon_hold`, hoàn kho nếu đã cấp, chuyển sang `cancelled` và ghi lịch sử. Với VNPay, cờ tra soát, giao dịch `success` hoặc `reversed`, hay việc đối soát còn mở khiến RPC trả `PAYMENT_UNDER_REVIEW`.
2. Quản trị viên có thể gọi `advance_order_status` để hủy đơn từ `pending_payment`, `confirmed` hoặc `packing`. Hàm trả lượt giữ mã, hoàn kho nếu đã cấp và bật `requires_manual_review` nếu đơn đã thu tiền.
3. Xử lý đơn đã thu tiền nhưng thiếu hàng (`paid_out_of_stock`): trên `AdminOrdersScreen`, quản trị viên có hai lựa chọn gọi RPC `resolve_paid_out_of_stock`:
   - `retry_stock` thử cấp lại kho. Nếu thành công, đơn sang `confirmed`. Hàm giữ cờ tra soát khi có nhiều hơn một bản ghi `payments` ở trạng thái `success`.
   - `request_refund`: trả lượt coupon, chuyển đơn sang `cancelled` và bật `requires_manual_review = true` để hoàn tiền.
4. Ô "Cần tra soát" trên `AdminDashboardScreen` mở `AdminReviewScreen`. RPC `admin_review_queue` trả các đơn có cờ tra soát hoặc đối soát chưa đóng, kèm các lần thử và số lượt QUERYDR của từng việc còn mở. Sau khi xử lý nghiệp vụ bên ngoài ứng dụng, quản trị viên bấm "Đã xử lý" và nhập ghi chú tối thiểu 5 ký tự sau khi bỏ khoảng trắng hai đầu. `admin_resolve_review` đóng các việc đang mở với `resolution = 'admin_xu_ly'`, tắt cờ và ghi lịch sử.
5. Tự động hủy đơn quá hạn: mỗi phút, job `shopflow-cancel-expired-orders` của `pg_cron` gọi `cancel_expired_orders()`, quét các đơn `pending_payment` còn `unpaid` có `expires_at <= clock_timestamp()` bằng `FOR UPDATE SKIP LOCKED`, chuyển sang `cancelled`, trả lượt coupon và ghi lịch sử "Tự hủy do quá hạn thanh toán" với `changed_by = NULL`.
6. Thiếu quyền quản trị trả `FORBIDDEN` hoặc `FORBIDDEN_ADMIN_ONLY` tùy RPC. Nếu cặp trạng thái không hợp lệ, `advance_order_status` trả lỗi theo mẫu `INVALID_TRANSITION_<từ>_TO_<đến>`. Mã đã dùng và bị đổi loại trả `COUPON_TYPE_LOCKED`. Giới hạn lượt thấp hơn số đã dùng trả `COUPON_LIMIT_BELOW_USED`. `submit_product_review` trả `REVIEW_PURCHASE_REQUIRED` nếu mã đơn không chứng minh khách đã nhận sản phẩm. Ràng buộc duy nhất trên `reviews` chặn đánh giá trùng theo cặp sản phẩm và người dùng.

### Hậu điều kiện
- Các thao tác chuyển trạng thái nêu trên ghi `order_status_history` cùng giao dịch. `changed_by` lưu `auth.uid()` với thao tác của khách hoặc quản trị viên, và để `NULL` khi `confirm_payment` hoặc cron tự cập nhật. Thao tác đóng tra soát ghi lịch sử với trạng thái trước và sau giống nhau.
- Khi cấp hoặc hoàn kho, RPC cập nhật `stock_allocated` theo kết quả. Khi chốt lượt mã, `used_count` tăng. Khi hủy đơn, lượt đã chốt được trả qua `release_coupon_hold`.

### Activity diagram

```mermaid
flowchart TD
    Start(["Đơn hàng đã được tạo (pending_payment)"]) --> WaitStage{"Sự kiện tiếp theo"}

    WaitStage -->|"Quá hạn khi pending_payment và unpaid"| AutoCancel["Cron gọi cancel_expired_orders mỗi phút"] --> EndCancel(["Đơn đã hủy, đã nhả lượt mã nếu có"])
    WaitStage -->|"Khách yêu cầu hủy"| CheckReview{"Đơn đủ điều kiện hủy và không vướng tra soát?"}
    CheckReview -->|"Không"| BlockCancel["Từ chối hủy"] --> WaitStage
    CheckReview -->|"Có"| CustCancel["customer_cancel_order: cancelled, nhả lượt mã và hoàn kho nếu có"] --> EndCancel

    WaitStage -->|"Admin xác nhận COD còn hạn"| ConfirmCod["confirm_cod_order: chốt mã và trừ kho rồi chuyển sang confirmed (unpaid)"] --> PackOrCancel
    WaitStage -->|"IPN hoặc QUERYDR xác nhận đã thu VNPay"| CouponOk{"Lượt mã còn hiệu lực hoặc đơn không dùng mã?"}
    CouponOk -->|"Không"| NeedRefund
    CouponOk -->|"Có"| StockOk{"Đủ tồn kho?"}
    WaitStage -->|"Admin hủy đơn chờ thanh toán"| EndCancel
    StockOk -->|"Có"| VnpConfirmed["confirmed (paid, stock_allocated = true)"] --> PackOrCancel
    StockOk -->|"Không"| OutStock["paid_out_of_stock (requires_manual_review = true)"]

    OutStock --> AdminResolve{"Admin xử lý thiếu hàng"}
    AdminResolve -->|"Nhập thêm kho -> Thử cấp lại hàng"| VnpConfirmed
    AdminResolve -->|"Đánh dấu chờ hoàn tiền"| NeedRefund["cancelled + paid + requires_manual_review"] --> ReviewQueue

    PackOrCancel{"Thao tác tại confirmed"} -->|"Khách hủy (chỉ COD unpaid) hoặc Admin hủy"| CancelConfirmed["cancelled + hoàn kho + trả mã (bật tra soát nếu đã paid)"]
    CancelConfirmed --> CheckPaid{"Đơn đã paid?"}
    CheckPaid -->|"Có"| ReviewQueue["Màn Cần tra soát (admin_review_queue)"]
    CheckPaid -->|"Không"| EndCancel

    PackOrCancel -->|"Admin chuyển trạng thái"| Packing["packing"]
    Packing -->|"Admin hủy"| CancelConfirmed
    Packing -->|"Admin chuyển trạng thái"| Shipping["shipping"]
    Shipping -->|"Admin chuyển trạng thái"| Delivered["delivered (COD đồng thời ghi payment_status = paid)"]
    Delivered -->|"Admin chuyển trạng thái"| Completed(["completed"])

    Delivered -.->|"Chủ đơn mở Đánh giá"| ReviewProd["submit_product_review -> cập nhật rating_avg, rating_count"]
    Completed -.->|"Chủ đơn mở Đánh giá"| ReviewProd

    ReviewQueue --> ManualAct["Admin hoàn tiền / đối soát ngoài app rồi bấm Đã xử lý"]
    ManualAct --> CloseReview(["admin_resolve_review: đóng đối soát, tắt cờ, ghi lịch sử"])
```

### Sequence diagram

```mermaid
sequenceDiagram
    actor K as "Khách"
    actor A as "Quản trị"
    participant Cron as "pg_cron"
    participant KUI as "OrderScreen / OrderItemDetailScreen"
    participant AUI as "AdminShell (Orders / Review / Coupons)"
    participant DB as "PostgreSQL qua PostgREST"
    participant RT as "Supabase Realtime"

    K->>KUI: Xem danh sách và chi tiết đơn
    KUI->>DB: SELECT orders, order_items, order_status_history
    DB-->>KUI: Thông tin đơn và timeline
    KUI->>RT: Đăng ký thay đổi của orders và order_status_history
    Note over KUI,RT: Từ migration 0032, kênh phát sự kiện khi đơn đổi
    KUI->>DB: Polling dự phòng mỗi 15 giây

    alt Khách tự hủy đơn chưa thu tiền
        K->>KUI: Bấm Huỷ đơn và xác nhận
        KUI->>DB: customer_cancel_order với p_order_id
        DB->>DB: Kiểm chủ đơn, chặn nếu đang đối soát VNPay, trả mã, hoàn kho, ghi lịch sử
        DB-->>KUI: Đã hủy đơn
    else Hệ thống tự hủy đơn quá hạn
        Cron->>DB: cancel_expired_orders() mỗi phút
        DB->>DB: Hủy đơn pending_payment + unpaid quá expires_at và trả lượt mã
    else Quản trị xử lý đơn COD và giao hàng
        A->>AUI: Bấm Xác nhận đơn COD
        AUI->>DB: confirm_cod_order(p_order_id)
        DB->>DB: Kiểm profiles.role, chốt mã, trừ kho và chuyển sang confirmed
        A->>AUI: Lần lượt chọn packing, shipping, delivered, completed
        AUI->>DB: advance_order_status(p_order_id, p_to, p_note)
        DB->>DB: Kiểm cặp trạng thái, COD tới delivered thì payment_status = paid, ghi lịch sử
        KUI->>DB: Đọc lại khi polling
        DB-->>KUI: Trả trạng thái và lịch sử đã cập nhật
    else Quản trị xử lý đơn Cần tra soát và Mã giảm giá
        A->>AUI: Mở Cần tra soát từ Tổng quan
        AUI->>DB: admin_review_queue()
        DB-->>AUI: Đơn có requires_manual_review hoặc đối soát mở
        A->>AUI: Xử lý hoàn tiền ngoài app, bấm Đã xử lý + nhập ghi chú
        AUI->>DB: admin_resolve_review(p_order_id, p_note)
        DB->>DB: Đóng đối soát (admin_xu_ly), tắt cờ tra soát, ghi order_status_history
        A->>AUI: Tạo / sửa / bật tắt mã tại tab Mã giảm giá
        AUI->>DB: admin_list_coupons / admin_upsert_coupon / admin_set_coupon_active
    end

    opt Khách đánh giá sản phẩm khi đơn đã delivered hoặc completed
        K->>KUI: Bấm Đánh giá sản phẩm mở ProductReviewScreen
        KUI->>DB: submit_product_review(p_product_id, p_rating, p_comment, p_order_code)
        DB->>DB: Kiểm đơn đã nhận của chính khách, INSERT reviews, trigger refresh_product_rating
        DB-->>KUI: Đã gửi đánh giá
    end
```

### Lịch sử đơn hàng DH26112900006

Theo dữ liệu production được ghi nhận ngày 11/12/2026, đơn `DH26112900006` thu 229.000 VND qua VNPay sandbox (ngân hàng NCB, `txn_ref = VP6`, mã giao dịch `15752868`). Thời điểm ghi nhận thu tiền là 11:11:39 UTC ngày 29/11/2026, tức 18:11:39 giờ Việt Nam. [Bằng chứng VNPay sandbox](THANH_TOAN.md#9-bằng-chứng-vnpay-sandbox)

Bảng dưới lấy từ `order_status_history` trên production (giờ Việt Nam).

| Giờ 29/11/2026 | Từ | Sang | Ghi chú | Người thao tác |
|---|---|---|---|---|
| 18:10:46 | (mới tạo) | `pending_payment` | Khách đặt đơn | Khách |
| 18:11:39 | `pending_payment` | `confirmed` | IPN VNPay xác nhận thành công | Hệ thống (IPN) |
| 21:59:54 | `confirmed` | `packing` | | Quản trị viên |
| 22:00:16 | `packing` | `shipping` | | Quản trị viên |
| 22:00:33 | `shipping` | `delivered` | | Quản trị viên |
| 22:00:48 | `delivered` | `completed` | | Quản trị viên |

### Liên kết tới code
- Màn hình đơn hàng và đánh giá phía khách: [order.dart](../../lib/features/shop/screens/orders/order.dart), [order_controller.dart](../../lib/features/shop/screens/order_successful_screen/controllers/order_controller.dart), [ordered_item_detail.dart](../../lib/features/shop/screens/orders/ordered_item_detail.dart/ordered_item_detail.dart), [product_review_screen.dart](../../lib/features/authentication/screens/product_review_screen/product_review_screen.dart), [product_review_input.dart](../../lib/features/authentication/screens/product_review_screen/widgets/product_review_input.dart), [review_controller.dart](../../lib/features/shop/products/widgets/product_reviews/controller/review_controller.dart).
- Màn hình quản trị đơn, tổng quan, tra soát và mã giảm giá: [admin_shell.dart](../../lib/features/admin/admin_shell.dart), [admin_dashboard.dart](../../lib/features/admin/admin_dashboard.dart), [admin_orders.dart](../../lib/features/shop/screens/orders/admin_orders.dart), [admin_review.dart](../../lib/features/admin/admin_review.dart), [admin_coupons.dart](../../lib/features/admin/admin_coupons.dart).
- RPC vòng đời đơn, cron, hủy đơn, đánh giá, tra soát và quản lý mã: [20261123000001_init_shopflow_vn.sql](../../supabase/migrations/20261123000001_init_shopflow_vn.sql), [20261123000003_support_schema.sql](../../supabase/migrations/20261123000003_support_schema.sql), [20261127000010_lich_huy_don_het_han.sql](../../supabase/migrations/20261127000010_lich_huy_don_het_han.sql), [20261130000016_don_cum_cron.sql](../../supabase/migrations/20261130000016_don_cum_cron.sql), [20261210000022_khach_huy_don.sql](../../supabase/migrations/20261210000022_khach_huy_don.sql), [20261211000031_admin_ma_giam_gia_va_tra_soat.sql](../../supabase/migrations/20261211000031_admin_ma_giam_gia_va_tra_soat.sql).
