# ERD và lược đồ quan hệ của ShopFlow VN

Lược đồ dựa trên các migration 0001–0023 trong `supabase/migrations/`. Theo `information_schema` và `pg_class.relrowsecurity` ngày 08/12/2026, schema `public` trên production có 21 bảng nghiệp vụ và cấu hình, tổng cộng 167 cột. Cả 21 bảng bật RLS. Schema này còn có view `shipping_provinces`. Các ràng buộc bên dưới lấy từ mã SQL.

Từ migration 0019, dữ liệu demo có 18 sản phẩm của thương hiệu `Mykonos`, chia thành ba danh mục Nước hoa nam, Nước hoa nữ và Nước hoa unisex. Migration 0020 thêm hai dung tích 50ml và 100ml cho bốn sản phẩm bắt buộc chọn biến thể, tổng cộng tám dòng `product_variations`. 12 sản phẩm `DEMO-*` từ 0007 còn được `order_items` cũ tham chiếu. Theo quy ước C-18, các sản phẩm này được ẩn bằng `is_active = false` và giữ lại trong bảng. `auth.users`, `storage.objects`, `storage.buckets` và các bảng của `cron` nằm ở schema khác.

## Các migration

| Migration | Thay đổi |
|---|---|
| [0001](../../supabase/migrations/20261123000001_init_shopflow_vn.sql) | Khởi tạo 14 bảng, enum, RPC, RLS, ACL và trigger tìm kiếm |
| [0002](../../supabase/migrations/20261123000002_drop_payhere.sql) | Bỏ bảng payment_credentials cũ nếu tồn tại; không lưu khóa cổng trong public |
| [0003](../../supabase/migrations/20261123000003_support_schema.sql) | Thêm 5 bảng cấu hình/đánh giá, rating_avg/rating_count, view vùng giao hàng; provision_profile; thay place_order bằng wrapper prepare_checkout và thêm quote_checkout |
| [0004](../../supabase/migrations/20261123000004_payment_reconciliation.sql) | Thêm payment_reconciliations, trạng thái reversed, querydr_not_found_at; thay confirm_payment và create_payment_attempt |
| [0005](../../supabase/migrations/20261124000005_fix_retry_enqueue.sql) | Sửa tạo hàng đợi thử lại bằng giao dịch riêng, trả created_at của lần thử |
| [0006](../../supabase/migrations/20261124000006_fix_unlock_guard.sql) | Siết mở khóa 91, không xếp lại việc đã mở khóa |
| [0007](../../supabase/migrations/20261126000007_seed_demo_data.sql) | Seed 12 SKU, biến thể và vùng/phí demo; không tạo tài khoản hay giao dịch |
| [0008](../../supabase/migrations/20261126000008_anh_san_pham.sql) | Ảnh sản phẩm trong Storage; cập nhật ảnh/tên/mô tả và policy đọc ảnh |
| [0009](../../supabase/migrations/20261126000009_danh_muc_trang_chu.sql) | Seed tab, liên kết tab–danh mục, banner và ảnh danh mục |
| [0010](../../supabase/migrations/20261127000010_lich_huy_don_het_han.sql) | Lịch pg_cron hủy đơn mỗi phút |
| [0011](../../supabase/migrations/20261127000011_luu_tin_hieu_querydr.sql) | Thêm `gateway_risk_seen_at`, trigger giữ dấu hiệu từ cổng thanh toán và hai hàm `record_querydr_pending`, `mark_querydr_not_found` |
| [0012](../../supabase/migrations/20261127000012_doi_soat_khi_thu_lai.sql) | Thêm claim_order_reconciliation phục vụ đối soát khi thử lại |
| [0013](../../supabase/migrations/20261127000013_anh_bo_sung.sql) | Bổ sung mảng ảnh products.images, giữ thumbnail_url |
| [0014](../../supabase/migrations/20261129000014_cap_thu_quyen_admin.sql) | Hàm `set_profile_role_by_email` cấp/thu quyền admin; chỉ service_role/chủ dự án gọi được, không đổi bảng |
| [0015](../../supabase/migrations/20261130000015_seed_don_vi_hanh_chinh_that.sql) | Thay 3 vùng DEMO bằng 34 tỉnh/thành và 3321 phường/xã thật (mô hình hai cấp, huyện để rỗng) |
| [0016](../../supabase/migrations/20261130000016_don_cum_cron.sql) | Dọn lịch pg_cron: bỏ job trùng, đưa lịch đối soát vào migration, bỏ secret dạng chữ thường khỏi `cron.job.command` |
| [0017](../../supabase/migrations/20261201000017_danh_sach_yeu_thich.sql) | Thêm `wishlists` (danh sách yêu thích), bảng thứ 21 |
| [0018](../../supabase/migrations/20261208000018_chon_lai_anh_san_pham.sql) | Chọn lại ảnh 12 sản phẩm demo cũ; chỉ dữ liệu, không đổi schema |
| [0019](../../supabase/migrations/20261208000019_doi_sang_nuoc_hoa_mykonos.sql) | Chuyển dữ liệu demo sang nước hoa Mykonos: đổi tên 3 danh mục, thêm thương hiệu và 18 sản phẩm, ẩn sản phẩm cũ, đổi banner; chỉ dữ liệu |
| [0020](../../supabase/migrations/20261208000020_bien_the_dung_tich.sql) | Biến thể dung tích 50ml/100ml cho 4 dòng (California Blue, California Signature, Enchanted, Aphrodite), bật `requires_variation`; giá 100ml là giá demo; chỉ dữ liệu |
| [0021](../../supabase/migrations/20261208000021_admin_xem_tai_khoan.sql) | RPC `admin_list_accounts` (SECURITY DEFINER, kiểm `is_admin()`): admin xem email, ngày đăng ký, xác nhận email, vai trò; không đổi schema |
| [0022](../../supabase/migrations/20261210000022_khach_huy_don.sql) | RPC `customer_cancel_order`: khách tự huỷ đơn chưa thu tiền; không đổi schema |
| [0023](../../supabase/migrations/20261210000023_them_anh_va_ma_giam_gia.sql) | Thêm 41 ảnh Mykonos vào `products.images` (18 SKU, mỗi dòng ≥ 3 ảnh) và 2 coupon demo `MYKONOS10`, `GIAM50K`; chỉ dữ liệu |
| [0024](../../supabase/migrations/20261210000024_gio_hang_chon_mon.sql) | Thêm `cart_items.selected`; `prepare_checkout` chỉ đưa các món đã tích vào đơn |
| [0025](../../supabase/migrations/20261210000025_not_huong_nuoc_hoa.sql) | Thêm thông tin mùi hương `products.scent` cho 18 sản phẩm Mykonos |
| [0026](../../supabase/migrations/20261210000026_them_loai_freeship.sql) | Thêm giá trị `freeship` vào enum `discount_type` |
| [0027](../../supabase/migrations/20261210000027_ma_freeship_moi_don.sql) | Mã freeship giảm đúng phí ship (có trần `max_discount_vnd`); thêm các mã demo `FREESHIP`, `GIAM20K`, `CHAOBAN5`, `MYKONOS15` |
| [0028](../../supabase/migrations/20261210000028_mo_ta_mui_huong_chi_tiet.sql) | Mô tả mùi hương chi tiết cho sản phẩm; chỉ dữ liệu |
| [0029](../../supabase/migrations/20261211000029_hai_ma_va_thanh_toan_lai.sql) | Thêm `orders.ship_coupon_code`: mỗi đơn tối đa 1 mã freeship và 1 mã giảm giá sản phẩm; `quote_checkout`/`place_order`/`prepare_checkout` nhận thêm `p_ship_coupon_code`; hàm `mark_querydr_unreachable` cho thanh toán lại khi QUERYDR không phản hồi |
| [0030](../../supabase/migrations/20261211000030_sua_sau_review.sql) | `confirm_payment` gắn cờ hoàn tiền khi cùng `txn_ref` thu lần hai với mã giao dịch VNPay khác; sửa thứ tự khoá khi trả/nhả hai mã; tối đa 3 lần mở khoá thanh toán lại cho một `txn_ref` |
| [0031](../../supabase/migrations/20261211000031_admin_ma_giam_gia_va_tra_soat.sql) | RPC quản trị `admin_list_coupons`, `admin_upsert_coupon`, `admin_set_coupon_active`, `admin_review_queue`, `admin_resolve_review`; không đổi schema |

