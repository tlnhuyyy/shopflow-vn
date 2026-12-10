-- =====================================================================
-- DỮ LIỆU DEMO SHOPFLOW VN — danh mục, sản phẩm và vùng giao hàng.
-- Chỉ bổ sung dữ liệu còn thiếu; chạy lại không ghi đè giá hay tồn kho.
-- CLI không tự bọc migration trong giao dịch; file này tự BEGIN/COMMIT
-- để LOCK TABLE và SET LOCAL chạy trong cùng một giao dịch.
-- =====================================================================
begin;
set local search_path = pg_catalog, public, pg_temp;

-- ---------------------------------------------------------------------
-- 1. DANH MỤC — name không UNIQUE, kiểm tra theo tên danh mục gốc.
-- Khóa bảng để hai phiên seed không cùng chèn một tên chưa tồn tại.
-- ---------------------------------------------------------------------
lock table public.categories, public.product_variations in share row exclusive mode;

insert into public.categories (name, image_url)
select d.name, d.image_url
from (values
  ('Thời trang', 'https://placehold.co/600x600/png?text=Thoi+trang'),
  ('Giày dép', 'https://placehold.co/600x600/png?text=Giay+dep'),
  ('Phụ kiện', 'https://placehold.co/600x600/png?text=Phu+kien'),
  ('Đồ gia dụng', 'https://placehold.co/600x600/png?text=Do+gia+dung')
) as d(name, image_url)
where not exists (
  select 1 from public.categories c where c.name = d.name and c.parent_id is null
);

-- ---------------------------------------------------------------------
-- 2. THƯƠNG HIỆU — tên minh họa, dùng khóa UNIQUE có sẵn.
-- ---------------------------------------------------------------------
insert into public.brands (name, logo_url) values
  ('Mộc Việt', 'https://placehold.co/300x300/png?text=Moc+Viet'),
  ('Bước Việt', 'https://placehold.co/300x300/png?text=Buoc+Viet'),
  ('Nhà An', 'https://placehold.co/300x300/png?text=Nha+An')
on conflict (name) do nothing;

-- ---------------------------------------------------------------------
-- 3. SẢN PHẨM — 12 SKU riêng, mỗi danh mục 3 món, tiền nguyên đồng VND.
-- ID do sequence cấp; tra thương hiệu theo tên, danh mục gốc theo tên.
-- Nếu DB đã có nhiều danh mục cùng tên, chọn ID nhỏ nhất cho nhất quán.
-- Ảnh placeholder công khai; images là mảng jsonb gồm hai URL.
-- ---------------------------------------------------------------------
insert into public.products (
  sku, title, description, brand_id, category_id, price_vnd,
  sale_price_vnd, stock, thumbnail_url, images, is_active, requires_variation
)
select d.sku, d.title, d.description,
  (select b.id from public.brands b where b.name = d.brand_name),
  (select c.id from public.categories c
    where c.name = d.category_name and c.parent_id is null order by c.id limit 1),
  d.price_vnd, d.sale_price_vnd, d.stock,
  'https://placehold.co/800x800/png?text=' || d.sku,
  jsonb_build_array(
    'https://placehold.co/800x800/png?text=' || d.sku,
    'https://placehold.co/800x800/png?text=' || d.sku || '+Chi+tiet'
  ), true, d.requires_variation
from (values
  ('DEMO-AO-001', 'Áo thun cotton cổ tròn', 'Áo cotton mềm, thoáng mát, phù hợp mặc hằng ngày.', 'Mộc Việt', 'Thời trang', 250000, 199000, 60, true),
  ('DEMO-AO-002', 'Áo sơ mi vải lanh', 'Áo sơ mi dài tay, phom thoải mái cho ngày đi làm.', 'Mộc Việt', 'Thời trang', 450000, null, 35, false),
  ('DEMO-QUAN-001', 'Quần kaki dáng suông', 'Quần kaki co giãn nhẹ, dễ phối trang phục.', 'Mộc Việt', 'Thời trang', 520000, 450000, 40, false),
  ('DEMO-GIAY-001', 'Giày thể thao đế êm', 'Giày đi bộ nhẹ, đế cao su chống trượt.', 'Bước Việt', 'Giày dép', 790000, 690000, 45, true),
  ('DEMO-GIAY-002', 'Giày lười vải bố', 'Giày vải bố thoáng khí, tiện mang khi dạo phố.', 'Bước Việt', 'Giày dép', 390000, null, 30, false),
  ('DEMO-DEP-001', 'Dép quai ngang mềm', 'Dép đế mềm dễ vệ sinh, dùng trong nhà hoặc đi gần.', 'Bước Việt', 'Giày dép', 150000, null, 80, false),
  ('DEMO-TUI-001', 'Túi tote vải canvas', 'Túi vải dày có ngăn nhỏ, đựng sách và vật dụng cá nhân.', 'Mộc Việt', 'Phụ kiện', 180000, 149000, 50, true),
  ('DEMO-VI-001', 'Ví gập nhỏ gọn', 'Ví có ngăn tiền và nhiều ngăn thẻ, tiện mang theo.', 'Mộc Việt', 'Phụ kiện', 320000, null, 25, false),
  ('DEMO-MU-001', 'Mũ lưỡi trai trơn', 'Mũ vải cotton có khóa điều chỉnh vòng đầu.', 'Bước Việt', 'Phụ kiện', 160000, null, 55, false),
  ('DEMO-BINH-001', 'Bình giữ nhiệt 500 ml', 'Bình inox hai lớp, nắp kín, phù hợp đi học và đi làm.', 'Nhà An', 'Đồ gia dụng', 290000, 249000, 65, false),
  ('DEMO-DEN-001', 'Đèn bàn học LED', 'Đèn bàn ba mức sáng, cổ đèn linh hoạt, dùng nguồn USB.', 'Nhà An', 'Đồ gia dụng', 450000, null, 30, false),
  ('DEMO-HOP-001', 'Bộ hộp đựng thực phẩm', 'Bộ ba hộp có nắp kín để bảo quản thực phẩm trong tủ lạnh.', 'Nhà An', 'Đồ gia dụng', 220000, 189000, 70, false)
) as d(sku, title, description, brand_name, category_name,
       price_vnd, sale_price_vnd, stock, requires_variation)
