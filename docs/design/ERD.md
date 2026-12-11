# ERD và lược đồ quan hệ của ShopFlow VN

ShopFlow VN dùng PostgreSQL trên Supabase. Schema `public` có 21 bảng và 43 hàm theo số liệu production ngày 11/12/2026, chia thành bốn nhóm từ tài khoản đến đối soát. Nhóm chọn mô hình quan hệ thay vì NoSQL vì đơn, dòng hàng, tồn kho và lượt mã giảm giá cần khóa ngoại, ràng buộc và giao dịch để cập nhật nhất quán. Lược đồ bên dưới đối chiếu migration `0001` đến `0032`.

## Sơ đồ ERD

`||` là đúng một, `|o` là không hoặc một, `o{` là không hoặc nhiều. PK, FK và UK lần lượt là khóa chính, khóa ngoại và khóa duy nhất. Nét liền chỉ quan hệ mà FK tham gia khóa chính của bảng con. Sơ đồ tập trung vào các khóa và một số cột nghiệp vụ, lược đồ bên dưới liệt kê đủ cột. Bảng `auth_users` trong sơ đồ là `auth.users` của Supabase Auth, nằm ngoài 21 bảng.

### Người dùng, địa chỉ và vùng giao hàng

```mermaid
erDiagram
    auth_users {
        uuid id PK
    }
    profiles {
        uuid id PK,FK
        user_role role
    }
    addresses {
        bigserial id PK
        uuid user_id FK
        text ward_code
        boolean is_default
    }
    shipping_areas {
        text ward_code PK
        text province_code
    }
    shipping_fees {
        text province_code PK
        bigint fee_vnd
    }
    auth_users ||--o| profiles : "id"
    profiles ||..o{ addresses : "user_id"
```

### Danh mục, sản phẩm và cấu hình giao diện

```mermaid
erDiagram
    brands {
        bigserial id PK
        text name UK
    }
    categories {
        bigserial id PK
        bigint parent_id FK
    }
    products {
        bigserial id PK
        text sku UK
        bigint brand_id FK
        bigint category_id FK
        jsonb scent
    }
    product_variations {
        bigserial id PK
        bigint product_id FK
    }
    app_config {
        text title PK
    }
    banners {
        bigint id PK
    }
    tab_config {
        bigint id PK
    }
    tab_categories {
        bigint tab_id PK,FK
        bigint category_id PK,FK
    }
    categories |o..o{ categories : "parent_id"
    brands |o..o{ products : "brand_id"
    categories |o..o{ products : "category_id"
    products ||..o{ product_variations : "product_id"
    tab_config ||--o{ tab_categories : "tab_id"
    categories ||--o{ tab_categories : "category_id"
```

### Giỏ hàng, đơn hàng, đánh giá và mã giảm giá

```mermaid
erDiagram
    cart_items {
        bigserial id PK
        uuid user_id FK
        bigint product_id FK
        bigint variation_id FK
        integer quantity
        boolean selected
    }
    coupons {
        text code PK
        discount_type type
    }
    orders {
        bigserial id PK
        text order_code UK
        uuid user_id FK
        order_status status
        payment_status_t payment_status
        text coupon_code FK
        text ship_coupon_code FK
        timestamptz coupon_hold_until
    }
    order_items {
        bigserial id PK
        bigint order_id FK
        bigint product_id FK
        bigint variation_id FK
        text product_name
        bigint unit_price_vnd
    }
    order_status_history {
        bigserial id PK
        bigint order_id FK
        uuid changed_by FK
    }
    reviews {
        bigint id PK
        bigint product_id FK
        uuid user_id FK
        bigint order_id FK
    }
    wishlists {
        uuid user_id PK,FK
        bigint product_id PK,FK
    }
    auth_users {
        uuid id PK
    }
    auth_users ||--o{ wishlists : "user_id"
    products ||--o{ wishlists : "product_id"
    profiles ||..o{ cart_items : "user_id"
    products ||..o{ cart_items : "product_id"
    product_variations |o..o{ cart_items : "FK tổ hợp (variation_id, product_id)"
    profiles ||..o{ orders : "user_id"
    coupons |o..o{ orders : "coupon_code"
    coupons |o..o{ orders : "ship_coupon_code"
    orders ||..o{ order_items : "order_id"
    products ||..o{ order_items : "product_id"
    product_variations |o..o{ order_items : "FK tổ hợp (variation_id, product_id)"
    orders ||..o{ order_status_history : "order_id"
    profiles |o..o{ order_status_history : "changed_by"
    products ||..o{ reviews : "product_id"
    profiles ||..o{ reviews : "user_id"
    orders |o..o{ reviews : "order_id"
```

### Thanh toán và đối soát

```mermaid
erDiagram
    payments {
        bigserial id PK
        bigint order_id FK
        text txn_ref UK
        bigint amount_vnd
        payment_attempt_status status
    }
    payment_reconciliations {
        bigserial id PK
        text txn_ref
        timestamptz resolved_at
    }
    orders ||..o{ payments : "order_id"
```

Trigger `provision_profile` tự tạo hồ sơ khi có tài khoản mới. Bảng `wishlists` tham chiếu trực tiếp `auth.users(id)`. Xem [20261123000003_support_schema.sql](../../supabase/migrations/20261123000003_support_schema.sql) và [20261201000017_danh_sach_yeu_thich.sql](../../supabase/migrations/20261201000017_danh_sach_yeu_thich.sql).

`shipping_areas.ward_code` và `shipping_fees.province_code` dùng để tra vùng và phí giao hàng trong RPC. `orders.shipping_address` lưu bản chụp địa chỉ dạng `jsonb`. `payment_reconciliations.txn_ref` dùng cùng mã với `payments.txn_ref` để tra cứu. Các liên kết nghiệp vụ này không khai báo khóa ngoại trong migration. Nhờ chỉ mục duy nhất có điều kiện, mỗi `txn_ref` có thể có nhiều việc đối soát đã đóng nhưng tối đa một việc đang mở.

## Lược đồ quan hệ