## Sơ đồ ERD

Sơ đồ chia thành bốn nhóm. Một bảng có thể xuất hiện ở nhiều nhóm, còn danh sách cột đầy đủ nằm ở nhóm của bảng đó. `||` là đúng một, `|o` là không hoặc một, `o{` là không hoặc nhiều. PK, FK và UK lần lượt là khóa chính, khóa ngoại và khóa duy nhất. Các điều kiện NOT NULL và CHECK nằm trong phần lược đồ. Riêng quan hệ giữa hồ sơ và danh sách yêu thích được biểu diễn qua định danh người dùng chung với `auth.users`.

### Người dùng, địa chỉ và vùng giao hàng

```mermaid
erDiagram
    profiles {
        uuid id PK, FK
        text full_name
        text phone
        text avatar_url
        user_role role
        timestamptz created_at
    }
    addresses {
        bigserial id PK
        uuid user_id FK
        text receiver_name
        text phone
        text province_code
        text province_name
        text district_code
        text district_name
        text ward_code
        text ward_name
        text street
        boolean is_default
        timestamptz created_at
    }
    shipping_areas {
        text ward_code PK
        text ward_name
        text district_code
        text district_name
        text province_code
        text province_name
    }
    shipping_fees {
        text province_code PK
        text province_name
        bigint fee_vnd
    }
    profiles ||--o{ addresses : "user_id"
```

### Danh mục, sản phẩm và cấu hình giao diện

```mermaid
erDiagram
    brands {
        bigserial id PK
        text name UK
        text logo_url
    }
    categories {
        bigserial id PK
        text name
        bigint parent_id FK
        text image_url
    }
    products {
        bigserial id PK
        text sku UK
        text title
        text description
        bigint brand_id FK
        bigint category_id FK
        bigint price_vnd
        bigint sale_price_vnd
        integer stock
        text thumbnail_url
        jsonb images
        boolean is_active
        boolean requires_variation
        timestamptz created_at
        text search_text
        numeric rating_avg "numeric(2,1)"
        bigint rating_count
    }
    product_variations {
        bigserial id PK
        bigint product_id FK
        text label
        jsonb attributes
        bigint price_vnd
        integer stock
    }
    app_config {
        text title PK
        text value
    }
    banners {
        bigint id PK
        text image_url
        text target_screen
        text position
        boolean is_active
        integer sort_order
        timestamptz created_at
    }
    tab_config {
        bigint id PK
        text title
        text tab_location
        boolean is_active
        boolean is_icon
        integer sort_order
    }
    tab_categories {
        bigint tab_id PK, FK
        bigint category_id PK, FK
        integer sort_order
    }
    categories |o--o{ categories : "parent_id"
    brands |o--o{ products : "brand_id"
    categories |o--o{ products : "category_id"
    products ||--o{ product_variations : "product_id"
    tab_config ||--o{ tab_categories : "tab_id"
    categories ||--o{ tab_categories : "category_id"
```

### Giỏ hàng, đơn hàng và đánh giá

