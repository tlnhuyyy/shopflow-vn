-- =====================================================================
-- Bổ sung ảnh sản phẩm và mã giảm giá mẫu.
--
-- 1. Nối 41 ảnh hộp, ảnh bối cảnh và tháp hương từ mykonos.vn vào cuối
--    products.images. Bỏ ảnh quảng cáo, ảnh có người mẫu và URL đã có.
--    Tệp MYK-<KEY>-vn<i>.jpg nằm trong bucket product-images. Ảnh thuộc
--    bản quyền Mykonos, dùng cho đồ án học tập (docs/ANH_NGUON.md).
-- 2. Tạo hai mã giảm giá mẫu.
-- MYKONOS10 giảm 10%, tối đa 100.000đ, cho đơn từ 500.000đ.
-- GIAM50K giảm 50.000đ cho đơn từ 600.000đ.
--    Có hiệu lực từ 01/12/2026 đến hết 31/03/2027, 100 lượt mỗi mã.
--    Mốc cố định thỏa CHECK ends_at > starts_at khi chạy lại.
--    ON CONFLICT DO NOTHING giữ mã cùng tên đã có.
-- =====================================================================
begin;

-- Khoá trước 18 dòng sẽ sửa: tránh ghi đè ảnh nếu có ai sửa cùng lúc.
select 1 from public.products where sku like 'MYK-%' for update;

with them(sku, tep) as (
  values
  ('MYK-APHRODITE', 'MYK-APHRODITE-vn2.jpg'),
  ('MYK-APHRODITE', 'MYK-APHRODITE-vn3.jpg'),
  ('MYK-BABY-LOVE', 'MYK-BABY-LOVE-vn2.jpg'),
  ('MYK-BLACK-OPERA', 'MYK-BLACK-OPERA-vn2.jpg'),
  ('MYK-BLACK-OPERA', 'MYK-BLACK-OPERA-vn3.jpg'),
  ('MYK-BLACK-OPERA', 'MYK-BLACK-OPERA-vn4.jpg'),
  ('MYK-BONFIRE', 'MYK-BONFIRE-vn2.jpg'),
  ('MYK-BONFIRE', 'MYK-BONFIRE-vn3.jpg'),
  ('MYK-CAFE-DROPS', 'MYK-CAFE-DROPS-vn2.jpg'),
  ('MYK-CAFE-DROPS', 'MYK-CAFE-DROPS-vn3.jpg'),
  ('MYK-CAL-BLUE', 'MYK-CAL-BLUE-vn2.jpg'),
  ('MYK-CAL-BLUE', 'MYK-CAL-BLUE-vn3.jpg'),
  ('MYK-CAL-BLUE', 'MYK-CAL-BLUE-vn4.jpg'),
  ('MYK-CAL-CLUB', 'MYK-CAL-CLUB-vn2.jpg'),
  ('MYK-CAL-CLUB', 'MYK-CAL-CLUB-vn3.jpg'),
  ('MYK-CAL-CLUB', 'MYK-CAL-CLUB-vn4.jpg'),
  ('MYK-CAL-SIGNATURE', 'MYK-CAL-SIGNATURE-vn2.jpg'),
  ('MYK-CARAMEL-COOKIE', 'MYK-CARAMEL-COOKIE-vn2.jpg'),
  ('MYK-CARAMEL-COOKIE', 'MYK-CARAMEL-COOKIE-vn3.jpg'),
  ('MYK-ENCHANTED', 'MYK-ENCHANTED-vn2.jpg'),
  ('MYK-ENCHANTED', 'MYK-ENCHANTED-vn3.jpg'),
  ('MYK-INVADE', 'MYK-INVADE-vn2.jpg'),
  ('MYK-INVADE', 'MYK-INVADE-vn3.jpg'),
  ('MYK-INVADE', 'MYK-INVADE-vn4.jpg'),
  ('MYK-MATCHA', 'MYK-MATCHA-vn2.jpg'),
  ('MYK-MATCHA', 'MYK-MATCHA-vn3.jpg'),
  ('MYK-MILK-DROPS', 'MYK-MILK-DROPS-vn2.jpg'),
  ('MYK-MILK-DROPS', 'MYK-MILK-DROPS-vn3.jpg'),
  ('MYK-MILK-DROPS', 'MYK-MILK-DROPS-vn4.jpg'),
  ('MYK-PINK-BEACH', 'MYK-PINK-BEACH-vn2.jpg'),
  ('MYK-PINK-BEACH', 'MYK-PINK-BEACH-vn3.jpg'),
  ('MYK-PINK-BEACH', 'MYK-PINK-BEACH-vn4.jpg'),
  ('MYK-PINK-DROPS', 'MYK-PINK-DROPS-vn2.jpg'),
  ('MYK-PINK-DROPS', 'MYK-PINK-DROPS-vn3.jpg'),
  ('MYK-PINK-DROPS', 'MYK-PINK-DROPS-vn4.jpg'),
  ('MYK-SATIN-BLANC', 'MYK-SATIN-BLANC-vn2.jpg'),
  ('MYK-SATIN-BLANC', 'MYK-SATIN-BLANC-vn3.jpg'),
  ('MYK-SATIN-BLANC', 'MYK-SATIN-BLANC-vn4.jpg'),
  ('MYK-SENJA', 'MYK-SENJA-vn2.jpg'),
  ('MYK-SENJA', 'MYK-SENJA-vn3.jpg'),
  ('MYK-VANILLA-CLOUDS', 'MYK-VANILLA-CLOUDS-vn2.jpg')
),
url as (
  select t.sku,
         to_jsonb('https://gqrpzmwyfyzzxuucmikf.supabase.co/storage/v1/object/public/product-images/' || t.tep) as u,
         t.tep
  from them t
),
gop as (
  select p.id,
         coalesce(p.images, '[]'::jsonb)
           || coalesce(jsonb_agg(url.u order by url.tep)
                         filter (where not coalesce(p.images, '[]'::jsonb) @> jsonb_build_array(url.u)),
                       '[]'::jsonb) as anh_moi
  from public.products p
  join url on url.sku = p.sku
  group by p.id, p.images
)
update public.products p
   set images = gop.anh_moi
  from gop
 where p.id = gop.id
   and p.images is distinct from gop.anh_moi;

