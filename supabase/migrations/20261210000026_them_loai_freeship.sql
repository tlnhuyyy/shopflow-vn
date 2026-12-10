-- =====================================================================
-- Thêm freeship vào enum discount_type.
--
-- Tách riêng vì giá trị enum mới chỉ dùng được sau khi giao dịch thêm nó đã
-- commit. Ràng buộc, hàm tính tiền và mã mẫu nằm ở 0027.
-- =====================================================================
alter type public.discount_type add value if not exists 'freeship';
