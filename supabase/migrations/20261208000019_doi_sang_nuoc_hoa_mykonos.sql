-- =====================================================================
-- Đổi cửa hàng mẫu sang nước hoa Mykonos.
--
-- Đối chiếu 18 dòng trên mykonos.vn và officialmykonos.com ngày 08/12/2026.
-- Giá bán và giá gốc lấy từ mykonos.vn. Ảnh lấy từ trang hãng, mô tả do nhóm viết.
--
-- Ảnh: bản quyền thuộc Mykonos, chỉ dùng cho mục đích học tập (xem
-- docs/ANH_NGUON.md). Tệp nằm ở bucket product-images, tên MYK-<KEY>.jpg.
--
-- Ẩn sản phẩm DEMO-* bằng is_active để giữ tham chiếu từ order_items.
-- Đổi tên danh mục 1 đến 3 và gỡ danh mục 4 khỏi tab hiển thị.
-- =====================================================================
begin;

-- Kiểm tên danh mục gốc ở ID 1 đến 3 trước khi đổi. Seed tạo danh mục theo tên,
-- nên các ID này có thể thuộc danh mục khác.
do $$
begin
  if (select count(*) from public.categories c
      join (values (1::bigint, 'Thời trang', 'Nước hoa nam'),
                   (2::bigint, 'Giày dép',   'Nước hoa nữ'),
                   (3::bigint, 'Phụ kiện',   'Nước hoa unisex')) as e(id, cu, moi)
        on c.id = e.id and c.parent_id is null and c.name in (e.cu, e.moi)) <> 3 then
    raise exception '0019: danh mục 1..3 không khớp tên mong đợi, dừng để tránh đổi nhầm';
  end if;
end $$;

-- 1. Danh mục -----------------------------------------------------------
update public.categories c set name = d.name, image_url = d.image_url
from (values
  (1::bigint, 'Nước hoa nam',    'https://gqrpzmwyfyzzxuucmikf.supabase.co/storage/v1/object/public/product-images/MYK-CAL-BLUE.jpg'),
  (2::bigint, 'Nước hoa nữ',     'https://gqrpzmwyfyzzxuucmikf.supabase.co/storage/v1/object/public/product-images/MYK-PINK-BEACH.jpg'),
  (3::bigint, 'Nước hoa unisex', 'https://gqrpzmwyfyzzxuucmikf.supabase.co/storage/v1/object/public/product-images/MYK-MATCHA.jpg')
) as d(id, name, image_url)
where c.id = d.id;

delete from public.tab_categories tc
using public.tab_config t
where tc.tab_id = t.id and tc.category_id = 4 and t.title = 'Tất cả';

-- 2. Thương hiệu ---------------------------------------------------------
insert into public.brands (name, logo_url)
values ('Mykonos', 'https://gqrpzmwyfyzzxuucmikf.supabase.co/storage/v1/object/public/product-images/MYK-INVADE.jpg')
on conflict (name) do nothing;

-- 3. Ẩn sản phẩm demo -----------------------------------------------------
update public.products set is_active = false
where sku like 'DEMO-%' and is_active;

-- 4. 18 sản phẩm Mykonos ---------------------------------------------------
create temp table _myk (
  key text primary key, title text, description text, category_id bigint,
  price_vnd bigint, sale_price_vnd bigint, stock int, so_anh int
) on commit drop;