```mermaid
erDiagram
    cart_items {
        bigserial id PK
        uuid user_id FK
        bigint product_id FK
        bigint variation_id FK
        integer quantity
        timestamptz added_at
    }
    coupons {
        text code PK
        discount_type type
        integer percent_off
        bigint amount_off_vnd
        bigint min_order_vnd
        bigint max_discount_vnd
        timestamptz starts_at
        timestamptz ends_at
        bigint usage_limit
        bigint used_count
        boolean is_active
    }
    orders {
        bigserial id PK
        text order_code UK
        uuid user_id FK
        order_status status
        payment_status_t payment_status
        payment_method method
        bigint subtotal_vnd
        bigint shipping_fee_vnd
        bigint discount_vnd
        bigint total_vnd
        text coupon_code FK
        text ship_coupon_code FK
        timestamptz coupon_hold_until
        boolean coupon_redeemed
        boolean coupon_released
        jsonb shipping_address
        text note
        boolean requires_manual_review
        text manual_review_reason
        boolean stock_allocated
        timestamptz expires_at
        timestamptz created_at
        timestamptz updated_at
    }
    order_items {
        bigserial id PK
        bigint order_id FK
        bigint product_id FK
        bigint variation_id FK
        text product_name
        text variation_label
        bigint unit_price_vnd
        integer quantity
        bigint line_total_vnd
    }
    order_status_history {
        bigserial id PK
        bigint order_id FK
        order_status from_status
        order_status to_status
        uuid changed_by FK
        text note
        timestamptz created_at
    }
    reviews {
        bigint id PK
        bigint product_id FK
        uuid user_id FK
        bigint order_id FK
        integer rating
        text comment
        timestamptz created_at
    }
    wishlists {
        uuid user_id PK,FK
        bigint product_id PK,FK
        timestamptz created_at
    }
    profiles ||--o{ wishlists : "user_id = auth.users.id (FK that tro auth.users)"
    products ||--o{ wishlists : "product_id"
    profiles ||--o{ cart_items : "user_id"
    products ||--o{ cart_items : "product_id"
    product_variations |o--o{ cart_items : "variation_id va product_id"
    profiles ||--o{ orders : "user_id"
    coupons |o--o{ orders : "coupon_code"
    coupons |o--o{ orders : "ship_coupon_code"
    orders ||--o{ order_items : "order_id"
    products ||--o{ order_items : "product_id"
    product_variations |o--o{ order_items : "variation_id va product_id"
    orders ||--o{ order_status_history : "order_id"
    profiles |o--o{ order_status_history : "changed_by"
    products ||--o{ reviews : "product_id"
    profiles ||--o{ reviews : "user_id"
    orders |o--o{ reviews : "order_id"
```

### Thanh toán và đối soát

```mermaid
erDiagram
    payments {
        bigserial id PK
        bigint order_id FK
        payment_method gateway
        text txn_ref UK
        bigint amount_vnd
        payment_attempt_status status
        text vnp_transaction_no
        text response_code
        text transaction_status
        text bank_code
        timestamptz paid_at
        jsonb raw_response
        timestamptz created_at
        timestamptz querydr_not_found_at
        timestamptz gateway_risk_seen_at
    }
    payment_reconciliations {
        bigserial id PK
        text txn_ref
        text reason
        text response_code
        text transaction_status
        jsonb raw_response
        integer query_attempts
        timestamptz last_query_at
        timestamptz resolved_at
        text resolution
        timestamptz created_at
    }
    orders ||--o{ payments : "order_id"
```

`profiles.id` là khóa ngoại tới `auth.users.id` với CASCADE. Mỗi hồ sơ thuộc một tài khoản và mỗi tài khoản có tối đa một hồ sơ. Trigger `provision_profile` tạo hồ sơ khi đăng ký. `payment_reconciliations.txn_ref` tham chiếu `payments.txn_ref` theo quy ước của ứng dụng. Hai bảng này không có khóa ngoại cho `txn_ref`, nên cơ sở dữ liệu có thể giữ dòng đối soát chưa có lần thử tương ứng. RPC dùng `shipping_areas` để tra và chuẩn hóa mã vùng trong `addresses` và `shipping_fees`. Các mã này không có khóa ngoại.

Các quan hệ nhiều-nhiều gồm tab với danh mục qua `tab_categories`, người dùng với sản phẩm qua `cart_items` (có phân biệt biến thể) và `reviews`, đơn hàng với sản phẩm qua `order_items`. Một sản phẩm thuộc tối đa một danh mục qua `category_id`.

## Lược đồ quan hệ

Tiền được lưu bằng số nguyên theo đồng VND. `bigserial` và kiểu identity ở đây đều là bigint tự sinh. Cột không có NOT NULL hoặc khóa chính có thể nhận NULL.

### public.profiles

Tạo trong [20261123000001_init_shopflow_vn.sql](../../supabase/migrations/20261123000001_init_shopflow_vn.sql).

| Cột | Kiểu | Ràng buộc / mặc định | Ý nghĩa |
|---|---|---|---|
| `id` | `uuid` | `primary key references auth.users(id) on delete cascade` | Định danh dòng |
| `full_name` | `text` | Cho phép NULL; không có mặc định | Họ tên |
| `phone` | `text` | Cho phép NULL; không có mặc định | Số điện thoại |
| `avatar_url` | `text` | Cho phép NULL; không có mặc định | Đường dẫn ảnh đại diện |
| `role` | `user_role` | `not null default 'customer'` | Vai trò khách hoặc quản trị |
| `created_at` | `timestamptz` | `not null default now()` | Thời điểm tạo |

### public.shipping_areas

Tạo trong [20261123000001_init_shopflow_vn.sql](../../supabase/migrations/20261123000001_init_shopflow_vn.sql).

| Cột | Kiểu | Ràng buộc / mặc định | Ý nghĩa |
|---|---|---|---|
| `ward_code` | `text` | `primary key` | Mã phường/xã |
| `ward_name` | `text` | `not null` | Tên phường/xã |
| `district_code` | `text` | `not null` | Mã huyện; có thể là chuỗi rỗng với vùng hai cấp |
| `district_name` | `text` | `not null` | Tên huyện; có thể rỗng |
| `province_code` | `text` | `not null` | Mã tỉnh/thành |
| `province_name` | `text` | `not null` | Tên tỉnh/thành |