-- Kiểm tra cả 18 SKU đích. Hủy migration nếu thiếu sản phẩm hoặc sản phẩm
-- có dưới 3 ảnh, kèm SKU để xác định dòng lỗi.
do $$
declare v_loi text;
begin
  select string_agg(d.sku || case when p.id is null then ' (khong co)'
                                  else ' (' || jsonb_array_length(p.images) || ' anh)' end, ', ')
    into v_loi
  from unnest(array[
    'MYK-APHRODITE','MYK-BABY-LOVE','MYK-BLACK-OPERA','MYK-BONFIRE','MYK-CAFE-DROPS',
    'MYK-CAL-BLUE','MYK-CAL-CLUB','MYK-CAL-SIGNATURE','MYK-CARAMEL-COOKIE','MYK-ENCHANTED',
    'MYK-INVADE','MYK-MATCHA','MYK-MILK-DROPS','MYK-PINK-BEACH','MYK-PINK-DROPS',
    'MYK-SATIN-BLANC','MYK-SENJA','MYK-VANILLA-CLOUDS']) as d(sku)
  left join public.products p on p.sku = d.sku
  where p.id is null or jsonb_array_length(p.images) < 3;
  if v_loi is not null then raise exception 'ANH_CHUA_DU: %', v_loi; end if;
end $$;

insert into public.coupons (code, type, percent_off, amount_off_vnd, min_order_vnd, max_discount_vnd, starts_at, ends_at, usage_limit)
values
  ('MYKONOS10', 'percent', 10,   null,  500000, 100000, '2026-12-01 00:00:00+07', '2027-04-01 00:00:00+07', 100),
  ('GIAM50K',   'fixed',   null, 50000, 600000, null,   '2026-12-01 00:00:00+07', '2027-04-01 00:00:00+07', 100)
on conflict (code) do nothing;

commit;