`bigserial` và `bigint ... identity` đều lưu số nguyên 64 bit tự tăng. Cột không có `not null` và không thuộc khóa chính thì cho phép `NULL` (trong bảng ghi là `NULL`). Cuối mỗi bảng có liên kết tới migration định nghĩa cấu trúc hoặc ràng buộc liên quan.

### Người dùng, địa chỉ và vùng giao hàng

#### `profiles`

| Cột | Kiểu | Ràng buộc và mặc định | Ý nghĩa |
|---|---|---|---|
| `id` | `uuid` | `primary key references auth.users(id) on delete cascade` | Định danh dòng |
| `full_name` | `text` | NULL | Họ tên |
| `phone` | `text` | NULL | Số điện thoại |
| `avatar_url` | `text` | NULL | Đường dẫn ảnh đại diện |
| `role` | `user_role` | `not null default 'customer'` | Vai trò khách hoặc quản trị |
| `created_at` | `timestamptz` | `not null default now()` | Thời điểm tạo |

Migration [0001](../../supabase/migrations/20261123000001_init_shopflow_vn.sql).

#### `addresses`

| Cột | Kiểu | Ràng buộc và mặc định | Ý nghĩa |
|---|---|---|---|
| `id` | `bigserial` | `primary key` | Định danh dòng |
| `user_id` | `uuid` | `not null references public.profiles(id) on delete cascade` | Chủ sở hữu |
| `receiver_name` | `text` | `not null` | Tên người nhận |
| `phone` | `text` | `not null` | Số điện thoại |
| `province_code` | `text` | `not null` | Mã tỉnh/thành |
| `province_name` | `text` | `not null` | Tên tỉnh/thành |
| `district_code` | `text` | `not null` | Mã huyện, có thể là chuỗi rỗng với vùng hai cấp |
| `district_name` | `text` | `not null` | Tên huyện, có thể rỗng |
| `ward_code` | `text` | `not null` | Mã phường/xã |
| `ward_name` | `text` | `not null` | Tên phường/xã |
| `street` | `text` | `not null` | Số nhà và đường |
| `is_default` | `boolean` | `not null default false` | Địa chỉ mặc định |
| `created_at` | `timestamptz` | `not null default now()` | Thời điểm tạo |

Migration [0001](../../supabase/migrations/20261123000001_init_shopflow_vn.sql).

#### `shipping_areas`

| Cột | Kiểu | Ràng buộc và mặc định | Ý nghĩa |
|---|---|---|---|
| `ward_code` | `text` | `primary key` | Mã phường/xã |
| `ward_name` | `text` | `not null` | Tên phường/xã |
| `district_code` | `text` | `not null` | Mã huyện, có thể là chuỗi rỗng với vùng hai cấp |
| `district_name` | `text` | `not null` | Tên huyện, có thể rỗng |
| `province_code` | `text` | `not null` | Mã tỉnh/thành |
| `province_name` | `text` | `not null` | Tên tỉnh/thành |

Migration [0001](../../supabase/migrations/20261123000001_init_shopflow_vn.sql).

#### `shipping_fees`

| Cột | Kiểu | Ràng buộc và mặc định | Ý nghĩa |
|---|---|---|---|
| `province_code` | `text` | `primary key` | Mã tỉnh/thành |
| `province_name` | `text` | `not null` | Tên tỉnh/thành |
| `fee_vnd` | `bigint` | `not null check (fee_vnd >= 0)` | Phí giao hàng, đồng VND |

Migration [0001](../../supabase/migrations/20261123000001_init_shopflow_vn.sql).

### Danh mục, sản phẩm và cấu hình giao diện

#### `brands`

| Cột | Kiểu | Ràng buộc và mặc định | Ý nghĩa |
|---|---|---|---|
| `id` | `bigserial` | `primary key` | Định danh dòng |
| `name` | `text` | `not null unique` | Tên hiển thị |
| `logo_url` | `text` | NULL | Đường dẫn logo |

Migration [0001](../../supabase/migrations/20261123000001_init_shopflow_vn.sql).

#### `categories`

| Cột | Kiểu | Ràng buộc và mặc định | Ý nghĩa |
|---|---|---|---|
| `id` | `bigserial` | `primary key` | Định danh dòng |
| `name` | `text` | `not null` | Tên hiển thị |
| `parent_id` | `bigint` | `references public.categories(id) on delete set null` | Danh mục cha, NULL là danh mục gốc |
| `image_url` | `text` | NULL | Đường dẫn ảnh |

Migration [0001](../../supabase/migrations/20261123000001_init_shopflow_vn.sql).

#### `products`

| Cột | Kiểu | Ràng buộc và mặc định | Ý nghĩa |
|---|---|---|---|
| `id` | `bigserial` | `primary key` | Định danh dòng |
| `sku` | `text` | `unique` | Mã hàng |
| `title` | `text` | `not null` | Tên sản phẩm |
| `description` | `text` | NULL | Mô tả sản phẩm |
| `brand_id` | `bigint` | `references public.brands(id) on delete set null` | Thương hiệu |
| `category_id` | `bigint` | `references public.categories(id) on delete set null` | Danh mục |
| `price_vnd` | `bigint` | `not null check (price_vnd >= 0)` | Giá niêm yết, đồng VND |
| `sale_price_vnd` | `bigint` | `check (sale_price_vnd >= 0)` | Giá khuyến mãi, đồng VND |
| `stock` | `integer` | `not null default 0 check (stock >= 0)` | Tồn kho |
| `thumbnail_url` | `text` | NULL | Ảnh đại diện sản phẩm |
| `images` | `jsonb` | `not null default '[]'::jsonb` | Mảng đường dẫn ảnh |
| `is_active` | `boolean` | `not null default true` | Cờ đang hiển thị hoặc hoạt động |
| `requires_variation` | `boolean` | `not null default false` | Bắt buộc chọn biến thể |
| `created_at` | `timestamptz` | `not null default now()` | Thời điểm tạo |
| `search_text` | `text` | `not null default ''` | Văn bản bỏ dấu do trigger cập nhật |
| `rating_avg` | `numeric(2,1)` | `not null default 0` | Điểm đánh giá trung bình do trigger tổng hợp |
| `rating_count` | `bigint` | `not null default 0` | Số đánh giá do trigger tổng hợp |
| `scent` | `jsonb` | NULL | Thông tin mùi hương, nồng độ và các tầng hương |