### public.addresses

Tạo trong [20261123000001_init_shopflow_vn.sql](../../supabase/migrations/20261123000001_init_shopflow_vn.sql).

| Cột | Kiểu | Ràng buộc / mặc định | Ý nghĩa |
|---|---|---|---|
| `id` | `bigserial` | `primary key` | Định danh dòng |
| `user_id` | `uuid` | `not null references public.profiles(id) on delete cascade` | Chủ sở hữu |
| `receiver_name` | `text` | `not null` | Tên người nhận |
| `phone` | `text` | `not null` | Số điện thoại |
| `province_code` | `text` | `not null` | Mã tỉnh/thành |
| `province_name` | `text` | `not null` | Tên tỉnh/thành |
| `district_code` | `text` | `not null` | Mã huyện; có thể là chuỗi rỗng với vùng hai cấp |
| `district_name` | `text` | `not null` | Tên huyện; có thể rỗng |
| `ward_code` | `text` | `not null` | Mã phường/xã |
| `ward_name` | `text` | `not null` | Tên phường/xã |
| `street` | `text` | `not null` | Số nhà và đường |
| `is_default` | `boolean` | `not null default false` | Địa chỉ mặc định |
| `created_at` | `timestamptz` | `not null default now()` | Thời điểm tạo |

### public.brands

Tạo trong [20261123000001_init_shopflow_vn.sql](../../supabase/migrations/20261123000001_init_shopflow_vn.sql).

| Cột | Kiểu | Ràng buộc / mặc định | Ý nghĩa |
|---|---|---|---|
| `id` | `bigserial` | `primary key` | Định danh dòng |
| `name` | `text` | `not null unique` | Tên hiển thị |
| `logo_url` | `text` | Cho phép NULL; không có mặc định | Đường dẫn logo |

### public.categories

Tạo trong [20261123000001_init_shopflow_vn.sql](../../supabase/migrations/20261123000001_init_shopflow_vn.sql).

| Cột | Kiểu | Ràng buộc / mặc định | Ý nghĩa |
|---|---|---|---|
| `id` | `bigserial` | `primary key` | Định danh dòng |
| `name` | `text` | `not null` | Tên hiển thị |
| `parent_id` | `bigint` | `references public.categories(id) on delete set null` | Danh mục cha; NULL là danh mục gốc |
| `image_url` | `text` | Cho phép NULL; không có mặc định | Đường dẫn ảnh |

### public.products

Tạo trong [20261123000001_init_shopflow_vn.sql](../../supabase/migrations/20261123000001_init_shopflow_vn.sql).

| Cột | Kiểu | Ràng buộc / mặc định | Ý nghĩa |
|---|---|---|---|
| `id` | `bigserial` | `primary key` | Định danh dòng |
| `sku` | `text` | `unique` | Mã hàng |
| `title` | `text` | `not null` | Tiêu đề hoặc tên cấu hình |
| `description` | `text` | Cho phép NULL; không có mặc định | Mô tả sản phẩm |
| `brand_id` | `bigint` | `references public.brands(id) on delete set null` | Thương hiệu |
| `category_id` | `bigint` | `references public.categories(id) on delete set null` | Danh mục |
| `price_vnd` | `bigint` | `not null check (price_vnd >= 0)` | Giá niêm yết hoặc giá biến thể, đồng VND |
| `sale_price_vnd` | `bigint` | `check (sale_price_vnd >= 0)` | Giá khuyến mãi, đồng VND |
| `stock` | `integer` | `not null default 0 check (stock >= 0)` | Tồn kho |
| `thumbnail_url` | `text` | Cho phép NULL; không có mặc định | Ảnh đại diện sản phẩm |
| `images` | `jsonb` | `not null default '[]'::jsonb` | Mảng đường dẫn ảnh |
| `is_active` | `boolean` | `not null default true` | Cờ đang hiển thị hoặc hoạt động |
| `requires_variation` | `boolean` | `not null default false` | Bắt buộc chọn biến thể |
| `created_at` | `timestamptz` | `not null default now()` | Thời điểm tạo |
| `search_text` | `text` | `not null default ''` | Văn bản bỏ dấu do trigger cập nhật |
| `rating_avg` | `numeric(2,1)` | `not null default 0` | Điểm đánh giá trung bình do trigger tổng hợp |
| `rating_count` | `bigint` | `not null default 0` | Số đánh giá do trigger tổng hợp |

### public.product_variations

Tạo trong [20261123000001_init_shopflow_vn.sql](../../supabase/migrations/20261123000001_init_shopflow_vn.sql).

| Cột | Kiểu | Ràng buộc / mặc định | Ý nghĩa |
|---|---|---|---|
| `id` | `bigserial` | `primary key` | Định danh dòng |
| `product_id` | `bigint` | `not null references public.products(id) on delete cascade` | Sản phẩm liên quan |
| `label` | `text` | `not null` | Nhãn biến thể |
| `attributes` | `jsonb` | `not null default '{}'::jsonb` | Thuộc tính biến thể dạng JSON |
| `price_vnd` | `bigint` | `not null check (price_vnd >= 0)` | Giá niêm yết hoặc giá biến thể, đồng VND |
| `stock` | `integer` | `not null default 0 check (stock >= 0)` | Tồn kho |

Ràng buộc cấp bảng

- `constraint uq_variation_product unique (id, product_id)`

### public.cart_items

Tạo trong [20261123000001_init_shopflow_vn.sql](../../supabase/migrations/20261123000001_init_shopflow_vn.sql).

