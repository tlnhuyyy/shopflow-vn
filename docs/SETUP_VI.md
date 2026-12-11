# Cài môi trường và dựng ShopFlow VN

Dùng trang này khi cài repo trên máy mới hoặc dựng project Supabase riêng. Nếu đã có cấu hình của nhóm, xem [cách chạy app trên Android](HUONG_DAN_CHAY_APP.md).

## 1. Cài Flutter và công cụ

Tải Flutter SDK từ [hướng dẫn cài Flutter](https://docs.flutter.dev/get-started/install), giải nén rồi thêm `<flutter>\bin` vào PATH. Repo yêu cầu Dart `^3.7.2` trong [pubspec.yaml](../pubspec.yaml). Đây là cấu hình nhóm đã dùng trên Windows.

| Công cụ | Phiên bản | Đường dẫn | Ghi chú |
|---|---|---|---|
| Flutter | 3.29.3 stable | `C:\dev\flutter` | Đi kèm Dart 3.7.2. Bản zip đã được đối chiếu SHA256. Mốc cài từng ghi stable 3.50.1 / Dart 3.14; nhóm dùng 3.29.3 để khớp môi trường. |
| Dart | 3.7.2 | Đi kèm Flutter | |
| JDK | Microsoft OpenJDK 17.0.21.1+2 | `C:\dev\jdk\jdk-17.0.21.1+2` | Bản zip chạy được trên máy nhóm. `winget install Microsoft.OpenJDK.17` từng kẹt ở `msiexec`, log rỗng. Bản zip dùng được mà không cần nâng quyền. |
| Android SDK | `android-35`, build-tools 35.0.0, platform-tools r37.0.3 | `C:\dev\android-sdk` | Có thể build APK bằng `cmdline-tools` khi chưa cài Android Studio. |
| Android NDK | 27.0.12077973 | `C:\dev\android-sdk\ndk\27.0.12077973` | `android/app/build.gradle.kts` ghim bản 27 cho plugin. Flutter 3.29.3 mặc định dùng `26.3.11579264`. Máy chỉ có bản 26 sẽ phải tải thêm; cài trước bằng `sdkmanager "ndk;27.0.12077973"` và nhận giấy phép SDK. |
| Deno | 2.9.8 | `C:\dev\deno` | Dùng cho Edge Functions. |
| Node | 26.13.0 | Theo máy | Chạy các bộ kiểm trong `supabase/tests/`. |

Đặt `JAVA_HOME`, `ANDROID_HOME` và `ANDROID_SDK_ROOT`, thêm thư mục công cụ vào PATH rồi mở terminal mới. Kiểm tra `flutter`, `dart`, `java`, `deno` và `adb` gọi được. Xử lý lỗi Android mà `flutter doctor` báo trước khi chạy trên máy ảo hoặc điện thoại.

```powershell
flutter --version
```

```powershell
flutter doctor
```

## 2. Chạy lần đầu

Ở gốc repo, tải dependency, chạy analyzer rồi mở app. Ghi lại lỗi nếu có để cả nhóm dùng cùng một mốc khi sửa. App sẽ báo chưa cấu hình Supabase nếu chạy trước khi truyền hai biến ở mục 5.

```powershell
flutter pub get
```

```powershell
flutter analyze
```

```powershell
flutter run
```

## 3. Tạo project Supabase

1. Tạo project tại [Supabase](https://supabase.com). Lấy Project URL và anon key ở Settings → API.
2. Bật hai extension qua SQL Editor.

   ```sql
   create extension if not exists pg_trgm  with schema extensions;
   create extension if not exists unaccent with schema extensions;
   ```

3. Chạy `supabase db push --remote` hoặc dùng `scripts/setup_supabase.ps1` ở mục 3b. CLI bọc migration trong transaction. Nếu dùng SQL Editor để áp bản SQL thiết kế `docs/design/erd_v4.sql`, bọc cả file trong `begin; ... commit;`. Tạo hàm và thu hồi quyền `EXECUTE` trong cùng transaction để tránh cấp quyền gọi `confirm_payment` ngoài ý muốn.
4. Giữ câu `commit;` ở ngoài file migration khi chạy CLI. Nếu file tự commit, DDL có thể ghi xong trước lịch sử migration. Nếu phần ghi lịch sử lỗi, lần push sau có thể chạy lại và dừng ở `create type`.
5. Đăng ký tài khoản, lấy UUID rồi cấp admin bằng SQL Editor. Trigger `guard_profile_role` chặn app tự thay `role`. Project có migration 0014 cũng dùng được RPC `set_profile_role_by_email` bằng quyền vận hành. [Migration 0014](../supabase/migrations/20261129000014_cap_thu_quyen_admin.sql).

   ```sql
   update public.profiles set role = 'admin' where id = '<uuid-cua-tai-khoan>';
   ```

## 3b. Dùng script setup

Tạo project Supabase và đăng ký terminal VNPay trước. Script đăng nhập CLI, liên kết project, chạy migration, sinh `RECONCILE_SECRET`, đặt 7 biến môi trường backend và deploy 5 Edge Function. Cuối lượt chạy, script in hướng dẫn đặt IPN URL, tạo lịch đối soát và truyền `--dart-define`.

```powershell
.\scripts\setup_supabase.ps1 -ProjectRef <20-ky-tu-trong-url-project>
```

Script hỏi `vnp_TmnCode` và `vnp_HashSecret` ở dạng ẩn, giữ khóa trong bộ nhớ và dừng nếu một bước lỗi. Các nhánh gọi mạng của script chưa có kết quả chạy đầu cuối ở mốc ghi chép ban đầu.

## 4. Đăng ký VNPay sandbox

1. Điền form ở [trang đăng ký sandbox](http://sandbox.vnpayment.vn/devreg/). VNPay gửi `vnp_TmnCode` và `vnp_HashSecret` qua email.
2. Đặt secret trên Edge Functions. Sinh `RECONCILE_SECRET` ngẫu nhiên để xác thực lượt gọi worker. Các giá trị `xxx` là chỗ cần thay.

   ```powershell
   supabase secrets set VNP_TMN_CODE=xxx VNP_HASH_SECRET=xxx VNP_RETURN_URL=xxx VNP_PAY_URL=https://sandbox.vnpayment.vn/paymentv2/vpcpay.html
   ```

   ```powershell
   supabase secrets set VNP_QUERY_URL=https://sandbox.vnpayment.vn/merchant_webapi/api/transaction RECONCILE_SECRET=xxx VNP_RECONCILE_IP=127.0.0.1
   ```

3. Deploy đủ năm hàm. `retry-payment` xử lý thanh toán lại, còn `vnpay-reconcile` chạy đối soát.

   ```powershell
   supabase functions deploy create-payment
   supabase functions deploy retry-payment
   supabase functions deploy vnpay-ipn
   supabase functions deploy vnpay-return
   supabase functions deploy vnpay-reconcile
   ```

4. Đặt lịch đối soát mỗi 5 phút để xử lý hàng đợi. Xem mục 4 trong [supabase/README.md](../supabase/README.md) và phần Vault trong [hướng dẫn chạy](HUONG_DAN_CHAY_APP.md#vault-và-migration).
5. Đặt IPN URL trỏ tới `vnpay-ipn` trong [trang quản trị terminal](https://sandbox.vnpayment.vn/merchantv2/Account/TerminalEdit.htm). Function đã có URL public nên dùng trực tiếp, không cần ngrok. Lấy thẻ thử trong [tài liệu sandbox VNPay](https://sandbox.vnpayment.vn/apis/docs/).

## 5. Chạy app có kết nối Supabase

App dùng `String.fromEnvironment` để đọc cấu hình lúc build. [env_config.dart](../lib/utils/constants/env_config.dart).

```powershell
flutter run --dart-define=SUPABASE_URL=https://xxx.supabase.co --dart-define=SUPABASE_ANON_KEY=xxx
```

Có thể dùng `--dart-define-from-file` với file JSON nằm trong `.gitignore`. Khóa ký VNPay và service role chỉ dùng ở backend. Giữ `.env`, `key.properties` và `*.jks` trên máy.

## 6. Thứ tự làm khi dựng môi trường

| Bước | Việc | Cách kiểm |
|---|---|---|
| 0 | Build, chạy và đọc qua app | Mở được màn hình đầu trên Android. |
| 1 | Áp migration và thử RLS | Dùng hai tài khoản, kiểm mỗi tài khoản chỉ thấy đơn được cấp quyền. |
| 2 | Kiểm font và theme | Thử chữ có dấu ở cả giao diện sáng lẫn tối. |
| 3 | Thử giỏ và quên mật khẩu | Kiểm dữ liệu giỏ phía server trước khi đặt đơn. |
| 4 | Thử COD rồi VNPay | COD cho phép thử hết luồng đơn trước khi cấu hình sandbox. |
| 5 | Kiểm tìm kiếm, địa chỉ và màn admin | Khi thử tính năng tìm không dấu hoặc lọc giá, xem phạm vi app hỗ trợ trong use case. Đối chiếu ô địa chỉ với dữ liệu giao hàng của project. Dùng màn admin để thử chuyển trạng thái. |
| 6 | Đối chiếu sơ đồ | Cập nhật sơ đồ theo màn hình, RPC và migration đang dùng. |

## 7. Tập demo

1. Đăng ký, xác nhận email rồi đăng nhập.
2. Tìm nước hoa Mykonos, mở chi tiết và thử lọc theo danh mục hoặc thương hiệu. `ao thun` và `Áo thun` là ví dụ tìm không dấu từ dữ liệu demo cũ. Phạm vi lọc giá và tìm không dấu được ghi ở [UC2](design/USE_CASE.md#2-duyệt-tìm-kiếm-và-lọc-sản-phẩm).
3. Thêm vào giỏ, đổi số lượng và thử mã giảm giá.
4. Đặt COD, dùng admin xác nhận và chuyển `packing`, `shipping`, `delivered`. Mở máy khách để kiểm trạng thái. Nếu tự dựng Supabase, chạy đủ migration (có `0032`) để bật Realtime; thiếu nó app vẫn cập nhật bằng polling.
5. Đặt VNPay và trả bằng thẻ sandbox. Sau khi IPN được xử lý, đơn thành công đủ hàng chuyển sang `confirmed`.
6. Thử đóng WebView trước khi trả tiền. Kiểm đơn ở `pending_payment`. Khi hết hạn 30 phút và chưa thu tiền, cron hủy đơn.

## 8. Các điểm kỹ thuật khi demo

- VNPay mở bằng WebView. Khi nhóm khảo sát phương án khác, phát hành thử MoMo App-In-App cần tài khoản M4B và app MoMo trên thiết bị. ZaloPay Sandbox dùng AppID 2554 công khai và thiết bị thật đã định danh. Stripe chưa hỗ trợ tài khoản doanh nghiệp Việt Nam ở mốc khảo sát. Đây là ghi chú khảo sát cũ; tài liệu thanh toán ghi hai phương thức app đang dùng. [Thanh toán](design/THANH_TOAN.md).
- IPN xác minh HMAC-SHA512. QUERYDR có thể đối soát khi IPN chưa cho kết quả. `vnp_ReturnUrl` hiển thị kết quả và app đọc DB để cập nhật màn hình. [Luồng thanh toán](design/THANH_TOAN.md).
- Khóa VNPay ở Edge Function secrets. Migration 0002 xóa `payment_credentials` của PayHere và SDK PayHere đã được bỏ khỏi `pubspec.yaml`.
- `payments.txn_ref` là UNIQUE. `orders.stock_allocated` bảo đảm mỗi đơn chỉ cấp kho một lần. IPN đã ghi nhận trả kết quả `already_processed`, tương ứng `RspCode=02`. [Bảng mã IPN](../supabase/functions/_shared/ipn-results.ts).
- `order_items` lưu dòng hàng riêng để truy vấn doanh số và đối chiếu tồn kho. Khóa ngoại sản phẩm có thể null. Tên và giá chụp lúc đặt để giữ lịch sử khi sửa hoặc xóa sản phẩm.
- `orders.status` theo dõi tiến độ đơn. `orders.payment_status` theo dõi tiền. `paid` thuộc trạng thái tiền.

## 9. Kết quả kiểm tra trong đợt dựng đầu

Các bảng dưới ghi lại kết quả ở mốc 23 và 24/11/2026, trừ dòng có ngày riêng. Dùng các lệnh để kiểm lại trên phiên bản hiện tại. Có thể chạy các phần kiểm tra cùng nhau bằng `.\scripts\kiem_chung_tat_ca.ps1`.

| Công cụ hoặc bước thử | Kết quả ghi nhận |
|---|---|
| `flutter --version` | Flutter 3.29.3, Dart 3.7.2. Smart App Control cho phép chạy. |
| `flutter pub get` | Chạy xong. |
| `flutter analyze` | Lượt đầu có 13 lỗi ở 5 chỗ. Sau khi sửa còn 0 error, 108 warning và 108 info, phần lớn liên quan import, `print` hoặc tên chưa theo lowerCamelCase. |
| `flutter build apk --debug` | Lượt đầu dừng ở `:app:processDebugResources`. Sau khi sửa, APK ở `build\app\outputs\flutter-apk\app-debug.apk` nặng 158 MB, SHA1 khớp file `.sha1`, có 6 `classes*.dex`, 4 ABI (`arm64-v8a`, `armeabi-v7a`, `x86`, `x86_64`) và 6 font có dấu (5 Raleway và YesevaOne). |
| `deno check` | Năm Edge Function, exit 0 ngày 28/11/2026. |
| `deno lint supabase/functions/` | 8 file, exit 0. |
| `node --experimental-strip-types supabase/tests/verify_vnpay.mts` | 33/33 ca trên `vnpay.ts`. |
| `node supabase/tests/verify_schema.mjs` | 0 lệch, bộ kiểm báo 56 bảng, 12 RPC và 177 cột. Dữ liệu sửa có chủ đích để thử bộ kiểm đã bị phát hiện. |
| `node supabase/tests/verify_error_contract.mjs` | 0 lệch giữa mã SQL, Edge và thông báo tiếng Việt của app. |
| Font tiếng Việt | Đọc cmap từng file TTF. [ui_system.md](design/ui_system.md). |
| `supabase/tests/pg/run_migrations.mjs` | Ngày 24/11, PGlite chạy 4 migration, 225 câu lệnh, 20 bảng, 1 view, 30 hàm, 6 enum, 46 index và 26 policy. Khi bỏ `DROP FUNCTION`, PostgreSQL báo `cannot change return type of existing function`. |
| Khởi động app trên máy ảo | Ngày 23/11 dùng `adb install` và mở app trên `emulator-5554`. Có log `Fully drawn`, màn “Chưa cấu hình Supabase” hiện đủ chữ. |
| `flutter test` | 1/1 ca qua. |
| `node supabase/tests/verify_sql_lexical.mjs` | 0 lỗi ở 4 file, 36 `create function`, 35 thân hàm dùng `$$`. |
| `deno test --allow-read supabase/tests/` | 56/56 ca, gồm 14 ca chữ ký PAY và 42 ca đối soát/QUERYDR. |
| Supabase project `shopflow-vn` (Singapore) | Ngày 24/11 đã áp 4 migration. Đối chiếu 20 bảng, 1 view, 30 hàm, enum `reversed`, cột `querydr_not_found_at`, 26 policy public, 4 policy storage và một overload `create_payment_attempt`. |
| `supabase/tests/pg/smoke.mjs` | Ngày 24/11 chạy 72 điều kiện qua `quote_checkout`, `place_order`, `create_payment_attempt`, `confirm_payment` và đường đối soát. Migration 0005 sửa hai lỗi ở lượt thử lại. Migration 0006 sửa thêm ba lỗi mở khóa. `inject_smoke.mjs` thử 8 lỗi, phần chỉ nạp DDL bỏ lọt cả 8. |

| Hạng mục | Phạm vi ở mốc dựng đầu |
|---|---|
| Edge Functions | Đã type-check. Lúc đó chưa deploy, gọi hàm thật hoặc nhận IPN. |
| Migration 0005 và 0006 | Lúc ghi nhận mới chạy trên PGlite. Cần áp cho backend trước khi thử giao dịch. |
| Terminal sandbox | Lúc đó chưa đăng ký hoặc đặt `vnp_TmnCode` và `vnp_HashSecret`. |
| Lịch đối soát | Lúc đó chưa đặt lịch gọi `vnpay-reconcile`. |
| RLS dưới tài khoản khách | Smoke test dùng superuser và các hàm `SECURITY DEFINER`, nên cần bài thử theo role riêng. |
| Năm use case trên thiết bị | Lúc đó mới cài và mở app. Các luồng đăng ký, duyệt hàng, thêm giỏ, đặt đơn và trả tiền cần cấu hình Supabase. |

Nhóm có ghi nhận giao dịch sandbox và lịch cron ở các mốc sau. Xem [thanh toán](design/THANH_TOAN.md) và [kiến trúc](../ARCHITECTURE.md).

### Các lỗi từng gặp khi dựng

| Chỗ | Lỗi | Nguyên nhân và cách sửa |
|---|---|---|
| `t_promo_slider.dart:94` | 3 lỗi cú pháp | Khối `else` không còn cặp với `if`, `try {` bị lệch khỏi khối. |
| `cart_controller.dart:77` | 3 lỗi Dart | Tách biến cục bộ vì `cond ? product?['title'] : 'x'` có thể bị parser đọc như `product ? ['title'] : 'x'`. |
| `t_product_slider.dart` và `top_sale.dart` | 4 lỗi gọi controller | Hai widget còn gọi `carouselCurrentIndex` và `updatePageIndiciator` sau khi controller bỏ chúng. Mỗi carousel giữ chỉ số riêng để dấu chấm theo đúng trang. |
| `sub_categories.dart:100,138` | 2 lỗi kiểu | Biểu thức ba ngôi vẫn có kiểu `String?`, trong khi `.eq()` nhận `Object`. |
| `pdf_format.dart:56` | 1 lỗi namespace | Dùng `pw.FontWeight.bold` của package `pdf`. |
| `android/app/build.gradle.kts` | Lỗi AAPT khi build | Bốn file `res/values*/styles.xml` dùng `Theme.MaterialComponents.DayNight.NoActionBar` cho `NormalTheme`. Thư viện trước đó đến gián tiếp qua `payhere_mobilesdk_flutter` (PayHere dùng LKR). Khi gỡ package, AAPT báo `resource style/Theme.MaterialComponents.DayNight.NoActionBar not found`. Gradle nay khai trực tiếp `implementation("com.google.android.material:material:1.12.0")`. |
| `20261123000003_support_schema.sql` dòng 90/113, 197/233, 461/464, 468/471 | 1 lỗi cú pháp SQL | Bốn thân hàm dùng dấu đô-la đơn ở hai đầu. PostgreSQL cần `$$` hoặc `$tag$`. File khi đó có 21 dấu đô-la đôi, làm migration dừng và thiếu `place_order`, `quote_checkout`, `save_shipping_address`. Build Android và kiểm Deno vẫn chạy được vì không đọc SQL. |

| Phần kiểm | Kiểm được | Phạm vi |
|---|---|---|
| Ba script Node ban đầu | Bảng, cột, RPC và mã lỗi giữa SQL, Edge, app | Kiểm nội dung file. |
| `flutter analyze` | Cú pháp và kiểu Dart, gồm 13 lỗi ở lượt đầu | Mã Dart. |
| `flutter build apk` | Resource Android và dependency Gradle | Build phía app. |
| Rà mã nguồn | Dấu dollar quote, hai nhánh UI bỏ qua lỗi, PDF tải font qua mạng và ba ca bộ kiểm lọt lỗi | Kiểm tĩnh. |
| `verify_sql_lexical.mjs` | Dấu đô-la đơn, số dấu đô-la đôi lẻ, `security definer` thiếu `set search_path`, BOM | Cú pháp từ vựng SQL. |
| PGlite | Chạy migration bằng PostgreSQL biên dịch sang WASM. Bắt lỗi đổi kiểu trả về của hàm. | Môi trường kiểm dùng PG 19, còn project dùng PG 17. Role, `auth`, `storage` và `unaccent` dùng bản mô phỏng. |
| Máy ảo | Mở app và kiểm màn lỗi cấu hình | Khởi động app. |
| `supabase db push` | Chạy trên project đã liên kết | Cần project Supabase. |
| Giao dịch VNPay sandbox | Kiểm luồng thanh toán trên thiết bị | Cần terminal và backend đã cấu hình. |

## 10. Tài liệu trong repo

| File | Nội dung |
|---|---|
| `docs/design/erd_v4.sql` | Bản SQL thiết kế gồm ERD, hàm nghiệp vụ và RLS. Đối chiếu migration khi cần schema hiện tại. |
| `docs/design/diagrams.md` | Kiến trúc, use case, activity, sequence, state machine và luồng chọn cổng. |
| [docs/design/USE_CASE.md](design/USE_CASE.md) | Năm use case, tác nhân, điều kiện, luồng chính và luồng phụ. |
| `docs/design/ui_system.md` | Token giao diện và bảng độ phủ tiếng Việt của font. |
