# Chạy ShopFlow VN trên Android

Hướng dẫn này dùng PowerShell trên Windows. Nếu cần dựng project Supabase mới, xem [SETUP_VI.md](SETUP_VI.md).

## Chạy app

1. Mở PowerShell ở `C:\shopflow-vn`. App dùng package Dart `online_shop`, phiên bản `1.0.0+1`, Dart SDK `^3.7.2` và Android application ID `vn.shopflow.app`. Các ví dụ dùng Flutter ở `C:\dev\flutter\bin\flutter.bat` và ADB ở `C:\dev\android-sdk\platform-tools\adb.exe`. [pubspec.yaml](../pubspec.yaml), [cấu hình Android](../android/app/build.gradle.kts).
2. Chọn máy ảo hoặc điện thoại.
   - Máy ảo: script chọn `emulator-5554` và mở AVD `shopflow` nếu chưa có thiết bị sẵn sàng. Nếu AVD chạy bằng ID khác, xem ID bằng `adb devices` rồi truyền vào `-Device` cùng `-KhongBatEmulator`.

     ~~~powershell
     powershell -ExecutionPolicy Bypass -File C:\shopflow-vn\scripts\chay_app.ps1
     ~~~

   - Điện thoại: mở khóa, bật Gỡ lỗi USB trong Tùy chọn nhà phát triển, cắm cáp có truyền dữ liệu rồi chấp nhận yêu cầu gỡ lỗi trên điện thoại. Kiểm tra kết nối.

     ~~~powershell
     & 'C:\dev\android-sdk\platform-tools\adb.exe' devices
     ~~~

     Khi thấy `<ID_THIET_BI> device`, lấy ID ở cột đầu và chạy lệnh sau. Với `unauthorized`, mở khóa và chấp nhận yêu cầu trên điện thoại. Với `offline` hoặc danh sách trống, kiểm lại cáp, cổng USB và chế độ gỡ lỗi.

     ~~~powershell
     powershell -ExecutionPolicy Bypass -File C:\shopflow-vn\scripts\chay_app.ps1 -Device "<ID_THIET_BI>" -KhongBatEmulator
     ~~~

3. Lần đầu script hỏi khóa, vào Supabase Dashboard, chọn project `gqrpzmwyfyzzxuucmikf` rồi mở Project Settings → API Keys. Dán khóa Publishable hoặc anon. Script lưu vào `scripts/.anon_key`, file đã được Git bỏ qua, rồi truyền `SUPABASE_URL` và `SUPABASE_ANON_KEY` bằng `--dart-define`. Thêm `-DoiKey` nếu cần nhập lại. [Script](../scripts/chay_app.ps1), [cấu hình app](../lib/utils/constants/env_config.dart).
4. Giữ PowerShell mở khi thử app. Nếu màn hình báo “Chưa cấu hình Supabase”, kiểm project và khóa đã nhập, rồi chạy lại với `-DoiKey`.

## Tạo tài khoản khách

Đăng xuất nếu đang dùng admin. Vào Đăng ký, nhập họ tên, số điện thoại, mật khẩu và email khác email admin. Ô “Tôi đồng ý với…” mặc định bỏ trống. Tích ô rồi mới gửi form. Mở thư xác nhận email và quay lại Đăng nhập. Tài khoản khách vào giao diện mua hàng. Nếu thấy dải “Chế độ quản trị”, báo nhóm để kiểm role. Giữ tài khoản để thử đặt đơn rồi dùng admin kiểm mã đơn trong màn quản trị. [Màn đăng ký](../lib/features/authentication/screens/signup/signup.dart).

## Cấu hình Google OAuth khi cần nối lại nút

Bản hiện tại đã gỡ nút Google khỏi màn đăng nhập. Các bước này dùng khi nhóm nối lại `SocialButtons` để thử OAuth.

1. Tạo OAuth client loại Web application trong Google Cloud. Thêm callback vào Authorized redirect URIs.

   ~~~text
   https://gqrpzmwyfyzzxuucmikf.supabase.co/auth/v1/callback
   ~~~

2. Trong Supabase, vào Authentication → Sign In / Providers → Google. Bật Enable, nhập Client ID và Client Secret rồi Save. Ở Authentication → URL Configuration, đặt Site URL và thêm Redirect URL cùng là `vn.shopflow.app://login-callback`. Site URL là địa chỉ dự phòng khi OAuth lỗi. Ngày 02/12, giá trị ghi nhận vẫn là `http://localhost:3000`, địa chỉ này không dùng được làm đích quay về app trên điện thoại. Giữ Allow duplicate emails tắt. Nếu consent screen ở chế độ Testing, thêm tài khoản thử vào Test users.
3. Từ màn Đăng nhập đã gắn lại nút, bấm “Tiếp tục với Google”, chọn tài khoản trong trình duyệt và kiểm app mở lại đúng màn. Nếu email khớp tài khoản admin và hai identity đã gộp, app hiện dải “Chế độ quản trị”.
4. Giữ app mở, đăng xuất rồi thử lại Google lần hai. Nếu lần hai kẹt ở màn đăng nhập, ghi bước tái hiện và lỗi hiển thị để kiểm cờ `_daDieuHuong`. [Luồng OAuth](../lib/features/authentication/screens/login/widgets/social_buttons.dart).