| Cột | Kiểu | Ràng buộc / mặc định | Ý nghĩa |
|---|---|---|---|
| `id` | `bigserial` | `primary key` | Định danh dòng |
| `user_id` | `uuid` | `not null references public.profiles(id) on delete cascade` | Chủ sở hữu |
| `product_id` | `bigint` | `not null references public.products(id) on delete cascade` | Sản phẩm liên quan |
| `variation_id` | `bigint` | Cho phép NULL; không có mặc định | Biến thể tùy chọn; phải thuộc đúng sản phẩm |
| `quantity` | `integer` | `not null check (quantity > 0 and quantity <= 999)` | Số lượng |
| `added_at` | `timestamptz` | `not null default now()` | Thời điểm thêm giỏ |

Ràng buộc cấp bảng

- `constraint fk_cart_variation foreign key (variation_id, product_id) references public.product_variations (id, product_id) on delete cascade`

### public.coupons

Tạo trong [20261123000001_init_shopflow_vn.sql](../../supabase/migrations/20261123000001_init_shopflow_vn.sql).

| Cột | Kiểu | Ràng buộc / mặc định | Ý nghĩa |
|---|---|---|---|
| `code` | `text` | `primary key` | Mã khuyến mãi |
| `type` | `discount_type` | `not null` | Loại giảm phần trăm hoặc số tiền cố định |
| `percent_off` | `integer` | Cho phép NULL; không có mặc định | Phần trăm giảm |
| `amount_off_vnd` | `bigint` | Cho phép NULL; không có mặc định | Số tiền giảm cố định |
| `min_order_vnd` | `bigint` | `not null default 0 check (min_order_vnd >= 0)` | Giá trị tiền hàng tối thiểu |
| `max_discount_vnd` | `bigint` | `check (max_discount_vnd > 0)` | Trần giảm giá |
| `starts_at` | `timestamptz` | `not null default now()` | Bắt đầu hiệu lực |
| `ends_at` | `timestamptz` | `not null` | Kết thúc hiệu lực |
| `usage_limit` | `bigint` | `check (usage_limit > 0)` | Giới hạn lượt đã chốt cộng lượt giữ còn hạn khi xét RPC |
| `used_count` | `bigint` | `not null default 0 check (used_count >= 0)` | Số lượt đã chốt |
| `is_active` | `boolean` | `not null default true` | Cờ đang hiển thị hoặc hoạt động |

Ràng buộc cấp bảng

- `check (ends_at > starts_at)`
- `check ( (type = 'percent' and percent_off is not null and percent_off between 1 and 100 and amount_off_vnd is null) or (type = 'fixed' and amount_off_vnd is not null and amount_off_vnd > 0 and percent_off is null) )`
- `check (usage_limit is null or used_count <= usage_limit)`

### public.shipping_fees

Tạo trong [20261123000001_init_shopflow_vn.sql](../../supabase/migrations/20261123000001_init_shopflow_vn.sql).

| Cột | Kiểu | Ràng buộc / mặc định | Ý nghĩa |
|---|---|---|---|
| `province_code` | `text` | `primary key` | Mã tỉnh/thành |
| `province_name` | `text` | `not null` | Tên tỉnh/thành |
| `fee_vnd` | `bigint` | `not null check (fee_vnd >= 0)` | Phí giao hàng, đồng VND |

### public.orders

Tạo trong [20261123000001_init_shopflow_vn.sql](../../supabase/migrations/20261123000001_init_shopflow_vn.sql).

| Cột | Kiểu | Ràng buộc / mặc định | Ý nghĩa |
|---|---|---|---|
| `id` | `bigserial` | `primary key` | Định danh dòng |
| `order_code` | `text` | `not null unique` | Mã đơn dùng để hiển thị |
| `user_id` | `uuid` | `not null references public.profiles(id) on delete restrict` | Chủ sở hữu |
| `status` | `order_status` | `not null default 'pending_payment'` | Trạng thái đơn hoặc lần thử, theo enum của cột |
| `payment_status` | `payment_status_t` | `not null default 'unpaid'` | Trạng thái thanh toán của đơn |
| `method` | `payment_method` | `not null` | Phương thức COD hoặc VNPay |
| `subtotal_vnd` | `bigint` | `not null check (subtotal_vnd >= 0)` | Tổng tiền hàng |
| `shipping_fee_vnd` | `bigint` | `not null default 0 check (shipping_fee_vnd >= 0)` | Phí giao hàng chụp tại lúc đặt |
| `discount_vnd` | `bigint` | `not null default 0 check (discount_vnd >= 0)` | Số tiền giảm |
| `total_vnd` | `bigint` | `not null check (total_vnd >= 0)` | Tổng tiền phải trả |
| `coupon_code` | `text` | `references public.coupons(code) on delete restrict` | Mã giảm giá sản phẩm đã áp (loại `fixed` hoặc `percent`) |
| `ship_coupon_code` | `text` | `references public.coupons(code) on delete restrict` | Mã freeship đã áp (loại `freeship`), từ migration 0029 |
| `coupon_hold_until` | `timestamptz` | Cho phép NULL; không có mặc định | Hạn giữ lượt coupon |
| `coupon_redeemed` | `boolean` | `not null default false` | Đã chốt lượt coupon |
| `coupon_released` | `boolean` | `not null default false` | Đã giải phóng lượt coupon |
| `shipping_address` | `jsonb` | `not null` | Bản chụp địa chỉ giao hàng, không phải FK tới addresses |
| `note` | `text` | Cho phép NULL; không có mặc định | Ghi chú nghiệp vụ |
| `requires_manual_review` | `boolean` | `not null default false` | Cần nhân viên đối soát hoặc xử lý |
| `manual_review_reason` | `text` | Cho phép NULL; không có mặc định | Lý do cần xử lý |
| `stock_allocated` | `boolean` | `not null default false` | Đã cấp kho một lần cho đơn |
| `expires_at` | `timestamptz` | Cho phép NULL; không có mặc định | Hạn chờ thanh toán hoặc xác nhận COD |
| `created_at` | `timestamptz` | `not null default now()` | Thời điểm tạo |
| `updated_at` | `timestamptz` | `not null default now()` | Thời điểm cập nhật |

