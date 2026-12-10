# ShopFlow VN

ShopFlow VN là đồ án nhóm về cửa hàng nước hoa Mykonos. App viết bằng Flutter, dùng Supabase cho đăng nhập, dữ liệu và xử lý đơn. Khách có thể chọn trả khi nhận hàng (COD) hoặc thử thanh toán bằng VNPay sandbox, tính tiền bằng VND.

## Tính năng

1. Đăng ký, xác nhận email và đăng nhập.
2. Duyệt, tìm kiếm và lọc sản phẩm.
3. Quản lý giỏ hàng.
4. Đặt hàng và thanh toán bằng COD (`cod`) hoặc VNPay sandbox (`vnpay`). Mỗi đơn dùng tối đa 2 mã: 1 mã freeship và 1 mã giảm giá sản phẩm. Đóng trang VNPay giữa chừng thì vẫn bấm Thanh toán lại được.
5. Theo dõi đơn và cập nhật trạng thái trong màn quản trị. Admin còn có màn quản lý mã giảm giá và màn xử lý đơn cần tra soát hoặc hoàn tiền.

Luồng của từng tính năng nằm trong [tài liệu use case](docs/design/USE_CASE.md). Bản hiện tại đã bỏ PayHere và bảng lưu thông tin xác thực của cổng này. [create-payment](supabase/functions/create-payment/index.ts#L45), [migration 0002](supabase/migrations/20261123000002_drop_payhere.sql#L4).

## Công nghệ và thư mục

- `lib/` chứa app Flutter, dùng GetX để quản lý trạng thái. Màn hình và controller nằm trong `lib/features/`. [Điểm khởi động](lib/main.dart#L23).
- `test/` chứa test Flutter.
- `supabase/migrations/` chứa schema PostgreSQL, dữ liệu demo, RLS và RPC.
- `supabase/functions/` chứa các Edge Function thanh toán và đối soát.
- `supabase/tests/` chứa test backend. `scripts/` chứa script PowerShell để chạy app và hỗ trợ setup.
- `docs/` chứa hướng dẫn và thiết kế. [Kiến trúc](ARCHITECTURE.md), [ERD](docs/design/ERD.md), [sơ đồ](docs/design/diagrams.md).

## Chạy nhanh

Người mới tải repo về nên đọc [Bắt đầu](docs/BAT_DAU.md) trước: cách tải APK dùng thử, lấy khóa Supabase, chạy app và gửi đóng góp.


Cài Flutter có Dart tương thích với `^3.7.2`, rồi mở máy ảo Android hoặc nối điện thoại qua USB. Xem cách chọn thiết bị trong [hướng dẫn chạy app](docs/HUONG_DAN_CHAY_APP.md) và cách dựng backend trong [hướng dẫn setup](docs/SETUP_VI.md). [pubspec.yaml](pubspec.yaml#L8).

```powershell
flutter pub get
flutter run --dart-define=SUPABASE_URL=<PROJECT_URL> --dart-define=SUPABASE_ANON_KEY=<PUBLIC_ANON_KEY>
```

Thay hai chỗ giữ chỗ bằng URL và khóa public của project Supabase. App đọc hai biến lúc build. Khóa ký VNPay và khóa service role được cấu hình phía Edge Functions. [Cấu hình app](lib/utils/constants/env_config.dart#L1), [kiến trúc](ARCHITECTURE.md).

## Triển khai backend và build APK

Chạy các lệnh ở thư mục gốc sau khi đăng nhập Supabase CLI. Dùng project mà nhóm đã thống nhất.

```powershell
supabase link --project-ref <PROJECT_REF>
supabase db push
supabase functions deploy create-payment
supabase functions deploy retry-payment
supabase functions deploy vnpay-ipn
supabase functions deploy vnpay-return
supabase functions deploy vnpay-reconcile
flutter build apk --release --dart-define=SUPABASE_URL=<PROJECT_URL> --dart-define=SUPABASE_ANON_KEY=<PUBLIC_ANON_KEY>
```

Cấu hình URL IPN trỏ vào `vnpay-ipn` và Return trỏ vào `vnpay-return`. Nếu dùng đối soát tự động, kiểm tra lịch gọi worker và mục `reconcile_secret` trong Vault. [JWT](supabase/config.toml#L4), [biến ký](supabase/functions/_shared/payment-start.ts#L38), [cấu hình đối soát](supabase/functions/_shared/reconcile.ts#L133), [worker](supabase/functions/vnpay-reconcile/index.ts#L17).

## Phạm vi demo

Đơn sandbox `DH26112900006` dùng NCB, số tiền 229.000 VND, `txn_ref=VP6`, mã VNPay `15752868`, ghi nhận đã thu tiền lúc 11:11:39 UTC ngày 29/11/2026. Nhóm đã thao tác UC5 trên máy ảo Android tới `completed`. Kết quả áp dụng cho lần thử sandbox này. Hoàn tiền tự động chưa có. [Luồng thanh toán](docs/design/THANH_TOAN.md), [UC5](docs/design/USE_CASE.md#5-quản-lý-trạng-thái-đơn).

Màn đăng nhập dùng email và mật khẩu. Code Google OAuth có `signInWithOAuth` và deep link `vn.shopflow.app://login-callback`. Muốn thử luồng đó cần tạo OAuth client ở Google Cloud, bật provider trên Supabase và gắn lại nút. Nhóm chưa có lượt Google thành công được ghi nhận. Facebook đã bỏ khỏi màn hình. Để mở cho tài khoản ngoài nhóm vai trò trong app, Meta yêu cầu Advanced Access và Business Verification.

## Đóng góp

- Tạo nhánh riêng cho từng việc, chạy phần app liên quan rồi mở pull request. Ghi rõ đã sửa gì và cách nhóm thử lại.
- Không commit `.env`, `key.properties`, `*.jks` hoặc khóa backend.
- Ảnh sản phẩm Mykonos không nằm trong repo. App tải ảnh từ Supabase Storage của nhóm để dùng trong đồ án. Ảnh demo trong `docs/anh_demo` dùng theo giấy phép ghi ở [nguồn ảnh](docs/ANH_NGUON.md).
