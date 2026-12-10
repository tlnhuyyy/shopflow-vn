begin;

-- Giữ cùng cách tạo bucket avatars; ảnh danh mục cần xem được cả khi chưa đăng nhập.
insert into storage.buckets (id, name, public) values ('product-images', 'product-images', true)
on conflict (id) do nothing;

-- PostgreSQL không có CREATE POLICY IF NOT EXISTS; chỉ bỏ qua lỗi trùng policy
-- để chạy lại an toàn mà không che lỗi quyền hay lỗi cú pháp. Quyền ghi dành cho service key.
do $$
begin
  create policy product_images_select_public on storage.objects for select to anon, authenticated
  using (bucket_id = 'product-images');
exception when duplicate_object then
  null;
end $$;

-- Chỉ có một ảnh thật cho mỗi SKU; bỏ URL chi tiết cũ để ứng dụng không tải ảnh không tồn tại.
with anh as (
  select d.sku,
    'https://gqrpzmwyfyzzxuucmikf.supabase.co/storage/v1/object/public/product-images/' || d.sku || '.jpg' as url
  from (values
    ('DEMO-AO-001'),
    ('DEMO-AO-002'),
    ('DEMO-QUAN-001'),
    ('DEMO-GIAY-001'),
    ('DEMO-GIAY-002'),
    ('DEMO-DEP-001'),
    ('DEMO-TUI-001'),
    ('DEMO-VI-001'),
    ('DEMO-MU-001'),
    ('DEMO-BINH-001'),
    ('DEMO-DEN-001'),
    ('DEMO-HOP-001')
  ) as d(sku)
)
update public.products p
set thumbnail_url = a.url, images = jsonb_build_array(a.url)
from anh a
where p.sku = a.sku
  and (p.thumbnail_url is distinct from a.url
    or p.images is distinct from jsonb_build_array(a.url));

-- Tên và mô tả phải khớp ảnh thật; để trigger tự dựng search_text nhằm giữ tìm kiếm nhất quán.
-- So sánh trước khi ghi để lần chạy lại không phát sinh cập nhật thừa.
update public.products p
set title = d.title, description = d.description
from (values
  ('DEMO-GIAY-002', 'Giày lười da nam', 'Giày lười da, khóa kim loại, đế cao su mềm, mang đi làm hoặc dạo phố.'),
  ('DEMO-VI-001', 'Ví da thủ công', 'Ví da khâu tay, hoa văn thủ công, có ngăn tiền và ngăn thẻ.'),
  ('DEMO-HOP-001', 'Hộp đựng thực phẩm có nắp', 'Hộp nhựa có nắp gài kín, dùng bảo quản thực phẩm trong tủ lạnh.')
) as d(sku, title, description)
where p.sku = d.sku
  and (p.title is distinct from d.title or p.description is distinct from d.description);

commit;