insert into _myk values
  -- Nam
  ('INVADE',         'Mykonos Invade Extrait de Parfum 50ml',               'Mùi hương mạnh mẽ, khô và ấm, hợp với buổi tối và những dịp cần tạo dấu ấn.', 1,  750000, null,   30, 2),
  ('CAL-BLUE',       'Mykonos California Blue Extrait de Parfum 50ml',      'Tươi mát kiểu biển và gió, sạch sẽ, dễ dùng hằng ngày, nhất là mùa nóng.',    1,  690000, 640000, 45, 2),
  ('CAL-CLUB',       'Mykonos California Club Extrait de Parfum 50ml',      'Thanh lịch và thư thái, gợi không khí lounge ven biển lúc chiều tối.',        1,  690000, 640000, 40, 2),
  ('APHRODITE',      'Mykonos Aphrodite Extrait de Parfum 50ml',            'Nồng ấm, hơi cay, quyến rũ; hợp thời tiết mát và buổi hẹn.',                  1,  540000, null,   35, 1),
  ('SENJA',          'Mykonos Senja EDP 50ml',                              'Mở đầu đắng nhẹ, bùi, rồi chuyển sang ấm áp như hoàng hôn.',                  1,  690000, 540000, 30, 2),
  -- Nữ
  ('VANILLA-CLOUDS', 'Mykonos Vanilla Clouds EDP 50ml',                     'Vani ngọt mềm như kẹo dẻo, thêm xạ hương sạch; dịu và dễ chịu.',              2,  680000, 500000, 50, 2),
  ('PINK-BEACH',     'Mykonos Pink Beach EDP 50ml',                         'Trái cây mọng nước và nắng biển, vui tươi, hợp đi chơi ban ngày.',            2,  680000, 540000, 45, 2),
  ('PINK-DROPS',     'Mykonos Pink Drops Extrait de Parfum 50ml',           'Ngọt kiểu kẹo dâu sữa, gợi nhớ tuổi thơ, nhẹ nhàng và đáng yêu.',             2,  750000, 640000, 40, 2),
  ('ENCHANTED',      'Mykonos Enchanted Extrait de Parfum 50ml',            'Hoa cỏ trong trẻo, nữ tính, hợp đi học và đi làm.',                            2,  680000, 540000, 35, 1),
  ('BABY-LOVE',      'Mykonos Baby Love EDP 50ml',                          'Mùi phấn em bé sạch và mềm, rất nhẹ, hợp người mới dùng nước hoa.',           2,  680000, 500000, 50, 2),
  ('SATIN-BLANC',    'Mykonos Satin Blanc Extrait de Parfum 100ml',         'Hoa trắng và vani mượt như lụa, sang và ấm.',                                  2, 1080000, 750000, 25, 2),
  -- Unisex
  ('CAL-SIGNATURE',  'Mykonos California Signature Extrait de Parfum 50ml', 'Hiện đại, cân bằng giữa tươi và gỗ, mặc được cả ngày.',                       3,  690000, 640000, 40, 1),
  ('BONFIRE',        'Mykonos Bonfire Vanilla Extrait de Parfum 50ml',      'Gỗ cháy, khói nhẹ và vani ấm như bên đống lửa trại mùa đông.',                3,  680000, 540000, 30, 2),
  ('BLACK-OPERA',    'Mykonos Black Opera EDP 100ml',                       'Đậm, bí ẩn, toả hương tốt; hợp buổi tối.',                                     3, 1080000, 750000, 25, 2),
  ('CARAMEL-COOKIE', 'Mykonos Caramel Fudge Cookie EDP 50ml',               'Caramel và bánh quy bơ vừa nướng, ngọt ngào cho người mê đồ ngọt.',           3,  680000, 540000, 40, 2),
  ('CAFE-DROPS',     'Mykonos Cafe Drops Extrait de Parfum 50ml',           'Cà phê sữa và bánh ngọt, ấm áp kiểu quán cà phê buổi sáng.',                   3,  750000, 640000, 35, 2),
  ('MILK-DROPS',     'Mykonos Milk Drops Extrait de Parfum 50ml',           'Sữa ấm và vani nhẹ, êm dịu, gợi cảm giác được vỗ về.',                         3,  750000, 640000, 35, 2),
  ('MATCHA',         'Mykonos Matcha Latte Extrait de Parfum 50ml',         'Trà xanh matcha béo nhẹ, thanh và thư thái cho ngày cuối tuần.',               3,  680000, 540000, 45, 2);

do $$
declare n int;
begin
  select count(*) into n from _myk;
  if n <> 18 then raise exception '0019: cần 18 dòng Mykonos, có %', n; end if;
  if not exists (select 1 from public.brands where name = 'Mykonos') then
    raise exception '0019: thiếu thương hiệu Mykonos';
  end if;
  if (select count(*) from public.categories where id in (1,2,3)) <> 3 then
    raise exception '0019: thiếu danh mục 1..3';
  end if;
end $$;

insert into public.products (
  sku, title, description, brand_id, category_id, price_vnd, sale_price_vnd,
  stock, thumbnail_url, images, is_active, requires_variation
)
select 'MYK-' || m.key, m.title, m.description,
  (select b.id from public.brands b where b.name = 'Mykonos'),
  m.category_id, m.price_vnd, m.sale_price_vnd, m.stock,
  u.base || 'MYK-' || m.key || '.jpg',
  case when m.so_anh = 2
    then jsonb_build_array(u.base || 'MYK-' || m.key || '.jpg', u.base || 'MYK-' || m.key || '-2.jpg')
    else jsonb_build_array(u.base || 'MYK-' || m.key || '.jpg')
  end,
  true, false
from _myk m
cross join (select 'https://gqrpzmwyfyzzxuucmikf.supabase.co/storage/v1/object/public/product-images/'::text as base) u
on conflict (sku) do nothing;

-- Hậu kiểm: đủ 18 SKU, đúng thương hiệu/danh mục, đang bán. Bắt cả trường hợp
-- SKU đã tồn tại từ trước nhưng sai thuộc tính (on conflict bỏ qua âm thầm).
do $$
declare n int;
begin
  select count(*) into n
  from _myk m
  join public.products p on p.sku = 'MYK-' || m.key
  join public.brands b on b.id = p.brand_id and b.name = 'Mykonos'
  where p.category_id = m.category_id and p.is_active;
  if n <> 18 then raise exception '0019: hậu kiểm chỉ thấy % / 18 sản phẩm Mykonos hợp lệ', n; end if;
end $$;

-- 5. Banner trang chủ: ảnh bối cảnh của hãng ------------------------------
update public.banners b set image_url = d.url
from (values
  (1::bigint, 'https://gqrpzmwyfyzzxuucmikf.supabase.co/storage/v1/object/public/product-images/MYK-CAL-CLUB-2.jpg'),
  (2::bigint, 'https://gqrpzmwyfyzzxuucmikf.supabase.co/storage/v1/object/public/product-images/MYK-VANILLA-CLOUDS-2.jpg'),
  (3::bigint, 'https://gqrpzmwyfyzzxuucmikf.supabase.co/storage/v1/object/public/product-images/MYK-PINK-BEACH-2.jpg')
) as d(id, url)
where b.id = d.id;

commit;
