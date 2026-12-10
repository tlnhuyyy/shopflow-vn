# Giao diện cửa hàng

Giao diện dùng theme Material 3, token dùng chung và các widget trong `lib/common/widgets/app/`. Các màn hình có thể dùng bộ widget này khi chuyển sang theme chung.

## Token và theme

| Token | Quy ước |
|---|---|
| Khoảng cách | `AppInsets.of(context)` dùng `xs/sm/md/lg/xl/xxl` tương ứng 4/8/12/16/24/32 dp. Cạnh ngắn từ 800 dp nhân 1,1×, từ 1.000 dp nhân 1,2×. Theme toàn cục dùng `const AppInsets()`. |
| Bo góc | `AppCorners.sm/md/lg/xl` tương ứng 4/8/12/16 dp. |
| Chuyển động | `AppTimes.fast/med/slow/pageTransition` tương ứng 150/250/450/300 ms. Shimmer lặp mỗi 1.200 ms. |
| Raleway | Dùng cho nội dung, nút, nhãn, tên sản phẩm trong danh sách và giá thường hoặc giá giảm. |
| YesevaOne | Dùng cho tiêu đề lớn, tên ở chi tiết và tổng tiền. Chi tiết dùng `headlineLarge`, tổng tiền dùng `AppPriceRole.total`. |
| Màu thương hiệu | `ColorScheme.fromSeed` tạo màu sáng và tối từ `TColors.primary`. |
| Giá và trạng thái | `AppPalette` giữ màu giá, màu giảm giá và cặp màu nền/chữ theo theme cho từng trạng thái đơn. |

Sau khi khởi tạo Supabase, `main.dart` tải `app_config.app_color`. `app.dart` đọc `TAppTheme.lightTheme` và `TAppTheme.darkTheme` qua `theme.dart`. Lượt đọc đầu sau khi seed đổi sẽ dựng lại hai theme. Widget lấy màu giao diện từ `Theme.of(context).colorScheme` và màu timeline từ `AppPalette.status`.

## Chữ tiếng Việt

Kiểm tra cmap với bảy ký tự `ả` U+1EA3, `ặ` U+1EB7, `ễ` U+1EC5, `ơ` U+01A1, `ư` U+01B0, `ỵ` U+1EF5 và `đ` U+0111. Cột số mã đếm mục ánh xạ trong cmap.

| Font | Số mã trong cmap | Ghi nhận ban đầu | Kết quả đọc file |
|---|---:|---|---|
| Poppins | 469 | 20 file, thiếu cả 7 ký tự mẫu | 18 TTF trong repo, có `đ`, thiếu 6 ký tự còn lại |
| Raleway Regular, Medium, Bold, ExtraBold | 936 | Đủ 7 ký tự | Đủ cả 7 ở từng file |
| Raleway Italic | 919 | Đủ 7 ký tự | Đủ cả 7 |
| YesevaOne Regular | 652 | Đủ 7 ký tự | Đủ cả 7 |
| CinzelDecorative (Wonderous) | 350 | Thiếu ký tự | Có `đ`, thiếu 6 ký tự còn lại |
| TenorSans (Wonderous) | 475 | Thiếu ký tự | Có `đ`, thiếu 6 ký tự còn lại |

Với font mới, kiểm cmap ở từng weight và kiểu chữ được đóng gói, sau đó xem dấu ở cỡ chữ thật. Poppins vẫn được khai báo cho màn gọi đích danh font. Khi cập nhật các màn đó, dùng kiểu chữ trong theme chung.

## Widget dùng chung

Import `package:online_shop/common/widgets/app/app_widgets.dart`.

