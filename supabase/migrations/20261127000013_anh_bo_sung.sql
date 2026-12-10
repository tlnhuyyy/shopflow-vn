-- Ảnh bổ sung từ Wikimedia Commons, theo giấy phép tự do (CC BY, CC BY-SA, CC0 hoặc phạm vi công cộng).
-- Đã kiểm 47/47 URL trả HTTP 200, content-type image/* và đúng kích thước tệp gốc.
-- Giấy phép và tác giả từng ảnh: docs/ANH_NGUON.md.
begin;

-- Giữ ảnh đại diện hiện tại ở đầu, tiếp theo là ảnh bổ sung theo thứ tự -2, -3, -4, -5.
-- DEMO-MU-001 chỉ có ba ảnh bổ sung (-2, -3, -4).
-- Dựng lại mảng đầy đủ để chạy lại không nhân đôi ảnh; không thay đổi thumbnail_url.
with anh_bo_sung (sku, images) as (
  values
    ('DEMO-AO-001', jsonb_build_array(
      'https://gqrpzmwyfyzzxuucmikf.supabase.co/storage/v1/object/public/product-images/DEMO-AO-001-2.jpg',
      'https://gqrpzmwyfyzzxuucmikf.supabase.co/storage/v1/object/public/product-images/DEMO-AO-001-3.jpg',
      'https://gqrpzmwyfyzzxuucmikf.supabase.co/storage/v1/object/public/product-images/DEMO-AO-001-4.png',
      'https://gqrpzmwyfyzzxuucmikf.supabase.co/storage/v1/object/public/product-images/DEMO-AO-001-5.jpg'
    )),
    ('DEMO-AO-002', jsonb_build_array(
      'https://gqrpzmwyfyzzxuucmikf.supabase.co/storage/v1/object/public/product-images/DEMO-AO-002-2.jpg',
      'https://gqrpzmwyfyzzxuucmikf.supabase.co/storage/v1/object/public/product-images/DEMO-AO-002-3.jpg',
      'https://gqrpzmwyfyzzxuucmikf.supabase.co/storage/v1/object/public/product-images/DEMO-AO-002-4.jpg',
      'https://gqrpzmwyfyzzxuucmikf.supabase.co/storage/v1/object/public/product-images/DEMO-AO-002-5.jpg'
    )),
    ('DEMO-BINH-001', jsonb_build_array(
      'https://gqrpzmwyfyzzxuucmikf.supabase.co/storage/v1/object/public/product-images/DEMO-BINH-001-2.jpg',
      'https://gqrpzmwyfyzzxuucmikf.supabase.co/storage/v1/object/public/product-images/DEMO-BINH-001-3.jpg',
      'https://gqrpzmwyfyzzxuucmikf.supabase.co/storage/v1/object/public/product-images/DEMO-BINH-001-4.jpg',
      'https://gqrpzmwyfyzzxuucmikf.supabase.co/storage/v1/object/public/product-images/DEMO-BINH-001-5.jpg'
    )),
    ('DEMO-DEN-001', jsonb_build_array(
      'https://gqrpzmwyfyzzxuucmikf.supabase.co/storage/v1/object/public/product-images/DEMO-DEN-001-2.jpg',
      'https://gqrpzmwyfyzzxuucmikf.supabase.co/storage/v1/object/public/product-images/DEMO-DEN-001-3.png',
      'https://gqrpzmwyfyzzxuucmikf.supabase.co/storage/v1/object/public/product-images/DEMO-DEN-001-4.jpg',
      'https://gqrpzmwyfyzzxuucmikf.supabase.co/storage/v1/object/public/product-images/DEMO-DEN-001-5.jpg'
    )),
    ('DEMO-DEP-001', jsonb_build_array(
      'https://gqrpzmwyfyzzxuucmikf.supabase.co/storage/v1/object/public/product-images/DEMO-DEP-001-2.jpg',
      'https://gqrpzmwyfyzzxuucmikf.supabase.co/storage/v1/object/public/product-images/DEMO-DEP-001-3.jpg',
      'https://gqrpzmwyfyzzxuucmikf.supabase.co/storage/v1/object/public/product-images/DEMO-DEP-001-4.jpg',
      'https://gqrpzmwyfyzzxuucmikf.supabase.co/storage/v1/object/public/product-images/DEMO-DEP-001-5.jpg'
    )),
    ('DEMO-GIAY-001', jsonb_build_array(
      'https://gqrpzmwyfyzzxuucmikf.supabase.co/storage/v1/object/public/product-images/DEMO-GIAY-001-2.jpg',
      'https://gqrpzmwyfyzzxuucmikf.supabase.co/storage/v1/object/public/product-images/DEMO-GIAY-001-3.jpg',
      'https://gqrpzmwyfyzzxuucmikf.supabase.co/storage/v1/object/public/product-images/DEMO-GIAY-001-4.jpg',
      'https://gqrpzmwyfyzzxuucmikf.supabase.co/storage/v1/object/public/product-images/DEMO-GIAY-001-5.jpg'
    )),
    ('DEMO-GIAY-002', jsonb_build_array(
      'https://gqrpzmwyfyzzxuucmikf.supabase.co/storage/v1/object/public/product-images/DEMO-GIAY-002-2.png',
      'https://gqrpzmwyfyzzxuucmikf.supabase.co/storage/v1/object/public/product-images/DEMO-GIAY-002-3.jpg',
      'https://gqrpzmwyfyzzxuucmikf.supabase.co/storage/v1/object/public/product-images/DEMO-GIAY-002-4.jpg',
      'https://gqrpzmwyfyzzxuucmikf.supabase.co/storage/v1/object/public/product-images/DEMO-GIAY-002-5.jpg'
    )),
    ('DEMO-HOP-001', jsonb_build_array(
      'https://gqrpzmwyfyzzxuucmikf.supabase.co/storage/v1/object/public/product-images/DEMO-HOP-001-2.jpg',
      'https://gqrpzmwyfyzzxuucmikf.supabase.co/storage/v1/object/public/product-images/DEMO-HOP-001-3.jpg',
      'https://gqrpzmwyfyzzxuucmikf.supabase.co/storage/v1/object/public/product-images/DEMO-HOP-001-4.jpg',
      'https://gqrpzmwyfyzzxuucmikf.supabase.co/storage/v1/object/public/product-images/DEMO-HOP-001-5.jpg'
    )),
    ('DEMO-MU-001', jsonb_build_array(
      'https://gqrpzmwyfyzzxuucmikf.supabase.co/storage/v1/object/public/product-images/DEMO-MU-001-2.jpg',
      'https://gqrpzmwyfyzzxuucmikf.supabase.co/storage/v1/object/public/product-images/DEMO-MU-001-3.jpg',
      'https://gqrpzmwyfyzzxuucmikf.supabase.co/storage/v1/object/public/product-images/DEMO-MU-001-4.png'
    )),
    ('DEMO-QUAN-001', jsonb_build_array(
      'https://gqrpzmwyfyzzxuucmikf.supabase.co/storage/v1/object/public/product-images/DEMO-QUAN-001-2.jpg',
      'https://gqrpzmwyfyzzxuucmikf.supabase.co/storage/v1/object/public/product-images/DEMO-QUAN-001-3.png',
      'https://gqrpzmwyfyzzxuucmikf.supabase.co/storage/v1/object/public/product-images/DEMO-QUAN-001-4.jpg',
      'https://gqrpzmwyfyzzxuucmikf.supabase.co/storage/v1/object/public/product-images/DEMO-QUAN-001-5.jpg'
    )),
    ('DEMO-TUI-001', jsonb_build_array(
      'https://gqrpzmwyfyzzxuucmikf.supabase.co/storage/v1/object/public/product-images/DEMO-TUI-001-2.jpg',
      'https://gqrpzmwyfyzzxuucmikf.supabase.co/storage/v1/object/public/product-images/DEMO-TUI-001-3.jpg',
      'https://gqrpzmwyfyzzxuucmikf.supabase.co/storage/v1/object/public/product-images/DEMO-TUI-001-4.jpg',
      'https://gqrpzmwyfyzzxuucmikf.supabase.co/storage/v1/object/public/product-images/DEMO-TUI-001-5.png'
    )),
    ('DEMO-VI-001', jsonb_build_array(
      'https://gqrpzmwyfyzzxuucmikf.supabase.co/storage/v1/object/public/product-images/DEMO-VI-001-2.jpg',
      'https://gqrpzmwyfyzzxuucmikf.supabase.co/storage/v1/object/public/product-images/DEMO-VI-001-3.jpg',
      'https://gqrpzmwyfyzzxuucmikf.supabase.co/storage/v1/object/public/product-images/DEMO-VI-001-4.jpg',
      'https://gqrpzmwyfyzzxuucmikf.supabase.co/storage/v1/object/public/product-images/DEMO-VI-001-5.jpg'
    ))
)
update public.products p
set images = jsonb_build_array(p.thumbnail_url) || a.images
from anh_bo_sung a
where p.sku = a.sku
  and p.images is distinct from (jsonb_build_array(p.thumbnail_url) || a.images);

commit;