Migration [0001](../../supabase/migrations/20261123000001_init_shopflow_vn.sql), [0003](../../supabase/migrations/20261123000003_support_schema.sql), [0025](../../supabase/migrations/20261210000025_not_huong_nuoc_hoa.sql).

#### `product_variations`

| Cột | Kiểu | Ràng buộc và mặc định | Ý nghĩa |
|---|---|---|---|
| `id` | `bigserial` | `primary key` | Định danh dòng |
| `product_id` | `bigint` | `not null references public.products(id) on delete cascade` | Sản phẩm liên quan |
| `label` | `text` | `not null` | Nhãn biến thể |
| `attributes` | `jsonb` | `not null default '{}'::jsonb` | Thuộc tính biến thể dạng JSON |
| `price_vnd` | `bigint` | `not null check (price_vnd >= 0)` | Giá biến thể, đồng VND |
| `stock` | `integer` | `not null default 0 check (stock >= 0)` | Tồn kho |

Migration [0001](../../supabase/migrations/20261123000001_init_shopflow_vn.sql).

#### `app_config`

| Cột | Kiểu | Ràng buộc và mặc định | Ý nghĩa |
|---|---|---|---|
| `title` | `text` | `primary key` | Tiêu đề hoặc tên cấu hình |
| `value` | `text` | `not null` | Giá trị cấu hình dạng chuỗi |

Migration [0003](../../supabase/migrations/20261123000003_support_schema.sql).

#### `banners`

| Cột | Kiểu | Ràng buộc và mặc định | Ý nghĩa |
|---|---|---|---|
| `id` | `bigint` | `generated by default as identity primary key` | Định danh dòng |
| `image_url` | `text` | `not null` | Đường dẫn ảnh |
| `target_screen` | `text` | NULL | Đích điều hướng của banner |
| `position` | `text` | `not null default 'home'` | Vị trí banner |
| `is_active` | `boolean` | `not null default true` | Cờ đang hiển thị hoặc hoạt động |
| `sort_order` | `integer` | `not null default 0` | Thứ tự hiển thị |
| `created_at` | `timestamptz` | `not null default now()` | Thời điểm tạo |

Migration [0003](../../supabase/migrations/20261123000003_support_schema.sql).

#### `tab_config`

| Cột | Kiểu | Ràng buộc và mặc định | Ý nghĩa |
|---|---|---|---|
| `id` | `bigint` | `generated by default as identity primary key` | Định danh dòng |
| `title` | `text` | `not null` | Tiêu đề hoặc tên cấu hình |
| `tab_location` | `text` | `not null check (tab_location in ('home', 'home1', 'store'))` | Vị trí tab |
| `is_active` | `boolean` | `not null default true` | Cờ đang hiển thị hoặc hoạt động |
| `is_icon` | `boolean` | `not null default false` | Tab dùng biểu tượng |
| `sort_order` | `integer` | `not null default 0` | Thứ tự hiển thị |

Migration [0003](../../supabase/migrations/20261123000003_support_schema.sql).

#### `tab_categories`

| Cột | Kiểu | Ràng buộc và mặc định | Ý nghĩa |
|---|---|---|---|
| `tab_id` | `bigint` | `not null references public.tab_config(id) on delete cascade`, thuộc `primary key (tab_id, category_id)` | Tab cấu hình |
| `category_id` | `bigint` | `not null references public.categories(id) on delete cascade`, thuộc `primary key (tab_id, category_id)` | Danh mục |
| `sort_order` | `integer` | `not null default 0` | Thứ tự hiển thị |

Migration [0003](../../supabase/migrations/20261123000003_support_schema.sql).

### Giỏ hàng, đơn hàng, đánh giá và mã giảm giá

#### `cart_items`

| Cột | Kiểu | Ràng buộc và mặc định | Ý nghĩa |
|---|---|---|---|
| `id` | `bigserial` | `primary key` | Định danh dòng |
| `user_id` | `uuid` | `not null references public.profiles(id) on delete cascade` | Chủ sở hữu |
| `product_id` | `bigint` | `not null references public.products(id) on delete cascade` | Sản phẩm liên quan |
| `variation_id` | `bigint` | NULL | Biến thể tùy chọn, phải thuộc đúng sản phẩm |
| `quantity` | `integer` | `not null check (quantity > 0 and quantity <= 999)` | Số lượng |
| `added_at` | `timestamptz` | `not null default now()` | Thời điểm thêm giỏ |
| `selected` | `boolean` | `not null default true` | Chọn dòng giỏ để báo giá và đặt hàng |

Migration [0001](../../supabase/migrations/20261123000001_init_shopflow_vn.sql), [0024](../../supabase/migrations/20261210000024_gio_hang_chon_mon.sql).

#### `orders`

