-- =====================================================================
-- Bổ sung mô tả diễn biến mùi hương, dịp dùng và cách xịt.
--
-- Bổ sung vào products.scent (0025) ba khoá, theo cách các trang nước hoa
-- (Fragrantica, Sephora, các shop nước hoa Việt) mô tả một mùi:
-- dien_bien lưu mùi ở các giai đoạn mo_dau, khi_kho và luu_lai.
-- phu_hop lưu người dùng và hoàn cảnh phù hợp.
-- cach_dung lưu số lần xịt và vị trí xịt.
-- Nội dung do nhóm viết dựa trên tháp hương mykonos.vn (0025), là cảm nhận
-- tham khảo, không phải mô tả chính thức của hãng. Ghi đè đúng ba khoá này
-- (||), các khoá cũ giữ nguyên. Chạy lại cho cùng kết quả.
-- =====================================================================
begin;

select 1 from public.products where sku like 'MYK-%' for update;

with them(sku, bo_sung) as (values
  ('MYK-INVADE', '{"dien_bien":{"mo_dau":"Mở màn bằng vị cay tê của tiêu hồng quyện cùng oải hương và bách xù, sắc nét, hơi hăng như một làn gió lạnh.","khi_kho":"Sau khoảng nửa giờ, quế và caramel kéo mùi sang hướng ấm, ngọt nhẹ; cashmeran làm nền mềm như vải len.","luu_lai":"Cuối ngày chỉ còn hổ phách và vani Madagascar trên lớp gỗ khô, trầm, ấm và bám da rất lâu."},"phu_hop":"Hợp người thích mùi nam tính, cá tính mạnh, từ 22 tuổi trở lên; dùng tốt trong phòng máy lạnh hoặc buổi tối.","cach_dung":"2–3 xịt ở cổ và cổ tay là đủ; tránh xịt nhiều khi trời nóng vì mùi cay ngọt dễ bị gắt."}'::jsonb),
  ('MYK-CAL-SIGNATURE', '{"dien_bien":{"mo_dau":"Quýt hồng và chanh bung ra tươi rói, chua nhẹ, cho cảm giác sạch và tỉnh táo ngay khi xịt.","khi_kho":"Vải thiều ngọt mọng hoà với hương thảo, bạch đậu khấu và oải hương; nốt hương nước giữ mùi luôn mát.","luu_lai":"Đậu tonka, gỗ tếch và cỏ hương bài để lại vệt gỗ sạch, hơi ngọt, dễ chịu đến chiều."},"phu_hop":"Unisex, hợp học sinh, sinh viên và dân văn phòng; dễ dùng cho người mới bắt đầu dùng nước hoa.","cach_dung":"Xịt buổi sáng lên áo và cổ; có thể xịt lại sau 5–6 giờ khi đi chơi ngoài trời."}'::jsonb),
  ('MYK-CAL-CLUB', '{"dien_bien":{"mo_dau":"Cam bergamot, chanh vàng và lá violet tạo lớp mở đầu xanh, sáng và rất sạch.","khi_kho":"Hoa hồng, violet và diên vĩ hiện ra mềm mại, hơi phấn, lịch sự chứ không ngọt.","luu_lai":"Gỗ hổ phách, vông vang và gỗ đàn hương khép lại bằng nền gỗ kem ấm, sang và kín đáo."},"phu_hop":"Unisex, hợp người thích phong cách lịch lãm, công sở, gặp đối tác hoặc đi tiệc nhẹ.","cach_dung":"Xịt vào gáy và ngực áo để mùi toả đều khi di chuyển; hợp cả ngày lẫn tối."}'::jsonb),
  ('MYK-CAL-BLUE', '{"dien_bien":{"mo_dau":"Bưởi và lê mọng nước gặp muối hồng, oải hương, mát lạnh như hơi biển buổi sáng.","khi_kho":"Đại hoàng chua nhẹ cùng hoa nước và hương biển giữ cảm giác trong trẻo, phóng khoáng.","luu_lai":"Rêu và gỗ mềm thêm chút caramel làm mùi tròn lại, mặn ngọt nhẹ trên da."},"phu_hop":"Hợp nam nữ trẻ, thích thể thao, du lịch biển; rất dễ dùng trong thời tiết nóng ẩm Việt Nam.","cach_dung":"Xịt nhiều hơn một chút (3–4 xịt) vì nhóm hương biển bay nhanh; xịt lên quần áo để giữ lâu hơn."}'::jsonb),
  ('MYK-BONFIRE', '{"dien_bien":{"mo_dau":"Đinh hương, nhục đậu khấu và tiêu hồng ấm cay, điểm vỏ cam và vani như ly rượu vang nóng.","khi_kho":"Gỗ hun khói và gỗ guaiac bốc lên cùng đường nâu cháy, gợi đống lửa trại đêm se lạnh.","luu_lai":"Kẹo marshmallow nướng, caramel và vani phủ lên khói gỗ, ngọt ấm và rất bám."},"phu_hop":"Unisex, hợp người thích mùi ấm, khói, bí ẩn; đặc biệt hợp mùa lạnh hoặc buổi tối.","cach_dung":"1–2 xịt là đủ vì độ toả mạnh; tránh dùng giữa trưa nắng."}'::jsonb),
  ('MYK-VANILLA-CLOUDS', '{"dien_bien":{"mo_dau":"Vani mềm như kem quyện hoa vòi voi và hoa trắng, ngọt nhưng không gắt.","khi_kho":"Kẹo marshmallow và diên vĩ làm mùi xốp, phấn nhẹ như đám mây bông.","luu_lai":"Caramel và xạ hương trắng để lại lớp vani ấm, sạch, ôm sát da."},"phu_hop":"Hợp các bạn nữ thích mùi ngọt, dễ thương; dùng được hằng ngày và khi hẹn hò.","cach_dung":"Xịt lên tóc hoặc khăn choàng để mùi vani toả nhẹ cả ngày."}'::jsonb),
  ('MYK-SENJA', '{"dien_bien":{"mo_dau":"Cà phê rang đậm, chút rượu rum và hạnh nhân, ấm và hơi đắng dễ chịu.","khi_kho":"Socola, sữa tươi và hoắc hương làm mùi mượt như ly mocha, ngọt vừa phải.","luu_lai":"Gỗ đàn hương, cỏ hương bài và một chút hồng khép lại bằng nền gỗ kem trầm ấm."},"phu_hop":"Hợp nam giới hoặc người thích mùi gourmand nam tính; hợp buổi tối, cà phê, hẹn hò.","cach_dung":"Xịt ở cổ và cổ tay; mùa nóng nên dùng buổi tối để mùi không bị ngấy."}'::jsonb),
  ('MYK-APHRODITE', '{"dien_bien":{"mo_dau":"Hoa nhài nồng hoà quế cháy và nhựa một dược, gợi cảm và có chút huyền bí.","khi_kho":"Tuyết tùng, đậu tonka và gỗ đàn hương làm mùi dày, ấm và mượt hơn.","luu_lai":"Thuốc lá, hổ phách, vani và xạ hương trắng để lại vệt nồng nàn, quyến rũ đến sáng hôm sau."},"phu_hop":"Hợp phụ nữ trưởng thành, tự tin; dùng cho tiệc tối, sự kiện, hẹn hò quan trọng.","cach_dung":"Chỉ cần 1–2 xịt vào sau tai và cổ tay; không nên dùng nơi văn phòng kín."}'::jsonb),
  ('MYK-BABY-LOVE', '{"dien_bien":{"mo_dau":"Violet, hồng và xạ hương mở ra mềm mại, phấn nhẹ như phấn em bé.","khi_kho":"Violet và hồng tiếp tục dịu dàng, sạch sẽ, không ngọt gắt.","luu_lai":"Violet và xạ hương lưu lại như mùi da sạch sau khi tắm, gần da và êm."},"phu_hop":"Hợp bạn nữ trẻ, thích phong cách nhẹ nhàng, ngây thơ; đi học, đi làm đều ổn.","cach_dung":"Có thể xịt lại 1 lần giữa ngày vì EDP lưu nhẹ hơn Extrait."}'::jsonb),
  ('MYK-PINK-BEACH', '{"dien_bien":{"mo_dau":"Kiwi, đại hoàng và tiêu hồng bật lên chua ngọt, vui tươi và mọng nước.","khi_kho":"Dưa hấu, hoa nhài và anh thảo tạo cảm giác ngày hè trên biển, mát và sáng.","luu_lai":"Gỗ đàn hương, tuyết tùng, tonka và xạ hương phấn khép lại mềm, ấm nhẹ."},"phu_hop":"Hợp bạn nữ trẻ trung, thích mùi trái cây tươi; rất hợp đi biển, dã ngoại, cà phê.","cach_dung":"Xịt lên áo và cổ trước khi ra ngoài; mùa hè có thể xịt lại buổi chiều."}'::jsonb),
  ('MYK-BLACK-OPERA', '{"dien_bien":{"mo_dau":"Vani, hoa cam và tiêu hồng mở đầu sang, ngọt ấm có điểm cay.","khi_kho":"Cam thảo, hoa nhài, hạnh nhân và cà phê đan nhau, đậm và quyến rũ như đêm nhạc kịch.","luu_lai":"Gỗ cashmere, hoắc hương và vani giữ mùi ấm, mượt, táo bạo nhưng vẫn sang."},"phu_hop":"Hợp phụ nữ thích phong cách sang trọng, nổi bật; dùng tối, tiệc, sự kiện.","cach_dung":"2 xịt ở cổ và ngực áo; kết hợp đồ màu tối sẽ rất hợp vibe mùi."}'::jsonb),
  ('MYK-CARAMEL-COOKIE', '{"dien_bien":{"mo_dau":"Bột bánh quy nướng, caramel và kẹo hạt dẻ, thơm như vừa mở hộp bánh.","khi_kho":"Sữa đặc ngọt béo gặp chút muối biển, kiểu caramel muối rất dễ gây nghiện.","luu_lai":"Vani, caramel và xạ hương trắng lưu lại ngọt ấm, sạch, không bị khé."},"phu_hop":"Hợp người thích mùi bánh kẹo, vui vẻ, ấm cúng; hợp mùa lạnh và ngày mưa.","cach_dung":"Xịt 2 lần ở cổ tay và cổ; ngày nắng nóng nên giảm còn 1 xịt."}'::jsonb),
  ('MYK-PINK-DROPS', '{"dien_bien":{"mo_dau":"Mứt dâu ngọt mọng quyện caramel và hạnh nhân, đáng yêu ngay từ đầu.","khi_kho":"Sữa tươi và hoa vòi voi làm mùi béo, mềm như sữa dâu.","luu_lai":"Hoa trắng và vani khép lại sạch, ngọt nhẹ, gần da."},"phu_hop":"Hợp bạn nữ trẻ, phong cách dễ thương, nữ tính; đi học, đi chơi ban ngày.","cach_dung":"Xịt lên tóc và áo để mùi dâu sữa toả nhẹ khi di chuyển."}'::jsonb),
  ('MYK-ENCHANTED', '{"dien_bien":{"mo_dau":"Quýt hồng mở đầu tươi sáng, ngọt chua thanh.","khi_kho":"Mẫu đơn, hoa hồng, hoa tím và quả đào nở rộ, lãng mạn và nữ tính.","luu_lai":"Diên vĩ và xạ hương để lại lớp phấn sạch, thanh lịch."},"phu_hop":"Hợp phụ nữ thích hương hoa cổ điển nhưng tươi; đi làm, hẹn hò ban ngày, đám cưới.","cach_dung":"Xịt ở cổ tay và sau tai; hợp phối cùng trang phục màu pastel."}'::jsonb),
  ('MYK-CAFE-DROPS', '{"dien_bien":{"mo_dau":"Cà phê thơm quyện hoa lan và hoa nhài, vừa tỉnh táo vừa mềm mại.","khi_kho":"Vani, caramel, đậu tonka và sữa biến mùi thành ly cà phê sữa đá béo ngậy.","luu_lai":"Hổ phách, xạ hương, gỗ và hoắc hương giữ lại nền ấm, gần gũi."},"phu_hop":"Unisex, hợp người mê cà phê, thích mùi ấm áp dễ gần; dùng hằng ngày được.","cach_dung":"2 xịt buổi sáng; hợp nhất khi trời mát hoặc trong phòng máy lạnh."}'::jsonb),
  ('MYK-MILK-DROPS', '{"dien_bien":{"mo_dau":"Hương hoa nhẹ và sữa mở ra mềm, sạch như ly sữa ấm.","khi_kho":"Sữa hoà cùng nhóm hương xanh, dịu và hoài niệm.","luu_lai":"Đậu tonka, xạ hương trắng và gỗ trắng để lại mùi da sạch, êm ái."},"phu_hop":"Unisex, hợp người thích mùi kín đáo, sạch sẽ; rất hợp văn phòng và lớp học.","cach_dung":"Có thể xịt 3 lần vì mùi êm, ít gây khó chịu cho người xung quanh."}'::jsonb),
  ('MYK-SATIN-BLANC', '{"dien_bien":{"mo_dau":"Cam bergamot, tiêu đen và táo xanh mở đầu sáng, giòn và hơi cay nhẹ.","khi_kho":"Trà hoa nhài, tuyết tùng cùng nhóm hương hoa và thủy sinh tạo cảm giác như lụa trắng mát.","luu_lai":"Hổ phách trắng, đậu tonka và vani khép lại sạch, ấm, rất tinh tế."},"phu_hop":"Unisex, hợp người thích sự thanh lịch tối giản; dùng được cả công sở lẫn buổi tối.","cach_dung":"Xịt vào cổ và cổ tay; mùi hợp với trang phục trắng, be, tông sáng."}'::jsonb),
  ('MYK-MATCHA', '{"dien_bien":{"mo_dau":"Matcha xanh hơi đắng nhẹ hiện ngay, quyện bột sữa và socola trắng.","khi_kho":"Hoa nhài làm mùi thanh hơn, như ly matcha latte có chút hương hoa.","luu_lai":"Đậu tonka và vani để lại lớp ngọt dịu, sạch, thư thái."},"phu_hop":"Unisex, hợp người thích mùi trà, nhẹ nhàng, thư giãn; dùng ban ngày, đi học, đi làm.","cach_dung":"Xịt 2–3 lần; hợp xịt lên khăn hoặc áo khoác mỏng để giữ mùi trà lâu hơn."}'::jsonb)
)
update public.products p
   set scent = p.scent || t.bo_sung
  from them t
 where p.sku = t.sku
   and p.scent is not null
   and p.scent is distinct from p.scent || t.bo_sung;

do $$
declare v_thieu text;
begin
  select string_agg(sku, ', ') into v_thieu
    from public.products
   where sku like 'MYK-%'
     and (scent is null or scent->'dien_bien'->>'mo_dau' is null
          or scent->>'phu_hop' is null or scent->>'cach_dung' is null);
  if v_thieu is not null then raise exception 'SCENT_CHUA_DU: %', v_thieu; end if;
end $$;

commit;
