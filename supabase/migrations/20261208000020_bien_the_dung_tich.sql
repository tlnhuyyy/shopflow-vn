-- =====================================================================
-- Thêm dung tích 50 ml và 100 ml cho bốn dòng Mykonos.
--
-- Trang hãng có cả chai 50 ml và 100 ml. Giá 50 ml theo mykonos.vn
-- ngày 08/12/2026. Giá demo 750.000 ₫ cho chai 100 ml lấy theo mức giá
-- của Satin Blanc và Black Opera cùng dung tích tại nhà phân phối.
--
-- Giá biến thể = giá thanh toán thật (RPC ưu tiên product_variations.price_vnd).
-- Tổng tồn kho biến thể = tồn kho sản phẩm, như quy ước seed 0007.
-- Ảnh chai 100ml: MYK-<KEY>-100.jpg trong bucket product-images (xem ANH_NGUON.md).
-- =====================================================================
begin;

create temp table _bt (
  key text, label text, dung_tich text, price_vnd bigint, stock int,
  primary key (key, label)
) on commit drop;

insert into _bt values
  ('CAL-BLUE',      '50ml',  '50ml',  640000, 30),
  ('CAL-BLUE',      '100ml', '100ml', 750000, 15),
  ('CAL-SIGNATURE', '50ml',  '50ml',  640000, 25),
  ('CAL-SIGNATURE', '100ml', '100ml', 750000, 15),
  ('ENCHANTED',     '50ml',  '50ml',  540000, 20),
  ('ENCHANTED',     '100ml', '100ml', 750000, 15),
  ('APHRODITE',     '50ml',  '50ml',  540000, 20),
  ('APHRODITE',     '100ml', '100ml', 750000, 15);

-- Kiểm trước: đủ 4 sản phẩm đang bán, chưa có biến thể lạ.
do $$
begin
  if (select count(*) from public.products
      where sku in ('MYK-CAL-BLUE','MYK-CAL-SIGNATURE','MYK-ENCHANTED','MYK-APHRODITE')
        and is_active) <> 4 then
    raise exception '0020: thiếu một trong 4 sản phẩm Mykonos đang bán';
  end if;
  if exists (select 1 from public.product_variations v
             join public.products p on p.id = v.product_id
             where p.sku in ('MYK-CAL-BLUE','MYK-CAL-SIGNATURE','MYK-ENCHANTED','MYK-APHRODITE')
               and v.label not in ('50ml', '100ml')) then
    raise exception '0020: đã có biến thể khác 50ml/100ml, dừng để tránh trộn dữ liệu';
  end if;
end $$;

-- Chèn 50ml trước 100ml để id nhỏ hơn: app chọn biến thể còn hàng đầu tiên.
insert into public.product_variations (product_id, label, attributes, price_vnd, stock)
select p.id, b.label, jsonb_build_object('Dung tích', b.dung_tich), b.price_vnd, b.stock
from _bt b
join public.products p on p.sku = 'MYK-' || b.key
where not exists (
  select 1 from public.product_variations v
  where v.product_id = p.id and v.label = b.label
)
order by b.key, b.price_vnd;

-- Sản phẩm: bắt buộc chọn biến thể, tên bỏ "50ml", tồn kho = tổng biến thể,
-- thêm ảnh chai 100ml vào cuối mảng ảnh (nếu chưa có).
update public.products p set
  requires_variation = true,
  title = regexp_replace(p.title, '\s+50ml$', ''),
  stock = s.tong,
  images = case
    when p.images @> jsonb_build_array(u.anh) then p.images
    else p.images || jsonb_build_array(u.anh)
  end
from (select key, sum(stock)::int as tong from _bt group by key) s
cross join lateral (
  select 'https://gqrpzmwyfyzzxuucmikf.supabase.co/storage/v1/object/public/product-images/MYK-'
         || s.key || '-100.jpg' as anh
) u
where p.sku = 'MYK-' || s.key;

-- Hậu kiểm: mỗi sản phẩm đúng 2 biến thể, tổng tồn khớp.
do $$
declare n int;
begin
  select count(*) into n
  from public.products p
  where p.sku in ('MYK-CAL-BLUE','MYK-CAL-SIGNATURE','MYK-ENCHANTED','MYK-APHRODITE')
    and p.requires_variation
    and (select count(*) from public.product_variations v where v.product_id = p.id) = 2
    and p.stock = (select sum(v.stock) from public.product_variations v where v.product_id = p.id);
  if n <> 4 then raise exception '0020: hậu kiểm chỉ thấy % / 4 sản phẩm hợp lệ', n; end if;
end $$;

commit;