| Cột | Kiểu | Ràng buộc và mặc định | Ý nghĩa |
|---|---|---|---|
| `id` | `bigserial` | `primary key` | Định danh dòng |
| `order_code` | `text` | `not null unique` | Mã đơn dùng để hiển thị |
| `user_id` | `uuid` | `not null references public.profiles(id) on delete restrict` | Chủ sở hữu |
| `status` | `order_status` | `not null default 'pending_payment'` | Trạng thái xử lý đơn |
| `payment_status` | `payment_status_t` | `not null default 'unpaid'` | Trạng thái thanh toán của đơn |
| `method` | `payment_method` | `not null` | Phương thức COD hoặc VNPay |
| `subtotal_vnd` | `bigint` | `not null check (subtotal_vnd >= 0)` | Tổng tiền hàng |
| `shipping_fee_vnd` | `bigint` | `not null default 0 check (shipping_fee_vnd >= 0)` | Phí giao hàng chụp tại lúc đặt |
| `discount_vnd` | `bigint` | `not null default 0 check (discount_vnd >= 0)` | Số tiền giảm |
| `total_vnd` | `bigint` | `not null check (total_vnd >= 0)` | Tổng tiền phải trả |
| `coupon_code` | `text` | `references public.coupons(code) on delete restrict` | Mã giảm tiền hàng đã áp (loại `fixed` hoặc `percent`) |
| `ship_coupon_code` | `text` | `references public.coupons(code) on delete restrict` | Mã freeship đã áp (loại `freeship`), từ migration 0029 |
| `coupon_hold_until` | `timestamptz` | NULL | Hạn giữ lượt coupon |
| `coupon_redeemed` | `boolean` | `not null default false` | Đã chốt lượt coupon |
| `coupon_released` | `boolean` | `not null default false` | Đã giải phóng lượt coupon |
| `shipping_address` | `jsonb` | `not null` | Bản chụp địa chỉ giao hàng tại lúc đặt |
| `note` | `text` | NULL | Ghi chú nghiệp vụ |
| `requires_manual_review` | `boolean` | `not null default false` | Cần nhân viên đối soát hoặc xử lý |
| `manual_review_reason` | `text` | NULL | Lý do cần xử lý |
| `stock_allocated` | `boolean` | `not null default false` | Đã cấp kho một lần cho đơn |
| `expires_at` | `timestamptz` | NULL | Hạn chờ thanh toán hoặc xác nhận COD |
| `created_at` | `timestamptz` | `not null default now()` | Thời điểm tạo |
| `updated_at` | `timestamptz` | `not null default now()` | Thời điểm cập nhật |

Migration [0001](../../supabase/migrations/20261123000001_init_shopflow_vn.sql), [0029](../../supabase/migrations/20261211000029_hai_ma_va_thanh_toan_lai.sql).

#### `order_items`

| Cột | Kiểu | Ràng buộc và mặc định | Ý nghĩa |
|---|---|---|---|
| `id` | `bigserial` | `primary key` | Định danh dòng |
| `order_id` | `bigint` | `not null references public.orders(id) on delete cascade` | Đơn hàng liên quan |
| `product_id` | `bigint` | `not null references public.products(id) on delete restrict` | Sản phẩm liên quan |
| `variation_id` | `bigint` | NULL | Biến thể tùy chọn, phải thuộc đúng sản phẩm |
| `product_name` | `text` | `not null` | Tên sản phẩm chụp khi đặt |
| `variation_label` | `text` | NULL | Nhãn biến thể chụp khi đặt |
| `unit_price_vnd` | `bigint` | `not null check (unit_price_vnd >= 0)` | Đơn giá chụp khi đặt |
| `quantity` | `integer` | `not null check (quantity > 0)` | Số lượng |
| `line_total_vnd` | `bigint` | `not null check (line_total_vnd >= 0)` | Thành tiền dòng hàng |

Migration [0001](../../supabase/migrations/20261123000001_init_shopflow_vn.sql).

#### `order_status_history`

| Cột | Kiểu | Ràng buộc và mặc định | Ý nghĩa |
|---|---|---|---|
| `id` | `bigserial` | `primary key` | Định danh dòng |
| `order_id` | `bigint` | `not null references public.orders(id) on delete cascade` | Đơn hàng liên quan |
| `from_status` | `order_status` | NULL | Trạng thái trước, NULL ở bản ghi khởi tạo |
| `to_status` | `order_status` | `not null` | Trạng thái sau |
| `changed_by` | `uuid` | `references public.profiles(id) on delete set null` | Người thao tác, NULL cho xử lý hệ thống |
| `note` | `text` | NULL | Ghi chú nghiệp vụ |
| `created_at` | `timestamptz` | `not null default now()` | Thời điểm tạo |

Migration [0001](../../supabase/migrations/20261123000001_init_shopflow_vn.sql).

#### `reviews`

| Cột | Kiểu | Ràng buộc và mặc định | Ý nghĩa |
|---|---|---|---|
| `id` | `bigint` | `generated always as identity primary key` | Định danh dòng |
| `product_id` | `bigint` | `not null references public.products(id) on delete cascade` | Sản phẩm liên quan |
| `user_id` | `uuid` | `not null references public.profiles(id) on delete cascade` | Chủ sở hữu |
| `order_id` | `bigint` | `references public.orders(id) on delete restrict` | Đơn hàng liên quan |
| `rating` | `integer` | `not null check (rating between 1 and 5)` | Điểm đánh giá từ 1 đến 5 |
| `comment` | `text` | `not null` | Nội dung đánh giá |
| `created_at` | `timestamptz` | `not null default now()` | Thời điểm tạo |

Migration [0003](../../supabase/migrations/20261123000003_support_schema.sql).

#### `coupons`

| Cột | Kiểu | Ràng buộc và mặc định | Ý nghĩa |
|---|---|---|---|
| `code` | `text` | `primary key` | Mã khuyến mãi |
| `type` | `discount_type` | `not null` | Giảm theo phần trăm, số tiền cố định hoặc phí giao hàng |
| `percent_off` | `integer` | NULL | Phần trăm giảm |
| `amount_off_vnd` | `bigint` | NULL | Số tiền giảm cố định |
| `min_order_vnd` | `bigint` | `not null default 0 check (min_order_vnd >= 0)` | Giá trị tiền hàng tối thiểu |
| `max_discount_vnd` | `bigint` | `check (max_discount_vnd > 0)` | Trần giảm giá |
| `starts_at` | `timestamptz` | `not null default now()` | Bắt đầu hiệu lực |
| `ends_at` | `timestamptz` | `not null` | Kết thúc hiệu lực |
| `usage_limit` | `bigint` | `check (usage_limit > 0)` | Giới hạn lượt đã chốt cộng lượt giữ còn hạn khi xét RPC |
| `used_count` | `bigint` | `not null default 0 check (used_count >= 0)` | Số lượt đã chốt |
| `is_active` | `boolean` | `not null default true` | Cờ đang hiển thị hoặc hoạt động |