Ràng buộc cấp bảng

- `constraint orders_total_consistent check (total_vnd = subtotal_vnd::numeric + shipping_fee_vnd - discount_vnd)`
- `constraint orders_coupon_hold_consistent check (((coupon_code is null and ship_coupon_code is null) = (coupon_hold_until is null)) and (not coupon_redeemed or coupon_code is not null or ship_coupon_code is not null))` (bản 0029). Hai mã dùng chung `coupon_hold_until`, `coupon_redeemed`, `coupon_released`: đơn thu tiền thì trừ lượt cả hai, đơn huỷ thì nhả cả hai.
- `constraint orders_vnpay_needs_amount check (method <> 'vnpay' or total_vnd > 0)`

### public.order_items

Tạo trong [20261123000001_init_shopflow_vn.sql](../../supabase/migrations/20261123000001_init_shopflow_vn.sql).

| Cột | Kiểu | Ràng buộc / mặc định | Ý nghĩa |
|---|---|---|---|
| `id` | `bigserial` | `primary key` | Định danh dòng |
| `order_id` | `bigint` | `not null references public.orders(id) on delete cascade` | Đơn hàng liên quan |
| `product_id` | `bigint` | `not null references public.products(id) on delete restrict` | Sản phẩm liên quan |
| `variation_id` | `bigint` | Cho phép NULL; không có mặc định | Biến thể tùy chọn; phải thuộc đúng sản phẩm |
| `product_name` | `text` | `not null` | Tên sản phẩm chụp khi đặt |
| `variation_label` | `text` | Cho phép NULL; không có mặc định | Nhãn biến thể chụp khi đặt |
| `unit_price_vnd` | `bigint` | `not null check (unit_price_vnd >= 0)` | Đơn giá chụp khi đặt |
| `quantity` | `integer` | `not null check (quantity > 0)` | Số lượng |
| `line_total_vnd` | `bigint` | `not null check (line_total_vnd >= 0)` | Thành tiền dòng hàng |

Ràng buộc cấp bảng

- `constraint order_items_line_total check (line_total_vnd = unit_price_vnd::numeric * quantity)`
- `check (variation_id is null or product_id is not null)`
- `constraint fk_item_variation foreign key (variation_id, product_id) references public.product_variations (id, product_id) on delete restrict`

### public.payments

Tạo trong [20261123000001_init_shopflow_vn.sql](../../supabase/migrations/20261123000001_init_shopflow_vn.sql).

| Cột | Kiểu | Ràng buộc / mặc định | Ý nghĩa |
|---|---|---|---|
| `id` | `bigserial` | `primary key` | Định danh dòng |
| `order_id` | `bigint` | `not null references public.orders(id) on delete cascade` | Đơn hàng liên quan |
| `gateway` | `payment_method` | `not null` | Cổng thanh toán; RPC hiện tạo VNPay |
| `txn_ref` | `text` | `not null unique` | Mã lần thử VNPay |
| `amount_vnd` | `bigint` | `not null check (amount_vnd > 0)` | Số tiền của lần thử |
| `status` | `payment_attempt_status` | `not null default 'pending'` | Trạng thái đơn hoặc lần thử, theo enum của cột |
| `vnp_transaction_no` | `text` | Cho phép NULL; không có mặc định | Mã giao dịch tại VNPay |
| `response_code` | `text` | Cho phép NULL; không có mặc định | Mã phản hồi từ cổng |
| `transaction_status` | `text` | Cho phép NULL; không có mặc định | Trạng thái giao dịch do cổng báo |
| `bank_code` | `text` | Cho phép NULL; không có mặc định | Mã ngân hàng |
| `paid_at` | `timestamptz` | Cho phép NULL; không có mặc định | Thời điểm hệ thống ghi nhận thu tiền |
| `raw_response` | `jsonb` | Cho phép NULL; không có mặc định | Phản hồi dùng để đối soát |
| `created_at` | `timestamptz` | `not null default now()` | Thời điểm tạo |
| `querydr_not_found_at` | `timestamptz` | Cho phép NULL; không có mặc định | Dấu QUERYDR không tìm thấy; được tiêu thụ khi cấp lại URL |
| `gateway_risk_seen_at` | `timestamptz` | Cho phép NULL; không có mặc định | Dấu bền vững từng thấy giao dịch 01 hoặc 04 |

### public.order_status_history

Tạo trong [20261123000001_init_shopflow_vn.sql](../../supabase/migrations/20261123000001_init_shopflow_vn.sql).

| Cột | Kiểu | Ràng buộc / mặc định | Ý nghĩa |
|---|---|---|---|
| `id` | `bigserial` | `primary key` | Định danh dòng |
| `order_id` | `bigint` | `not null references public.orders(id) on delete cascade` | Đơn hàng liên quan |
| `from_status` | `order_status` | Cho phép NULL; không có mặc định | Trạng thái trước; NULL ở bản ghi khởi tạo |
| `to_status` | `order_status` | `not null` | Trạng thái sau |
| `changed_by` | `uuid` | `references public.profiles(id) on delete set null` | Người thao tác; NULL cho xử lý hệ thống |
| `note` | `text` | Cho phép NULL; không có mặc định | Ghi chú nghiệp vụ |
| `created_at` | `timestamptz` | `not null default now()` | Thời điểm tạo |

### public.app_config

Tạo trong [20261123000003_support_schema.sql](../../supabase/migrations/20261123000003_support_schema.sql).

| Cột | Kiểu | Ràng buộc / mặc định | Ý nghĩa |
|---|---|---|---|
| `title` | `text` | `primary key` | Tiêu đề hoặc tên cấu hình |
| `value` | `text` | `not null` | Giá trị cấu hình dạng chuỗi |

