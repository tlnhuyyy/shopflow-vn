begin;

-- Hai bảng cấu hình không có UNIQUE theo nội dung; khóa trong giao dịch
-- để các phiên chạy đồng thời không cùng vượt qua WHERE NOT EXISTS.
lock table public.tab_config, public.tab_categories, public.banners
  in share row exclusive mode;

insert into public.tab_config (title, tab_location, is_active, is_icon, sort_order)
select 'Tất cả', d.tab_location, true, false, 0
from (values ('home'), ('store')) as d(tab_location)
where not exists (
  select 1 from public.tab_config t
  where t.title = 'Tất cả' and t.tab_location = d.tab_location
);

-- Dùng cùng ID nhỏ nhất như seed sản phẩm để ảnh và liên kết trỏ đúng
-- danh mục gốc, kể cả khi dữ liệu cũ có tên trùng hoặc có danh mục con cùng tên.
with danh_muc as (
  select (
    select min(c.id) from public.categories c
    where c.name = d.name and c.parent_id is null
  ) as category_id, d.sku
  from (values
    ('Thời trang', 'DEMO-AO-001'),
    ('Giày dép', 'DEMO-GIAY-001'),
    ('Phụ kiện', 'DEMO-TUI-001'),
    ('Đồ gia dụng', 'DEMO-DEN-001')
  ) as d(name, sku)
), anh as (
  select category_id,
    'https://gqrpzmwyfyzzxuucmikf.supabase.co/storage/v1/object/public/product-images/'
      || sku || '.jpg' as image_url
  from danh_muc
)
update public.categories c
set image_url = a.image_url
from anh a
where c.id = a.category_id and c.image_url is distinct from a.image_url;

-- Nếu cấu hình cũ đã trùng cặp tên/vị trí, chọn tab có ID nhỏ nhất
-- để không phát tán thêm liên kết sang những tab trùng đó.
with tab as (
  select min(t.id) as tab_id
  from public.tab_config t
  where t.title = 'Tất cả' and t.tab_location in ('home', 'store')
  group by t.tab_location
), danh_muc as (
  select (
    select min(c.id) from public.categories c
    where c.name = d.name and c.parent_id is null
  ) as category_id, d.sort_order
  from (values
    ('Thời trang', 0),
    ('Giày dép', 1),
    ('Phụ kiện', 2),
    ('Đồ gia dụng', 3)
  ) as d(name, sort_order)
)
insert into public.tab_categories (tab_id, category_id, sort_order)
select t.tab_id, c.category_id, c.sort_order
from tab t cross join danh_muc c
where c.category_id is not null
on conflict (tab_id, category_id) do nothing;

-- Dùng ảnh trong bucket công khai đã có để carousel tải được ảnh thật;
-- kiểm cả vị trí vì cùng một ảnh có thể được dùng ở màn hình khác.
insert into public.banners (image_url, target_screen, position, is_active, sort_order)
select d.image_url, null, 'home', true, d.sort_order
from (values
  ('https://gqrpzmwyfyzzxuucmikf.supabase.co/storage/v1/object/public/product-images/DEMO-GIAY-001.jpg', 0),
  ('https://gqrpzmwyfyzzxuucmikf.supabase.co/storage/v1/object/public/product-images/DEMO-TUI-001.jpg', 1),
  ('https://gqrpzmwyfyzzxuucmikf.supabase.co/storage/v1/object/public/product-images/DEMO-BINH-001.jpg', 2)
) as d(image_url, sort_order)
where not exists (
  select 1 from public.banners b
  where b.image_url = d.image_url and b.position = 'home'
);

commit;