Migration [0001](../../supabase/migrations/20261123000001_init_shopflow_vn.sql), [0026](../../supabase/migrations/20261210000026_them_loai_freeship.sql), [0027](../../supabase/migrations/20261210000027_ma_freeship_moi_don.sql).

#### `wishlists`

| Cột | Kiểu | Ràng buộc và mặc định | Ý nghĩa |
|---|---|---|---|
| `user_id` | `uuid` | `not null references auth.users(id) on delete cascade`, thuộc `primary key (user_id, product_id)` | Chủ danh sách |
| `product_id` | `bigint` | `not null references public.products(id) on delete cascade`, thuộc `primary key (user_id, product_id)` | Sản phẩm được yêu thích |
| `created_at` | `timestamptz` | `not null default now()` | Thời điểm thêm |

Migration [0017](../../supabase/migrations/20261201000017_danh_sach_yeu_thich.sql).

### Thanh toán và đối soát

#### `payments`

| Cột | Kiểu | Ràng buộc và mặc định | Ý nghĩa |
|---|---|---|---|
| `id` | `bigserial` | `primary key` | Định danh dòng |
| `order_id` | `bigint` | `not null references public.orders(id) on delete cascade` | Đơn hàng liên quan |
| `gateway` | `payment_method` | `not null` | Cổng thanh toán, RPC hiện tạo VNPay |
| `txn_ref` | `text` | `not null unique` | Mã lần thử VNPay |
| `amount_vnd` | `bigint` | `not null check (amount_vnd > 0)` | Số tiền của lần thử |
| `status` | `payment_attempt_status` | `not null default 'pending'` | Trạng thái lần thử |
| `vnp_transaction_no` | `text` | NULL | Mã giao dịch tại VNPay |
| `response_code` | `text` | NULL | Mã phản hồi từ cổng |
| `transaction_status` | `text` | NULL | Trạng thái giao dịch do cổng báo |
| `bank_code` | `text` | NULL | Mã ngân hàng |
| `paid_at` | `timestamptz` | NULL | Thời điểm hệ thống ghi nhận thu tiền |
| `raw_response` | `jsonb` | NULL | Phản hồi dùng để đối soát |
| `created_at` | `timestamptz` | `not null default now()` | Thời điểm tạo |
| `querydr_not_found_at` | `timestamptz` | NULL | Dấu cho phép cấp lại URL một lần sau QUERYDR 91 hoặc nhánh không phản hồi |
| `gateway_risk_seen_at` | `timestamptz` | NULL | Thời điểm lưu dấu đã thấy trạng thái 01 hoặc 04 |

Migration [0001](../../supabase/migrations/20261123000001_init_shopflow_vn.sql), [0004](../../supabase/migrations/20261123000004_payment_reconciliation.sql), [0011](../../supabase/migrations/20261127000011_luu_tin_hieu_querydr.sql).

#### `payment_reconciliations`

| Cột | Kiểu | Ràng buộc và mặc định | Ý nghĩa |
|---|---|---|---|
| `id` | `bigserial` | `primary key` | Định danh dòng |
| `txn_ref` | `text` | `not null` | Mã tra cứu đối soát |
| `reason` | `text` | `not null check (reason in ('gateway_pending', 'reversed', 'ipn_failed', 'retry_requested'))` | Lý do xếp hàng đối soát |
| `response_code` | `text` | NULL | Mã phản hồi từ cổng |
| `transaction_status` | `text` | NULL | Trạng thái giao dịch do cổng báo |
| `raw_response` | `jsonb` | NULL | Phản hồi dùng để đối soát |
| `query_attempts` | `integer` | `not null default 0 check (query_attempts >= 0)` | Số lượt đã nhận để hỏi QUERYDR |
| `last_query_at` | `timestamptz` | NULL | Lần nhận việc gần nhất |
| `resolved_at` | `timestamptz` | NULL | Thời điểm kết luận, NULL nghĩa là còn mở |
| `resolution` | `text` | NULL | Kết luận xử lý |
| `created_at` | `timestamptz` | `not null default now()` | Thời điểm tạo |

Migration [0004](../../supabase/migrations/20261123000004_payment_reconciliation.sql).

## Ràng buộc, chỉ mục, enum và view

| Bảng | Ràng buộc |
|---|---|
| `product_variations` | `uq_variation_product` duy nhất trên `(id, product_id)`. |
| `cart_items`, `order_items` | Khóa ngoại tổ hợp `(variation_id, product_id)` tham chiếu `product_variations(id, product_id)`. Giỏ dùng `on delete cascade` (`fk_cart_variation`), dòng đơn dùng `on delete restrict` (`fk_item_variation`). `variation_id` có thể `NULL`. |
| `tab_categories`, `wishlists` | Khóa chính tổ hợp lần lượt là `(tab_id, category_id)` và `(user_id, product_id)`. |
| `reviews` | Ràng buộc `unique (product_id, user_id)`. |
| `coupons` | `check (ends_at > starts_at)` và `check (usage_limit is null or used_count <= usage_limit)`. `coupons_check1` yêu cầu `percent` có `percent_off` từ 1 đến 100 và `amount_off_vnd` là `NULL`, `fixed` có `amount_off_vnd > 0` và `percent_off` là `NULL`, `freeship` có cả hai cột là `NULL`. |
| `orders` | `orders_total_consistent` kiểm `total_vnd = subtotal_vnd::numeric + shipping_fee_vnd - discount_vnd`. `orders_vnpay_needs_amount` yêu cầu tổng VNPay dương. `orders_coupon_hold_consistent` yêu cầu có `coupon_hold_until` khi và chỉ khi có ít nhất một mã, và yêu cầu có mã nếu `coupon_redeemed = true`. `prepare_checkout` phân loại tối đa một mã giảm tiền hàng (`coupon_code`) và một mã freeship (`ship_coupon_code`). |
| `order_items` | `order_items_line_total` kiểm thành tiền bằng đơn giá nhân số lượng. `check (variation_id is null or product_id is not null)` đi cùng khóa ngoại tổ hợp. |

