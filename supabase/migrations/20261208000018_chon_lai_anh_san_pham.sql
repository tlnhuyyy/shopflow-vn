-- =====================================================================
-- Chọn ảnh theo đúng sản phẩm và biến thể.
-- ---------------------------------------------------------------------
-- Mỗi bộ ảnh dùng ảnh của cùng một món và khớp màu, chất liệu đang bán.
-- Dùng một ảnh nếu thiếu góc chụp phù hợp. ÁO-001 và GIÀY-001 bán màu Trắng,
-- TÚI-001 bán màu Kem và Đen, GIÀY-002 có khóa kim loại, BÌNH-001 là inox.
-- Giữ URL cho ảnh có sẵn. Tệp thay thế dùng đường dẫn có hậu tố `-v2`.
--   4. `images` vẫn chứa ảnh đại diện ở phần tử đầu (quy ước của 0013);
--      `thumbnail_url` = phần tử đầu. Flutter đã khử trùng URL (product_controller).
--
-- Chỉ cập nhật images và thumbnail_url. IS DISTINCT FROM bỏ qua dòng
-- đã có đúng bộ ảnh khi chạy lại.
-- Ghi công tác giả/giấy phép: docs/ANH_NGUON.md.
-- =====================================================================
begin;

create temp table _anh_moi (sku text primary key, urls jsonb not null) on commit drop;

insert into _anh_moi (sku, urls) values
  -- Áo thun trắng trơn, nền trắng, khớp biến thể Trắng/M và Trắng/L.
  ('DEMO-AO-001',   '["https://gqrpzmwyfyzzxuucmikf.supabase.co/storage/v1/object/public/product-images/DEMO-AO-001-5.jpg"]'),
  -- Áo sơ mi vải lanh, mặt trước và mặt sau, nền trơn.
  -- Public Domain, "White linen shirt - DPLA - 98a0086f55b5e7cbbdc779ee97df5beb"
  -- (page 1, page 2).
  ('DEMO-AO-002',   '["https://gqrpzmwyfyzzxuucmikf.supabase.co/storage/v1/object/public/product-images/DEMO-AO-002-v2.jpg","https://gqrpzmwyfyzzxuucmikf.supabase.co/storage/v1/object/public/product-images/DEMO-AO-002-v2-2.jpg"]'),
  -- Quần kaki màu be trải phẳng.
  ('DEMO-QUAN-001', '["https://gqrpzmwyfyzzxuucmikf.supabase.co/storage/v1/object/public/product-images/DEMO-QUAN-001-2.jpg"]'),
  -- Giày thể thao trắng, nền trắng, khớp biến thể Trắng/40 và Trắng/41.
  ('DEMO-GIAY-001', '["https://gqrpzmwyfyzzxuucmikf.supabase.co/storage/v1/object/public/product-images/DEMO-GIAY-001-5.jpg"]'),
  -- Giày lười da có khóa kim loại.
  ('DEMO-GIAY-002', '["https://gqrpzmwyfyzzxuucmikf.supabase.co/storage/v1/object/public/product-images/DEMO-GIAY-002.jpg"]'),
  -- Dép quai ngang (slide). Bỏ toàn bộ dép xỏ ngón và tất.
  ('DEMO-DEP-001',  '["https://gqrpzmwyfyzzxuucmikf.supabase.co/storage/v1/object/public/product-images/DEMO-DEP-001.jpg"]'),
  -- Hai màu đang bán: Kem (ảnh 1) rồi Đen (ảnh 3). Bỏ túi xách cứng.
  ('DEMO-TUI-001',  '["https://gqrpzmwyfyzzxuucmikf.supabase.co/storage/v1/object/public/product-images/DEMO-TUI-001.jpg","https://gqrpzmwyfyzzxuucmikf.supabase.co/storage/v1/object/public/product-images/DEMO-TUI-001-3.jpg"]'),
  -- Ví da có hoa văn khâu tay.
  ('DEMO-VI-001',   '["https://gqrpzmwyfyzzxuucmikf.supabase.co/storage/v1/object/public/product-images/DEMO-VI-001.jpg"]'),
  -- Mũ lưỡi trai trơn xanh navy, nền trắng. Ảnh -4 trùng hình với -2 nên bỏ.
  ('DEMO-MU-001',   '["https://gqrpzmwyfyzzxuucmikf.supabase.co/storage/v1/object/public/product-images/DEMO-MU-001-2.jpg"]'),
  -- Bình inox có nắp kiêm cốc.
  ('DEMO-BINH-001', '["https://gqrpzmwyfyzzxuucmikf.supabase.co/storage/v1/object/public/product-images/DEMO-BINH-001-4.jpg"]'),
  -- Đèn LED trắng chụp từ hai góc.
  ('DEMO-DEN-001',  '["https://gqrpzmwyfyzzxuucmikf.supabase.co/storage/v1/object/public/product-images/DEMO-DEN-001-4.jpg","https://gqrpzmwyfyzzxuucmikf.supabase.co/storage/v1/object/public/product-images/DEMO-DEN-001-5.jpg"]'),
  -- Hộp nhựa bảo quản thực phẩm.
  ('DEMO-HOP-001',  '["https://gqrpzmwyfyzzxuucmikf.supabase.co/storage/v1/object/public/product-images/DEMO-HOP-001.jpg"]');

-- Chặn trước khi ghi: đủ 12 SKU, SKU nào cũng có sản phẩm, không mảng rỗng.
do $$
declare
  v_so_sku   int;
  v_khop     int;
  v_rong     int;
begin
  select count(*) into v_so_sku from _anh_moi;
  select count(*) into v_khop from _anh_moi a join public.products p on p.sku = a.sku;
  select count(*) into v_rong from _anh_moi where jsonb_typeof(urls) <> 'array' or jsonb_array_length(urls) = 0;
  if v_so_sku <> 12 or v_khop <> 12 or v_rong <> 0 then
    raise exception '0018: bang anh sai — % SKU, % khop san pham, % mang rong (can 12/12/0)',
      v_so_sku, v_khop, v_rong;
  end if;
end $$;

update public.products p
   set images        = a.urls,
       thumbnail_url = a.urls ->> 0
  from _anh_moi a
 where p.sku = a.sku
   and (p.images is distinct from a.urls
        or p.thumbnail_url is distinct from (a.urls ->> 0));

commit;