### public.banners

Tạo trong [20261123000003_support_schema.sql](../../supabase/migrations/20261123000003_support_schema.sql).

| Cột | Kiểu | Ràng buộc / mặc định | Ý nghĩa |
|---|---|---|---|
| `id` | `bigint` | `generated by default as identity primary key` | Định danh dòng |
| `image_url` | `text` | `not null` | Đường dẫn ảnh |
| `target_screen` | `text` | Cho phép NULL; không có mặc định | Đích điều hướng của banner |
| `position` | `text` | `not null default 'home'` | Vị trí banner |
| `is_active` | `boolean` | `not null default true` | Cờ đang hiển thị hoặc hoạt động |
| `sort_order` | `integer` | `not null default 0` | Thứ tự hiển thị |
| `created_at` | `timestamptz` | `not null default now()` | Thời điểm tạo |

### public.tab_config

Tạo trong [20261123000003_support_schema.sql](../../supabase/migrations/20261123000003_support_schema.sql).

| Cột | Kiểu | Ràng buộc / mặc định | Ý nghĩa |
|---|---|---|---|
| `id` | `bigint` | `generated by default as identity primary key` | Định danh dòng |
| `title` | `text` | `not null` | Tiêu đề hoặc tên cấu hình |
| `tab_location` | `text` | `not null check (tab_location in ('home', 'home1', 'store'))` | Vị trí tab |
| `is_active` | `boolean` | `not null default true` | Cờ đang hiển thị hoặc hoạt động |
| `is_icon` | `boolean` | `not null default false` | Tab dùng biểu tượng |
| `sort_order` | `integer` | `not null default 0` | Thứ tự hiển thị |

### public.tab_categories

Tạo trong [20261123000003_support_schema.sql](../../supabase/migrations/20261123000003_support_schema.sql).

| Cột | Kiểu | Ràng buộc / mặc định | Ý nghĩa |
|---|---|---|---|
| `tab_id` | `bigint` | `not null references public.tab_config(id) on delete cascade` | Tab cấu hình |
| `category_id` | `bigint` | `not null references public.categories(id) on delete cascade` | Danh mục |
| `sort_order` | `integer` | `not null default 0` | Thứ tự hiển thị |

Ràng buộc cấp bảng

- `primary key (tab_id, category_id)`

### public.reviews

Tạo trong [20261123000003_support_schema.sql](../../supabase/migrations/20261123000003_support_schema.sql).

| Cột | Kiểu | Ràng buộc / mặc định | Ý nghĩa |
|---|---|---|---|
| `id` | `bigint` | `generated always as identity primary key` | Định danh dòng |
| `product_id` | `bigint` | `not null references public.products(id) on delete cascade` | Sản phẩm liên quan |
| `user_id` | `uuid` | `not null references public.profiles(id) on delete cascade` | Chủ sở hữu |
| `order_id` | `bigint` | `references public.orders(id) on delete restrict` | Đơn hàng liên quan |
| `rating` | `integer` | `not null check (rating between 1 and 5)` | Điểm đánh giá từ 1 đến 5 |
| `comment` | `text` | `not null` | Nội dung đánh giá |
| `created_at` | `timestamptz` | `not null default now()` | Thời điểm tạo |

Ràng buộc cấp bảng

- `unique (product_id, user_id)`

### public.wishlists

Tạo trong [20261201000017_danh_sach_yeu_thich.sql](../../supabase/migrations/20261201000017_danh_sach_yeu_thich.sql).

| Cột | Kiểu | Ràng buộc / mặc định | Ý nghĩa |
|---|---|---|---|
| `user_id` | `uuid` | `not null references auth.users(id) on delete cascade` | Chủ danh sách |
| `product_id` | `bigint` | `not null references public.products(id) on delete cascade` | Sản phẩm được yêu thích |
| `created_at` | `timestamptz` | `not null default now()` | Thời điểm thêm |

Ràng buộc cấp bảng

- Mỗi khách có thể thêm một sản phẩm vào danh sách yêu thích một lần nhờ `primary key (user_id, product_id)`.

`wishlists.user_id` tham chiếu trực tiếp `auth.users`. Sơ đồ nối với `profiles` vì `profiles.id` có cùng giá trị với `auth.users.id`. Khi sản phẩm chuyển sang `is_active = false`, dòng yêu thích vẫn được lưu. RLS của `products` ẩn sản phẩm đó khỏi khách nên ứng dụng không hiển thị.

### public.payment_reconciliations

Tạo trong [20261123000004_payment_reconciliation.sql](../../supabase/migrations/20261123000004_payment_reconciliation.sql).

| Cột | Kiểu | Ràng buộc / mặc định | Ý nghĩa |
|---|---|---|---|
| `id` | `bigserial` | `primary key` | Định danh dòng |
| `txn_ref` | `text` | `not null` | Mã lần thử VNPay |
| `reason` | `text` | `not null check (reason in ('gateway_pending', 'reversed', 'ipn_failed', 'retry_requested'))` | Lý do xếp hàng đối soát |
| `response_code` | `text` | Cho phép NULL; không có mặc định | Mã phản hồi từ cổng |
| `transaction_status` | `text` | Cho phép NULL; không có mặc định | Trạng thái giao dịch do cổng báo |
| `raw_response` | `jsonb` | Cho phép NULL; không có mặc định | Phản hồi dùng để đối soát |
| `query_attempts` | `integer` | `not null default 0 check (query_attempts >= 0)` | Số lượt đã nhận để hỏi QUERYDR |
| `last_query_at` | `timestamptz` | Cho phép NULL; không có mặc định | Lần nhận việc gần nhất |
| `resolved_at` | `timestamptz` | Cho phép NULL; không có mặc định | Thời điểm kết luận; NULL nghĩa là còn mở |
| `resolution` | `text` | Cho phép NULL; không có mặc định | Kết luận xử lý |
| `created_at` | `timestamptz` | `not null default now()` | Thời điểm tạo |