| Chỉ mục duy nhất | Điều kiện |
|---|---|
| `addresses_one_default_per_user` | Một địa chỉ mặc định mỗi người dùng khi `is_default` là true. |
| `payments_one_pending_per_order` | Một lần thử trên mỗi đơn khi `status = 'pending'`. |
| `payment_reconciliations_one_open` | Một việc mở cho mỗi `txn_ref` khi `resolved_at is null`. |
| `cart_items_unique_line` | Chỉ mục biểu thức trên `(user_id, product_id, coalesce(variation_id, -1))`, áp dụng cả khi dòng giỏ không có biến thể. |

| Enum | Giá trị |
|---|---|
| `user_role` | `customer`, `admin` |
| `discount_type` | `percent`, `fixed`, `freeship` |
| `order_status` | `pending_payment`, `confirmed`, `packing`, `shipping`, `delivered`, `completed`, `cancelled`, `paid_out_of_stock` |
| `payment_status_t` | `unpaid`, `paid`, `failed`, `refunded` |
| `payment_method` | `cod`, `vnpay` |
| `payment_attempt_status` | `pending`, `success`, `failed`, `cancelled`, `reversed` |

View `shipping_provinces` nhóm `shipping_areas` theo `province_code`, lấy `min(province_name)` và tính `can_ship` bằng `bool_or(f.province_code is not null)` khi `left join shipping_fees`. View bật `security_invoker = true` để áp quyền và RLS của người gọi trên các bảng nền ([20261123000003_support_schema.sql](../../supabase/migrations/20261123000003_support_schema.sql)).

## Quyết định thiết kế

- Tách `orders` và `payments`. Đơn giữ trạng thái giao hàng và tình trạng thu tiền, còn mỗi lần thử VNPay có `txn_ref`, số tiền và kết quả riêng để đơn thử thanh toán lại mà vẫn giữ lịch sử các lần trước.
- Lưu bản chụp giá và tên theo cột trong `order_items`. Đơn giữ nguyên tên sản phẩm, nhãn biến thể và đơn giá lúc đặt dù danh mục về sau thay đổi. Cột định kiểu rõ ràng cho phép kiểm thành tiền bằng `check` và dùng khóa ngoại sản phẩm, biến thể để cấp hoặc hoàn kho.
- Lưu tiền bằng `bigint` theo đơn vị đồng VND. Số nguyên tránh sai số làm tròn trong bảng; phép tính chiết khấu trung gian trong `prepare_checkout` dùng `numeric` trước khi ép về `bigint`, còn Edge Function nhân `100` khi tạo tham số `vnp_Amount` cho VNPay.
- Dùng `payment_reconciliations` cho hàng đợi đối soát. Lý do xếp hàng, số lượt hỏi và kết luận được lưu tách biệt để worker xử lý tiếp khi IPN chưa có kết quả cuối; chỉ mục duy nhất có điều kiện giới hạn tối đa một việc đang mở cho mỗi `txn_ref`.
- Ghi `order_status_history` cho mỗi bước chuyển trạng thái. Cột trạng thái trước, trạng thái sau, thời điểm và `changed_by` phục vụ tra cứu dòng thời gian đơn hàng (`changed_by` để `NULL` với tác vụ tự động như IPN hoặc cron).
- Giữ lượt mã giảm giá có thời hạn bằng `coupon_hold_until`. `prepare_checkout` cộng cả lượt đang giữ còn hạn khi đối chiếu `usage_limit` và áp chung một mốc hạn cho tối đa hai mã trên đơn. `redeem_order_coupon` chốt lượt khi đơn được xác nhận; `release_coupon_hold` nhả lượt khi hủy đơn và chỉ giảm `used_count` nếu lượt đó đã chốt.

## Bảo mật dữ liệu

Cả 21 bảng đều bật Row Level Security (RLS) trong migration. Truy cập qua PostgREST cần đồng thời quyền `grant` và policy thỏa điều kiện. Ở tầng ứng dụng, `RoleGate` trong [admin_shell.dart](../../lib/features/admin/admin_shell.dart) phân luồng giao diện khách hoặc quản trị theo `profiles.role`; ở tầng cơ sở dữ liệu, các policy và RPC quản trị kiểm lại vai trò qua `is_admin()` hoặc truy vấn trực tiếp bảng `profiles`. Migration `0032` thêm `orders` và `order_status_history` vào publication `supabase_realtime`. Sự kiện Realtime cũng đi qua RLS nên khách chỉ nhận thay đổi của đơn mình; app vẫn giữ đọc lại và polling qua PostgREST làm đường dự phòng.

