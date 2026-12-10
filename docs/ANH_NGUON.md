# Nguồn ảnh sản phẩm

Ảnh sản phẩm demo lấy từ Wikimedia Commons theo giấy phép Creative Commons
hoặc thuộc phạm vi công cộng. Bảng dưới ghi công tác giả theo yêu cầu của
CC BY và CC BY-SA. Nhóm thu nhỏ ảnh còn rộng 800 px và lưu vào bucket
Supabase Storage `product-images` theo tên SKU.

| SKU | Sản phẩm | Giấy phép | Tác giả | Trang gốc |
|---|---|---|---|---|
| `DEMO-AO-001` | Áo thun cotton cổ tròn | CC BY 4.0 | (khong ghi) | [Commons](https://commons.wikimedia.org/wiki/File:T-shirt_(AM_2002.94.1.1-1).jpg) |
| `DEMO-AO-002` | Áo sơ mi vải lanh | CC BY-SA 4.0 | Modern Fellows | [Commons](https://commons.wikimedia.org/wiki/File:Button_down_dress_shirts_for_men.jpg) |
| `DEMO-QUAN-001` | Quần kaki dáng suông | CC BY-SA 2.0 | Dressed_for_summer.jpg: Ed Yourdon derivative work: Themight | [Commons](https://commons.wikimedia.org/wiki/File:Trousers-colourisolated.jpg) |
| `DEMO-GIAY-001` | Giày thể thao đế êm | CC BY-SA 4.0 | Thomas Dahlstrøm Nielsen | [Commons](https://commons.wikimedia.org/wiki/File:ECCO_BIOM_running_shoe.jpg) |
| `DEMO-GIAY-002` | Giày lười da nam | CC BY-SA 4.0 | Arun114 | [Commons](https://commons.wikimedia.org/wiki/File:Loafer_shoes_for_men.jpg) |
| `DEMO-DEP-001` | Dép quai ngang mềm | CC BY-SA 4.0 | 3steph14 | [Commons](https://commons.wikimedia.org/wiki/File:Slide_flip_flop_sandals.jpg) |
| `DEMO-TUI-001` | Túi tote vải canvas | CC BY-SA 4.0 | Jacklee. | [Commons](https://commons.wikimedia.org/wiki/File:Canvas_tote_bag_from_Books_%26_Books,_Miami,_Florida,_USA_-_20130912.jpg) |
| `DEMO-VI-001` | Ví da thủ công | CC BY-SA 4.0 | Kanbongma | [Commons](https://commons.wikimedia.org/wiki/File:Leather_wallets.jpg) |
| `DEMO-MU-001` | Mũ lưỡi trai trơn | CC BY-SA 4.0 | Solomon203 | [Commons](https://commons.wikimedia.org/wiki/File:JET_TV_black_baseball_cap_20150420.jpg) |
| `DEMO-BINH-001` | Bình giữ nhiệt 500 ml | CC BY-SA 4.0 | Migmoug | [Commons](https://commons.wikimedia.org/wiki/File:Thermos_closed_-_Thermos_ferm%C3%A9.JPG) |
| `DEMO-DEN-001` | Đèn bàn học LED | CC BY-SA 4.0 | LannyWay | [Commons](https://commons.wikimedia.org/wiki/File:Dekala_Arches%E2%84%A2_Smart_Lamp.jpg) |
| `DEMO-HOP-001` | Hộp đựng thực phẩm có nắp | CC BY 4.0 | R. Henrik Nilsson | [Commons](https://commons.wikimedia.org/wiki/File:1960s_Norwegian_Panco_Plast_Fredrikstad_plastic_kitchen_storage_container_number_192_for_dry_goods_view_1.jpg) |

## Tệp đã tải

| SKU | Tệp | Kích thước | Dung lượng |
|---|---|---|---|
| `DEMO-AO-001` | DEMO-AO-001.jpg | 800x808 | 144 KB |
| `DEMO-AO-002` | DEMO-AO-002.jpg | 800x534 | 243 KB |
| `DEMO-QUAN-001` | DEMO-QUAN-001.jpg | 800x993 | 225 KB |
| `DEMO-GIAY-001` | DEMO-GIAY-001.jpg | 800x600 | 176 KB |
| `DEMO-GIAY-002` | DEMO-GIAY-002.jpg | 800x800 | 155 KB |
| `DEMO-DEP-001` | DEMO-DEP-001.jpg | 800x1063 | 472 KB |
| `DEMO-TUI-001` | DEMO-TUI-001.jpg | 800x1067 | 273 KB |
| `DEMO-VI-001` | DEMO-VI-001.jpg | 800x672 | 338 KB |
| `DEMO-MU-001` | DEMO-MU-001.jpg | 800x800 | 267 KB |
| `DEMO-BINH-001` | DEMO-BINH-001.jpg | 800x800 | 288 KB |
| `DEMO-DEN-001` | DEMO-DEN-001.jpg | 800x800 | 184 KB |
| `DEMO-HOP-001` | DEMO-HOP-001.jpg | 800x784 | 134 KB |

## Ảnh nào còn chưa khớp hẳn

Wikimedia Commons chủ yếu lưu ảnh tư liệu, nên một số ảnh chưa phù hợp để
minh họa sản phẩm trong gian hàng.

| SKU | Vấn đề |
|---|---|
| `DEMO-AO-001` | Áo thun hiện vật bảo tàng, màu vàng, có thước đo nằm cạnh. Biến thể trong DB ghi màu Trắng. |
| `DEMO-AO-002` | Cả giá treo nhiều áo sơ mi, không phải một chiếc. |
| `DEMO-VI-001` | Ví da thủ công treo trên dây, hoa văn đỏ đen. Đã đổi tên sản phẩm cho khớp. |
| `DEMO-HOP-001` | Một hộp nhựa đặt trên tảng đá cạnh hồ. Đã đổi tên từ "Bộ ba hộp" thành một hộp. |

Thay riêng từng tấm bằng cách ghi đè tệp cùng tên trong bucket `product-images`:

```powershell
C:devsupabaseinsupabase.exe storage cp "C:duongdananh-moi.jpg" ss:///product-images/DEMO-VI-001.jpg --remote --experimental
```

URL trong cơ sở dữ liệu giữ nguyên nên không cần chạy lại migration. Dùng đường dẫn nguồn tương đối từ gốc repo vì CLI hiểu `C:` là tiền tố URL và báo “Unsupported operation”.

## Chọn lại ảnh ngày 08/12/2026 (migration 0018)

Migration `20261208000018_chon_lai_anh_san_pham.sql` cập nhật `images` và
`thumbnail_url` cho 12 sản phẩm để mỗi bộ ảnh chỉ chụp một món. App lọc URL
trùng ở `product_controller.dart`.

Tệp ảnh bổ sung

| SKU | Tệp | Kích thước | Giấy phép | Trang gốc |
|---|---|---|---|---|
| `DEMO-AO-002` | DEMO-AO-002-v2.jpg, DEMO-AO-002-v2-2.jpg (trang 1 và 2) | 960x1233 | Public domain (qua DPLA) | Commons, tệp "White linen shirt - DPLA - 98a0086f55b5e7cbbdc779ee97df5beb" (trang 1, 2) |

Ngày 08/12/2026, cả 15 URL ảnh trong migration trả HTTP 200. Hai tệp ảnh áo sơ mi
khớp từng byte với tệp trong `build/anh_upload/`.

Các tệp có hậu tố `-2` đến `-5`, như `DEMO-AO-001-5.jpg`, cũng lấy từ Wikimedia
Commons. Cần bổ sung ghi công cho từng tệp nếu dùng lại ảnh CC BY hoặc CC BY-SA.

Ba ảnh còn hạn chế là hộp trên tảng đá (`DEMO-HOP-001`), ví treo ở sạp
(`DEMO-VI-001`) và túi đen có logo (`DEMO-TUI-001`).

---

# Ảnh nước hoa Mykonos (migration 0019, 08/12/2026)

Cửa hàng bán 18 dòng nước hoa Mykonos. Các sản phẩm `DEMO-*` được ẩn bằng
`is_active = false` để giữ tham chiếu từ các đơn đã đặt.

Nhóm đối chiếu danh mục ngày 08/12/2026 theo hai nguồn.

- mykonos.vn (nhà phân phối chính thức tại Việt Nam, Công ty CP 9Dragons
  Distribution) cung cấp danh sách dòng đang bán, giá bán, giá gốc và nhóm Nam/Nữ/Unisex.
- officialmykonos.com cung cấp ảnh gốc.

Chai Crema Latte và Berry Caramel Pancake thiếu ảnh trên trang hãng. Sansa chỉ
có ảnh chung của bộ mini. Túi canvas nằm ngoài danh mục nước hoa. Mỗi dòng chỉ
được xếp vào một nhóm chính.

Ảnh thuộc bản quyền Mykonos. Theo thống nhất ngày 08/12/2026, nhóm chỉ dùng ảnh
trong đồ án môn học và giữ APK cùng repo trong phạm vi nhóm.
Nếu Mykonos yêu cầu gỡ, xoá các tệp `MYK-*` trong bucket `product-images`.

Ảnh tải từ CDN của trang hãng (`cdn.shopify.com/.../files/<tên tệp>?width=800`), lưu
thành `MYK-<KEY>.jpg` (ảnh nền trắng, dùng làm ảnh đại diện) và `MYK-<KEY>-2.jpg` (ảnh bối
cảnh hoặc hộp). Bỏ ảnh thứ hai của Aphrodite, Enchanted, California Signature vì đó là
chai 100 ml kiểu dáng khác, trong khi ở VN chỉ bán 50 ml.

| SKU | Tệp gốc trên trang hãng (ảnh 1, ảnh 2) |
|---|---|
| `MYK-INVADE` | invade_50ml_sku_1.jpg, invade_50ml_sku_1_1.jpg |
| `MYK-CAL-BLUE` | california_blue_50ml_sku-2.jpg, calif_blue_50ml_sku_2.jpg |
| `MYK-CAL-CLUB` | californiaclub50mlsku_2.jpg, califclub50ml2.jpg |
| `MYK-APHRODITE` | aphrodite50mlsku-2.jpg, (không dùng) |
| `MYK-SENJA` | senja50mlsku-2_8a77877d-a86f-419d-bf8d-92e50305e7ce.jpg, senja50ml2_9f83f39a-1bd8-44bc-9641-c0a7ffb97c04.jpg |
| `MYK-VANILLA-CLOUDS` | vanillaclouds50mlsku-2.jpg, vanillaclouds50ml2.jpg |
| `MYK-PINK-BEACH` | pinkbeach50mlsku-2_ad3fb979-faa2-4067-ad9b-5ef3ae76d76c.jpg, pinkbeach50ml2_3732e4c0-d9f8-4c3f-8f5e-34caa5147baf.jpg |
| `MYK-PINK-DROPS` | pinkdrops50mlsku-2.jpg, pinkdrops50ml2.jpg |
| `MYK-ENCHANTED` | enchanted_50ml_sku-2.jpg, (không dùng) |
| `MYK-BABY-LOVE` | babylove50mlsku-2.jpg, babylove50ml2_3.jpg |
| `MYK-SATIN-BLANC` | satinblanc100mlsku_2.jpg, Satinblanc100ml5.jpg |
| `MYK-CAL-SIGNATURE` | california_og_50ml_sku-2_1.jpg, (không dùng) |
| `MYK-BONFIRE` | bonfire_vanilla_50ml_sku_1.jpg, bonfire_vanilla_50ml_sku_2_1.jpg |
| `MYK-BLACK-OPERA` | black_opera_100ml_sku.jpg, Black_Opera_1.jpg |
| `MYK-CARAMEL-COOKIE` | caramel_fudge_cookie_50ml_sku_1.jpg, caramel_fudge_cookie_2_1.jpg |
| `MYK-CAFE-DROPS` | cafedrops50mlsku-2_8dd91905-d169-4d91-9c33-6ea4ac4e1953.jpg, cafedrops50ml2_19044487-bdc8-4d21-bbf3-f2a8ee68f718.jpg |
| `MYK-MILK-DROPS` | milkdrops50mlsku-2.jpg, milkdrops50ml2.jpg |
| `MYK-MATCHA` | matchalatte50mlsku-2.jpg, matchalatte50ml3.jpg |

## Ảnh chai 100 ml (migration 0020, 08/12/2026)

Bốn dòng có biến thể 50 ml / 100 ml dùng thêm ảnh chai 100 ml, cùng nguồn trang hãng và
cùng giới hạn "chỉ dùng cho học tập" như trên. Chai 100 ml có kiểu dáng khác chai 50 ml.

| Tệp | Tệp gốc trên trang hãng |
|---|---|
| `MYK-CAL-BLUE-100.jpg` | california_blue_100ml_sku_bcaa2729-255e-41f6-9573-4c2cd3af6cc9.jpg |
| `MYK-CAL-SIGNATURE-100.jpg` | california_og_100ml_sku-2.jpg |
| `MYK-ENCHANTED-100.jpg` | enchanted_100ml_sku_1.jpg |
| `MYK-APHRODITE-100.jpg` | aphrodite_100ml_sku_fda14724-b7b5-4a0a-8d8b-101b23289458.jpg |

Giá 750.000 ₫ cho chai 100 ml là giá demo. mykonos.vn chỉ bán chai 50 ml của bốn dòng này.

## Bổ sung 10/12/2026 (migration 0023)

Nhóm lấy thêm 41 ảnh hộp, ảnh bối cảnh và tháp hương qua `/<handle>.json` của
mykonos.vn và CDN `bizweb.dktcdn.net`. Ảnh được chuyển sang JPG rộng 800 px, nền trắng,
rồi lưu vào `product-images` theo tên `MYK-<KEY>-vn<i>.jpg`. Tệp gốc nằm trong
`build/anh_mykonos_vn/`.

Nhóm bỏ banner tặng túi, ảnh hướng dẫn có người mẫu, ảnh thông báo đổi hộp Bonfire
và ảnh chai nền trắng trùng với ảnh đang dùng. Mỗi sản phẩm có từ 3 đến 6 ảnh.

Ảnh thuộc bản quyền Mykonos và chỉ dùng trong đồ án môn học. Không đăng repo
công khai hoặc phát hành APK rộng rãi khi còn dùng các ảnh này.