| Widget | Cách dùng |
|---|---|
| `AppButton` | Chọn primary, secondary hoặc text. `loading: true` hiện tiến trình và chặn bấm lại. |
| `AppProductCard` | Truyền tên, URL ảnh, giá nguyên theo đồng và giá gốc nếu có. Chọn bố cục dọc hoặc ngang. Khi xếp lưới cần chiều rộng hữu hạn và đủ chỗ cho chữ, kể cả khi tăng cỡ chữ hệ thống. |
| `AppPriceText` | `AppPriceText(1250000)` hiện `1.250.000 ₫`. Chọn `regular`, `discount`, `previous` hoặc `total`. |
| `AppStatusChip` | Đọc dữ liệu qua `AppOrderStatus.fromCode(code)`. Hàm trả `null` khi gặp mã lạ. Timeline có thể dùng palette trực tiếp. |
| `AppSectionHeading`, `AppEmptyState` | Nếu có hành động, truyền nhãn và callback. |
| `AppShimmerBox` | Truyền kích thước hoặc cho vào khung có kích thước xác định. Khi bật giảm chuyển động, shimmer dùng nền tĩnh. |
| `AppCurvedClip`, `AppBackdrop` | Cắt cạnh dưới thành cung cong hoặc phủ panel làm mờ theo bo góc. |
| `AppListEndFade` | Bọc danh sách có viewport hữu hạn. Gradient đi theo `AxisDirection`. Bật tắt bằng `visible`. |
| `AppScrollScale` | Bọc item có offset và chiều dài xác định theo trục cuộn. Nếu item đều nhau, offset bằng padding đầu danh sách cộng chỉ số nhân bước item, tính cả separator. Tỉ lệ bằng 1 gần tâm và giảm tới `minScale` khi ra xa. |
| `AppTransitions` | `fade` và `rise` dùng cho widget. `page<T>` tạo route cho `Navigator`. Preset đọc tùy chọn giảm chuyển động. |
| `BlendMask`, `GradientContainer` | `BlendMask` bỏ hiệu ứng với child cần compositing layer riêng. Lớp gradient cho phép chạm xuyên qua. |

| Mã trạng thái | Nhãn |
|---|---|
| `pending_payment` | Chờ thanh toán |
| `confirmed` | Đã xác nhận |
| `packing` | Đang đóng gói |
| `shipping` | Đang giao |
| `delivered` | Đã giao |
| `completed` | Hoàn tất |
| `cancelled` | Đã hủy |

## Nguồn Wonderous

Cách xếp token tham khảo `styles.dart`, `colors.dart` và `wonders_color_extensions.dart`. Hai file port là `blend_mask.dart` và `gradient_container.dart`.

`curved_clippers.dart`, `list_gradient.dart`, `static_text_scale.dart`, `app_backdrop.dart`, `scaling_list_item.dart` và `opening_card.dart` của Wonderous import `common_libs.dart`, file export Provider, GoRouter và state của dự án đó. Backdrop gốc dùng `settingsLogic`, scaling item dùng `global_coords_builder.dart`, opening card dùng `measurable_widget.dart`. Các widget cung cong, backdrop, fade và scroll scale trong repo dùng API Flutter.

### Giấy phép của hai file port

```text
MIT License

Copyright (c) 2022 gskinner.com

Permission is hereby granted, free of charge, to any person obtaining a copy of this software and associated documentation files (the "Software"), to deal in the Software without restriction, including without limitation the rights to use, copy, modify, merge, publish, distribute, sublicense, and/or sell copies of the Software, and to permit persons to whom the Software is furnished to do so, subject to the following conditions:

The above copyright notice and this permission notice shall be included in all copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM, OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE SOFTWARE.
```

## Kiểm trên Flutter SDK

1. Chạy `flutter pub get`, xem bản `flutter_animate` được resolve và cập nhật lockfile. Chạy `dart analyze`, `flutter test` rồi build.
2. Đối chiếu AppBarTheme và InputDecorationTheme ở hai file theme app bar và text field với Flutter SDK của nhóm. Constructor `ThemeData` dùng dạng tương thích với code hiện tại.
3. Thử theme sáng/tối, đổi seed qua `app_color`, kiểm ảnh đang tải và lỗi ảnh. Xem bảy nhãn trạng thái, giá VND, chế độ giảm chuyển động và bố cục khi tăng cỡ chữ. Có thể thử chữ có dấu bằng “Áo thun”, “Giỏ hàng” và “Thanh toán”.

Tài liệu giao diện ban đầu được ghi trước khi chạy build.