on conflict (sku) do nothing;

-- ---------------------------------------------------------------------
-- 4. BIẾN THỂ — 3 sản phẩm bắt buộc chọn biến thể, mỗi món 2 lựa chọn.
-- Giá biến thể là giá thanh toán thực tế (RPC ưu tiên hơn giá sản phẩm).
-- Không có UNIQUE(product_id, label), nên kiểm tra theo sản phẩm và nhãn.
-- Tổng tồn kho các biến thể khớp tồn kho sản phẩm lúc seed lần đầu.
-- ---------------------------------------------------------------------
insert into public.product_variations (product_id, label, attributes, price_vnd, stock)
select (select p.id from public.products p where p.sku = d.sku),
  d.label, d.attributes::jsonb, d.price_vnd, d.stock
from (values
  ('DEMO-AO-001', 'Trắng / M', '{"Màu sắc":"Trắng","Kích cỡ":"M"}', 199000, 30),
  ('DEMO-AO-001', 'Trắng / L', '{"Màu sắc":"Trắng","Kích cỡ":"L"}', 199000, 30),
  ('DEMO-GIAY-001', 'Trắng / 40', '{"Màu sắc":"Trắng","Kích cỡ":"40"}', 690000, 20),
  ('DEMO-GIAY-001', 'Trắng / 41', '{"Màu sắc":"Trắng","Kích cỡ":"41"}', 690000, 25),
  ('DEMO-TUI-001', 'Màu kem', '{"Màu sắc":"Kem"}', 149000, 25),
  ('DEMO-TUI-001', 'Màu đen', '{"Màu sắc":"Đen"}', 149000, 25)
) as d(sku, label, attributes, price_vnd, stock)
where not exists (
  select 1 from public.product_variations v
  where v.product_id = (select p.id from public.products p where p.sku = d.sku)
    and v.label = d.label
);

-- ---------------------------------------------------------------------
-- 5. GIAO HÀNG — save_shipping_address, quote_checkout và place_order
-- đều tra shipping_areas rồi yêu cầu shipping_fees theo province_code.
-- shipping_provinces là VIEW, tự hiển thị các vùng bên dưới trên ứng dụng.
-- Đây là vùng DEMO, KHÔNG phải bộ mã hành chính chính thức. Dùng tiền tố
-- DEMO- để tránh trùng mã thật; theo mô hình hai cấp, huyện để rỗng.
-- Khách đã đăng nhập chọn một vùng demo khi thêm địa chỉ để thử checkout.
-- Không tạo tài khoản, địa chỉ khách, đơn hàng hoặc giao dịch thanh toán.
-- ---------------------------------------------------------------------
insert into public.shipping_fees (province_code, province_name, fee_vnd) values
  ('DEMO-HN', 'Hà Nội (demo)', 30000),
  ('DEMO-DN', 'Đà Nẵng (demo)', 35000),
  ('DEMO-HCM', 'Thành phố Hồ Chí Minh (demo)', 30000)
on conflict (province_code) do nothing;

insert into public.shipping_areas (
  ward_code, ward_name, district_code, district_name, province_code, province_name
) values
  ('DEMO-HN-01', 'Phường demo Hà Nội', '', '', 'DEMO-HN', 'Hà Nội (demo)'),
  ('DEMO-DN-01', 'Phường demo Đà Nẵng', '', '', 'DEMO-DN', 'Đà Nẵng (demo)'),
  ('DEMO-HCM-01', 'Phường demo Hồ Chí Minh', '', '', 'DEMO-HCM', 'Thành phố Hồ Chí Minh (demo)')
on conflict (ward_code) do nothing;

commit;