| Bảng | Policy | Phạm vi bảo vệ |
|---|---|---|
| `profiles` | `p_self`, `p_self_upd` | Khách đọc hồ sơ của mình, admin đọc mọi hồ sơ. Người dùng chỉ được `update` ba cột `full_name`, `phone`, `avatar_url` của chính mình; trigger `trg_guard_profile_role` chặn sửa cột `role` qua các role API. |
| `addresses` | `a_own` | Chủ địa chỉ được đọc, thêm, sửa và xóa. Quyền `grant` giới hạn cột khi thêm hoặc sửa (không cho gán `is_default` trực tiếp); đổi mặc định đi qua `set_default_address`. |
| `cart_items` | `c_own` | Chủ giỏ được đọc, thêm, sửa và xóa. Quyền `grant` giới hạn cột khi thêm hoặc sửa, gồm quyền sửa cột `selected` từ migration `0024`. |
| `orders` | `o_read` | Chỉ cấp `select` cho chủ đơn hoặc admin; không cấp ghi trực tiếp cho client. |
| `order_items` | `oi_read` | Chỉ cấp `select` theo chủ đơn hoặc admin. |
| `payments` | `pay_read` | Chỉ cấp `select` theo chủ đơn hoặc admin. |
| `order_status_history` | `osh_read` | Chỉ cấp `select` theo chủ đơn hoặc admin. |
| `brands` | `brand_read` | Cho phép `select` công khai (`anon`, `authenticated`). |
| `categories` | `cat_read` | Cho phép `select` công khai. |
| `products` | `prod_read`, `prod_admin_read` | Khách chỉ đọc sản phẩm có `is_active = true`; admin đọc được cả sản phẩm ẩn. |
| `product_variations` | `var_read` | Cho phép `select` nếu sản phẩm cha đọc được qua RLS. |
| `coupons` | `coup_admin` | Chỉ admin đọc trực tiếp bảng; khách áp mã qua RPC checkout, còn admin tạo, sửa, bật hoặc tắt mã qua các RPC ở migration `0031`. |
| `shipping_fees` | `ship_read` | Cho phép `select` công khai. |
| `shipping_areas` | `ship_area_read` | Cho phép `select` công khai. |
| `app_config` | `app_config_read`, `app_config_admin` | Đọc công khai; admin được thêm, sửa và xóa. |
| `banners` | `banners_read`, `banners_admin` | Đọc công khai các banner `is_active = true`; admin được đọc tất cả, thêm, sửa và xóa. |
| `tab_config` | `tab_config_read`, `tab_config_admin` | Đọc công khai các tab `is_active = true`; admin được đọc tất cả, thêm, sửa và xóa. |
| `tab_categories` | `tab_categories_read`, `tab_categories_admin` | Đọc công khai khi tab cha có `is_active = true`; admin được đọc tất cả, thêm, sửa và xóa. |
| `reviews` | `reviews_read`, `reviews_admin` | Khách đọc đánh giá của sản phẩm đang hoạt động (quyền `grant select` chỉ mở 5 cột `id`, `product_id`, `rating`, `comment`, `created_at`) và gửi đánh giá qua `submit_product_review`. Admin có policy quản trị trên bảng. |
| `wishlists` | `wishlists_select_own`, `wishlists_insert_own`, `wishlists_delete_own` | Chủ danh sách được đọc, thêm và xóa dòng của mình. |
| `payment_reconciliations` | Không mở policy cho `anon` / `authenticated` | Chặn truy cập từ client; chỉ các RPC backend và `service_role` thao tác. |

Schema `public` có tổng cộng 43 hàm, được thu hồi quyền `execute` mặc định của `public` rồi cấp lại theo đúng nhóm gọi:

| Nhóm hàm | Danh sách hàm và phạm vi |
|---|---|
| Client `authenticated` (9 hàm `security definer`) | `quote_checkout`, `place_order`, `customer_cancel_order`, `save_shipping_address`, `delete_shipping_address`, `set_default_address`, `has_product_review`, `submit_product_review`, `is_admin`. Các hàm lấy danh tính từ `auth.uid()` và tự kiểm chủ sở hữu dữ liệu hoặc điều kiện mua hàng. |
| Quản trị trên phiên `authenticated` (9 hàm `security definer`) | `confirm_cod_order`, `advance_order_status`, `resolve_paid_out_of_stock`, `admin_list_accounts`, `admin_list_coupons`, `admin_upsert_coupon`, `admin_set_coupon_active`, `admin_review_queue`, `admin_resolve_review`. Mỗi hàm tự kiểm quyền admin (`is_admin()` hoặc kiểm `profiles.role = 'admin'`) trước khi đọc hoặc ghi. |
| Backend `service_role` (16 hàm) | 15 RPC `security definer` gồm `create_payment_attempt`, `confirm_payment`, `cancel_expired_orders`, `enqueue_reconciliation`, `enqueue_retry_for_order`, `claim_reconciliations`, `claim_order_reconciliation`, `resolve_reconciliation`, `sweep_stale_payments`, `flag_exhausted_reconciliations`, `record_querydr_pending`, `mark_querydr_not_found`, `mark_querydr_unreachable`, `set_profile_role`, `set_profile_role_by_email`, cùng hàm chuẩn hóa chuỗi `vn_normalize` (cũng được gọi bởi trigger tìm kiếm). Job `pg_cron` hủy đơn gọi trực tiếp `cancel_expired_orders()` trong PostgreSQL. |
| Hàm nội bộ và hàm trigger (9 hàm) | 4 hàm nghiệp vụ nội bộ không cấp `execute` cho API gồm `prepare_checkout`, `release_coupon_hold` (`security definer`) và `adjust_order_stock`, `redeem_order_coupon` (chạy theo quyền của RPC gọi chúng); cùng 5 hàm trigger gồm `provision_profile`, `refresh_product_rating` (`security definer`) và `trg_guard_profile_role`, `trg_products_search`, `preserve_gateway_risk`. |

Xem luồng ghi dữ liệu ở [Thanh toán](THANH_TOAN.md) và các thao tác trên app ở [Use case](USE_CASE.md).

## Các migration