### Chỉ mục duy nhất có điều kiện và quy tắc liên cột

| Bảng | Quy tắc |
|---|---|
| addresses | `addresses_one_default_per_user`: một địa chỉ mặc định/người khi `is_default = true` |
| cart_items | `cart_items_unique_line`: duy nhất `(user_id, product_id, coalesce(variation_id, -1))` |
| product_variations | `uq_variation_product`: duy nhất `(id, product_id)` để FK tổ hợp kiểm biến thể thuộc đúng sản phẩm |
| payments | `payments_one_pending_per_order`: tối đa một dòng `pending`/đơn; `txn_ref` duy nhất toàn bảng |
| payment_reconciliations | `payment_reconciliations_one_open`: một việc mở/txn_ref khi `resolved_at IS NULL`; nhiều việc đã đóng được phép |
| orders | Tổng = tiền hàng + phí ship − giảm; coupon và hạn giữ cùng NULL hoặc cùng có giá trị; đã redeem phải có coupon; VNPay tổng > 0 |
| coupons | Kết thúc sau bắt đầu; percent chỉ có percent_off 1–100, fixed chỉ có amount_off_vnd > 0; used_count không vượt usage_limit |
| reviews | Duy nhất `(product_id, user_id)`; rating 1–5 |

### Enum và view

- `user_role`: 'customer', 'admin'.
- `discount_type`: 'percent', 'fixed'.
- `order_status`:  'pending_payment', 'confirmed', 'packing', 'shipping', 'delivered', 'completed', 'cancelled', 'paid_out_of_stock' .
- `payment_status_t`: 'unpaid', 'paid', 'failed', 'refunded'.
- `payment_method`: 'cod', 'vnpay'.
- `payment_attempt_status`: 'pending', 'success', 'failed', 'cancelled', thêm 'reversed' ở 0004.

`shipping_provinces` là view `security_invoker = true` từ migration 0003. View nhóm theo `province_code`, lấy `province_name = min(shipping_areas.province_name)` và tính `can_ship = bool_or(shipping_fees.province_code IS NOT NULL)` sau khi LEFT JOIN biểu phí. Quyền đọc theo RLS của các bảng nền. View này không có PK hoặc FK riêng.

## RLS và quyền truy cập

Cả 21 bảng đều bật RLS theo `pg_class.relrowsecurity` trên production ngày 08/12/2026. Mỗi thao tác cần được cả policy và GRANT cho phép. `is_admin()` tra `profiles.role` bằng `auth.uid()`. Các RPC SECURITY DEFINER tự kiểm người dùng và vai trò. Owner và `service_role` có cơ chế bỏ qua RLS, nên khóa service chỉ dùng ở backend.

| Bảng | Policy thật | Phạm vi bảo vệ |
|---|---|---|
| profiles | p_self; p_self_upd | Đọc hồ sơ mình hoặc admin; chỉ cập nhật hồ sơ mình. GRANT chỉ cho sửa full_name/phone/avatar_url; trigger cấm tự đổi role |
| addresses | a_own | ALL chỉ dòng user_id = auth.uid(); GRANT giới hạn cột, đổi mặc định qua RPC |
| cart_items | c_own | ALL chỉ dòng của mình; GRANT giới hạn cột; FK tổ hợp và CHECK số lượng |
| orders | o_read | SELECT chủ đơn hoặc admin; không cấp ghi trực tiếp cho client |
| order_items | oi_read | SELECT qua chủ đơn hoặc admin |
| payments | pay_read | SELECT qua chủ đơn hoặc admin |
| order_status_history | osh_read | SELECT qua chủ đơn hoặc admin |
| brands | brand_read | SELECT công khai |
| categories | cat_read | SELECT công khai |
| products | prod_read; prod_admin_read | Công khai chỉ is_active; admin đọc cả sản phẩm ẩn |
| product_variations | var_read | SELECT nếu sản phẩm cha đọc được qua RLS |
| coupons | coup_admin | Chỉ admin SELECT; khách áp mã qua RPC; admin tạo/sửa/bật tắt mã qua RPC của migration 0031 |
| shipping_fees | ship_read | SELECT công khai |
| shipping_areas | ship_area_read | SELECT công khai |
| app_config | app_config_read; app_config_admin | Đọc công khai; ALL cho admin theo GRANT |
| banners | banners_read; banners_admin | Đọc công khai khi is_active; ALL cho admin |
| tab_config | tab_config_read; tab_config_admin | Đọc công khai khi is_active; ALL cho admin |
| tab_categories | tab_categories_read; tab_categories_admin | Đọc nếu tab cha đang hoạt động; ALL cho admin |
| reviews | reviews_read; reviews_admin | Đọc đánh giá của sản phẩm đang hoạt động; GRANT SELECT công khai chỉ id/product_id/rating/comment/created_at; ghi trực tiếp chỉ admin, khách gửi qua submit_product_review |
| wishlists | wishlists_select_own; wishlists_insert_own; wishlists_delete_own | Chỉ authenticated, chỉ dòng user_id = auth.uid(); GRANT SELECT/INSERT/DELETE, không có UPDATE (migration 0017) |
| payment_reconciliations | Không có policy cho anon/authenticated | Mặc định chặn API người dùng; hàng đợi nội bộ do backend/RPC service-only quản lý |

Các policy của `public` nằm trong migration 0001 và 0003, riêng hàng đợi đối soát ở 0004. Ngoài schema `public`, Storage có policy ảnh đại diện theo thư mục của từng người dùng trong 0003 và `product_images_select_public` cho bucket ảnh sản phẩm trong 0008.

Xem [Use case](USE_CASE.md), [Thanh toán](THANH_TOAN.md) và [bộ sơ đồ tổng](diagrams.md).