## Ký APK release

1. Dùng kho khóa `C:\shopflow-vn\my-release-key.jks`. Lệnh sau sẽ hỏi mật khẩu và in `Alias name:`. Nếu chưa đặt `JAVA_HOME`, đường dẫn keytool của Android Studio trên máy nhóm là `C:\Program Files\Android\Android Studio\jbr\bin\keytool.exe`.

   ~~~powershell
   & "$env:JAVA_HOME\bin\keytool.exe" -list -v -keystore C:\shopflow-vn\my-release-key.jks
   ~~~

2. Tạo `C:\shopflow-vn\android\key.properties` trên máy và điền đủ bốn mục. Dùng dấu `/` cho `storeFile` vì file properties hiểu dấu `\` là ký tự thoát. Giữ các giá trị không có dấu nháy hay khoảng trắng quanh dấu `=`. Gradle chỉ gắn cấu hình ký release khi đủ bốn mục. Git bỏ qua file này. [Gradle](../android/app/build.gradle.kts), [.gitignore](../.gitignore).

   ~~~properties
   storePassword=<MAT_KHAU_KHO_KHOA>
   keyPassword=<MAT_KHAU_KHOA>
   keyAlias=<ALIAS>
   storeFile=C:/shopflow-vn/my-release-key.jks
   ~~~

3. Từ gốc repo, build APK với URL và khóa public của project.

   ~~~powershell
   & 'C:\dev\flutter\bin\flutter.bat' build apk --release "--dart-define=SUPABASE_URL=<PROJECT_URL>" "--dart-define=SUPABASE_ANON_KEY=<PUBLIC_ANON_KEY>"
   ~~~

4. Chạy `apksigner` sau khi build. Lệnh trả mã thoát `0` và in chứng thư nếu chữ ký hợp lệ. Với `DOES NOT VERIFY`, xem lại thông tin ký và đường dẫn đến APK. Build thành công vẫn có thể tạo APK chưa ký. [Lệnh build ở README](../README.md).

   ~~~powershell
   & 'C:\dev\android-sdk\build-tools\35.0.0\apksigner.bat' verify --print-certs build/app/outputs/flutter-apk/app-release.apk
   ~~~

## Vault và migration

1. Mở SQL Editor của project `gqrpzmwyfyzzxuucmikf` và kiểm tên mục Vault. Truy vấn chỉ trả tên.

   ~~~sql
   select name from vault.secrets where name = 'reconcile_secret';
   ~~~

2. Nếu chưa có dòng nào, thêm mục với giá trị đang dùng cho `RECONCILE_SECRET` của Edge Function. Nếu mục đã có và cần đổi, dùng `vault.update_secret` ở đầu migration 0016. Worker trả `403` nếu hai giá trị lệch nhau. Chạy lại câu kiểm tên để xác nhận có một dòng `reconcile_secret`. [Migration 0016](../supabase/migrations/20261130000016_don_cum_cron.sql).

   ~~~sql
   select vault.create_secret('<DAN_RECONCILE_SECRET_VAO_DAY>', 'reconcile_secret');
   ~~~

3. Đăng nhập CLI và liên kết đúng project từ gốc repo. Ở đợt cập nhật từ 0014, ba migration kế tiếp là 0015 (34 tỉnh/thành, 3.321 phường/xã), 0016 (cron và Vault), 0017 (`wishlists` và RLS). Đối chiếu lịch sử project để biết các migration cần đẩy hiện tại.

   ~~~powershell
   C:\dev\supabase\bin\supabase.exe login
   C:\dev\supabase\bin\supabase.exe link --project-ref gqrpzmwyfyzzxuucmikf
   ~~~

4. Xem danh sách trước khi xác nhận lệnh push.

   ~~~powershell
   C:\dev\supabase\bin\supabase.exe db push --remote --workdir C:\shopflow-vn
   ~~~

5. Dùng cột Remote để kiểm các migration đã áp. Với đợt trên, ba mốc là `20261130000015`, `20261130000016` và `20261201000017`. Mở `shipping_areas` trong Table Editor để so dữ liệu tỉnh/phường và các mã tỉnh `DEMO-` đã được thay.

   ~~~powershell
   C:\dev\supabase\bin\supabase.exe migration list --remote
   ~~~

6. Kiểm cron trong SQL Editor. Cần có `shopflow-vnpay-reconcile` với `doc_tu_vault = true` và `shopflow-cancel-expired-orders`. Job trùng `huy_don_het_han` đã được bỏ. Migration có thể ghi `NOTICE` và bỏ qua việc dựng lại lịch nếu thiếu secret hoặc không tìm thấy lịch đối soát cũ. Nếu thiếu job, đọc `NOTICE` và so lại cấu hình Vault.

   ~~~sql
   select jobid, jobname, schedule, command like '%decrypted_secrets%' as doc_tu_vault
   from cron.job order by jobid;
   ~~~

## Thử VNPay sandbox

1. Trong trang quản trị terminal VNPay sandbox, vào Thông tin tài khoản → Danh sách website → biểu tượng bút chì. Kiểm IPN URL, giao thức GET và HMACSHA512. “Test call IPN” gửi lượt thử không ký nên kết quả dự kiến là `97` (`Invalid signature`).

   ~~~text
   https://gqrpzmwyfyzzxuucmikf.supabase.co/functions/v1/vnpay-ipn
   ~~~

2. Dùng tài khoản khách trên điện thoại. Thêm sản phẩm vào giỏ, chọn địa chỉ, đặt đơn và chọn VNPay. Dùng thẻ NCB thử nghiệm theo tài liệu sandbox. Hoàn tất xác thực rồi ghi mã đơn khi về app. [Cấu hình sandbox và thẻ thử](SETUP_VI.md#4-đăng-ký-vnpay-sandbox).
3. Mở chi tiết đơn và đối chiếu `order_code` trong SQL Editor. Nếu đơn nằm ngoài năm dòng gần nhất, tìm mã trong Table Editor. Giao dịch thành công có `payments.status = 'success'` và `orders.payment_status = 'paid'`.

   ~~~sql
   select p.txn_ref, p.status, p.transaction_status, p.response_code,
          o.order_code, o.payment_status, o.status
     from public.payments p join public.orders o on o.id = p.order_id
    order by p.created_at desc limit 5;
   ~~~

4. Nếu trang VNPay báo thành công mà đơn còn chờ, kiểm Edge Functions → vnpay-ipn → Logs ở thời điểm giao dịch, rồi đối chiếu hàng đợi và lịch cron. Return chỉ hiển thị kết quả. App đọc lại trạng thái đơn từ Supabase. [IPN](../supabase/functions/vnpay-ipn/index.ts), [Return](../supabase/functions/vnpay-return/index.ts), [đối soát](design/THANH_TOAN.md).

## Lỗi thường gặp

| Triệu chứng | Nguyên nhân khả dĩ | Cách kiểm |
|---|---|---|
| Nút Google xoay mãi | Provider chưa bật hoặc redirect về app chưa đúng. | Ở lần đo trước khi cấu hình, GET tới `https://gqrpzmwyfyzzxuucmikf.supabase.co/auth/v1/authorize?provider=google` trả HTTP `400` với `{"error_code":"validation_failed","msg":"Unsupported provider: provider is not enabled"}`. Kiểm Enable và Save. Nếu chỉ kẹt ở lượt hai, lặp lại đăng xuất rồi đăng nhập trong cùng lần mở app. |
| Trình duyệt mở `localhost:3000` với `error_code=bad_oauth_callback` | Mở callback trực tiếp thiếu `state`; Supabase dùng Site URL mặc định. | Lượt GET tới `/auth/v1/callback` không có `state` từng trả HTTP `303` về `http://localhost:3000?error=invalid_request&error_code=bad_oauth_callback&error_description=OAuth+state+parameter+missing`. Kiểm Site URL trong Authentication → URL Configuration. Muốn thử OAuth đầy đủ, bắt đầu từ nút Google. |
| `redirect_uri_mismatch` | URL callback không trùng cấu hình OAuth client web. | So Authorized redirect URIs với URL HTTPS của Supabase. Kiểm Redirect URLs có `vn.shopflow.app://login-callback`. |
| APK build được nhưng không cài được | APK release chưa ký hoặc thiết bị USB chưa sẵn sàng. | Xem trạng thái `device` trong `adb devices`, chạy `apksigner verify --print-certs` và đọc lỗi cài đặt nếu chữ ký hợp lệ. |
| Quay về từ VNPay, đơn vẫn chờ | IPN chưa tới, bị từ chối hoặc đơn đang chờ đối soát. | Đối chiếu mã đơn, log `vnpay-ipn`, hàng đợi và lịch cron. |

Hai kết quả HTTP trong bảng là số đo lúc cấu hình OAuth cũ. Các bước USB, hai lượt Google liên tiếp, quyền tài khoản, ký APK, Vault, migration, cron và VNPay cần được kiểm lại trên môi trường nhóm đang dùng. Hướng dẫn này chưa có kết quả build iOS hoặc lượt thử deep link trên iPhone.