| Migration | Thay đổi |
|---|---|
| [0001](../../supabase/migrations/20261123000001_init_shopflow_vn.sql) | Khởi tạo 14 bảng, enum, RPC, RLS, ACL và trigger tìm kiếm |
| [0002](../../supabase/migrations/20261123000002_drop_payhere.sql) | Xóa `payment_credentials` nếu tồn tại |
| [0003](../../supabase/migrations/20261123000003_support_schema.sql) | Thêm 5 bảng cấu hình và đánh giá, hai cột tổng hợp điểm, view vùng giao hàng và trigger tạo hồ sơ. `place_order` gọi `prepare_checkout` và có thêm RPC `quote_checkout`. |
| [0004](../../supabase/migrations/20261123000004_payment_reconciliation.sql) | Thêm `payment_reconciliations`, trạng thái `reversed`, cột `querydr_not_found_at`, các RPC đối soát, cập nhật `confirm_payment` và đổi `create_payment_attempt` trả thêm `created_at` |
| [0005](../../supabase/migrations/20261124000005_fix_retry_enqueue.sql) | Thêm `enqueue_retry_for_order` để xếp việc thử lại ở giao dịch riêng, tách khỏi `create_payment_attempt` |
| [0006](../../supabase/migrations/20261124000006_fix_unlock_guard.sql) | Siết mở khóa mã `91`, không xếp lại việc vừa mở khóa |
| [0007](../../supabase/migrations/20261126000007_seed_demo_data.sql) | Seed 12 SKU, biến thể và vùng/phí demo, không tạo tài khoản hay giao dịch |
| [0008](../../supabase/migrations/20261126000008_anh_san_pham.sql) | Tạo bucket `product-images` trong Storage, cập nhật ảnh/tên/mô tả và policy đọc ảnh |
| [0009](../../supabase/migrations/20261126000009_danh_muc_trang_chu.sql) | Seed tab, liên kết tab với danh mục, banner và ảnh danh mục |
| [0010](../../supabase/migrations/20261127000010_lich_huy_don_het_han.sql) | Lịch `pg_cron` hủy đơn quá hạn mỗi phút |
| [0011](../../supabase/migrations/20261127000011_luu_tin_hieu_querydr.sql) | Thêm cột `gateway_risk_seen_at`, trigger `payments_preserve_gateway_risk`, hàm `record_querydr_pending` và cập nhật `mark_querydr_not_found` |
| [0012](../../supabase/migrations/20261127000012_doi_soat_khi_thu_lai.sql) | Thêm `claim_order_reconciliation` phục vụ đối soát khi thử lại |
| [0013](../../supabase/migrations/20261127000013_anh_bo_sung.sql) | Cập nhật dữ liệu ảnh trong `products.images` |
| [0014](../../supabase/migrations/20261129000014_cap_thu_quyen_admin.sql) | Thêm `set_profile_role_by_email` cấp/thu quyền admin, chỉ `service_role` hoặc chủ dự án gọi được |
| [0015](../../supabase/migrations/20261130000015_seed_don_vi_hanh_chinh_that.sql) | Chuyển địa chỉ `DEMO-*` và thay 3 vùng demo bằng 34 tỉnh/thành cùng 3.321 phường/xã thật (mô hình hai cấp, huyện để rỗng) |
| [0016](../../supabase/migrations/20261130000016_don_cum_cron.sql) | Gộp lịch hủy đơn, chuẩn hóa lịch đối soát 5 phút và đọc `reconcile_secret` từ Vault khi chạy |
| [0017](../../supabase/migrations/20261201000017_danh_sach_yeu_thich.sql) | Thêm bảng `wishlists` (danh sách yêu thích), bảng thứ 21 |
| [0018](../../supabase/migrations/20261208000018_chon_lai_anh_san_pham.sql) | Cập nhật ảnh cho 12 SKU demo |
| [0019](../../supabase/migrations/20261208000019_doi_sang_nuoc_hoa_mykonos.sql) | Thêm thương hiệu và 18 sản phẩm Mykonos, đổi tên 3 danh mục, cập nhật banner và ẩn các SKU `DEMO-*` |
| [0020](../../supabase/migrations/20261208000020_bien_the_dung_tich.sql) | Thêm biến thể `50ml` và `100ml`, bật `requires_variation` cho California Blue, California Signature, Enchanted và Aphrodite |
| [0021](../../supabase/migrations/20261208000021_admin_xem_tai_khoan.sql) | Thêm `admin_list_accounts` để admin xem email, họ tên, SĐT, vai trò, ngày tạo, xác nhận email và lần đăng nhập gần nhất |
| [0022](../../supabase/migrations/20261210000022_khach_huy_don.sql) | Thêm `customer_cancel_order` cho khách tự hủy đơn chưa thu tiền theo điều kiện |
| [0023](../../supabase/migrations/20261210000023_them_anh_va_ma_giam_gia.sql) | Nối 41 ảnh Mykonos vào `products.images` (18 SKU, mỗi sản phẩm từ 3 ảnh trở lên) và thêm 2 mã mẫu `MYKONOS10`, `GIAM50K` |
| [0024](../../supabase/migrations/20261210000024_gio_hang_chon_mon.sql) | Thêm `cart_items.selected`, cập nhật `prepare_checkout` chỉ đưa các món đã tích vào đơn |
| [0025](../../supabase/migrations/20261210000025_not_huong_nuoc_hoa.sql) | Thêm cột `products.scent`, nạp thông tin mùi hương và nối nốt hương vào `description` cho 18 sản phẩm Mykonos |
| [0026](../../supabase/migrations/20261210000026_them_loai_freeship.sql) | Thêm giá trị `freeship` vào enum `discount_type` |
| [0027](../../supabase/migrations/20261210000027_ma_freeship_moi_don.sql) | Mở rộng `coupons_check1` và `prepare_checkout` cho loại `freeship` (có trần `max_discount_vnd`), thêm mã mẫu `FREESHIP`, `GIAM20K`, `CHAOBAN5`, `MYKONOS15` |
| [0028](../../supabase/migrations/20261210000028_mo_ta_mui_huong_chi_tiet.sql) | Bổ sung diễn biến mùi hương, đối tượng phù hợp và cách xịt vào `products.scent` |
| [0029](../../supabase/migrations/20261211000029_hai_ma_va_thanh_toan_lai.sql) | Thêm `orders.ship_coupon_code`, hỗ trợ 2 mã mỗi đơn ở các RPC checkout/chốt/nhả mã, thêm `mark_querydr_unreachable` |
| [0030](../../supabase/migrations/20261211000030_sua_sau_review.sql) | Gắn cờ tra soát nếu cùng `txn_ref` thu lần hai, thống nhất thứ tự khóa mã, bổ sung chỉ mục giữ lượt và giới hạn 3 lần mở khóa do QUERYDR không phản hồi |
| [0031](../../supabase/migrations/20261211000031_admin_ma_giam_gia_va_tra_soat.sql) | Thêm các RPC quản trị `admin_list_coupons`, `admin_upsert_coupon`, `admin_set_coupon_active`, `admin_review_queue`, `admin_resolve_review` |
| [0032](../../supabase/migrations/20261212000032_bat_realtime_don_hang.sql) | Thêm `orders` và `order_status_history` vào publication `supabase_realtime` để app nhận trạng thái đơn tức thời |
