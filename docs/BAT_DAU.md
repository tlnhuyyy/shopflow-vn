# Bắt đầu với ShopFlow VN

Trang này dành cho người vừa tải repo về và muốn chạy app hoặc sửa code. Cần khoảng 30 phút cho lần đầu, phần lớn là thời gian cài Flutter và Android SDK.

## Chỉ muốn dùng thử app

Vào mục [Releases](https://github.com/tlnhuyyy/shopflow-vn/releases), tải file `.apk` mới nhất và cài lên điện thoại Android. Nếu máy chặn cài ứng dụng ngoài CH Play, cho phép trình duyệt hoặc trình quản lý tệp cài app rồi cài lại. App nối sẵn vào backend của nhóm. Có thể đăng ký tài khoản khách, đặt đơn COD, hoặc thử VNPay sandbox bằng thẻ test NCB do VNPay công bố cho sandbox (không dùng thẻ thật).

## Chạy từ mã nguồn

### 1. Cài công cụ

- Flutter bản ổn định có Dart `^3.7.2` (xem `pubspec.yaml`). Chạy `flutter doctor` tới khi mục Flutter và Android toolchain không còn lỗi.
- Android Studio, hoặc chỉ Android SDK kèm một máy ảo (AVD). Điện thoại thật bật Gỡ lỗi USB cũng được.
- Git.

### 2. Lấy mã và cài thư viện

```powershell
git clone https://github.com/tlnhuyyy/shopflow-vn.git
cd shopflow-vn
flutter pub get
```

### 3. Lấy URL và khóa Supabase

App cần hai giá trị lúc build: `SUPABASE_URL` và `SUPABASE_ANON_KEY`. Repo không chứa khóa. Có hai cách:

- **Dùng backend của nhóm** (dễ nhất, hợp cho thành viên nhóm): xin trưởng nhóm URL project và khóa anon/publishable qua kênh chat riêng của nhóm. Khóa này là khóa công khai phía app; dữ liệu được bảo vệ bằng RLS và RPC tự kiểm quyền. Không xin và không dùng khóa `service_role` hay `sb_secret_...`.
- **Dựng backend riêng** (hợp khi muốn đổi schema mà không ảnh hưởng nhóm): làm theo [Cài môi trường và dựng ShopFlow VN](SETUP_VI.md) để tạo project Supabase, chạy migration, deploy Edge Functions và đặt secret VNPay sandbox của bạn.

### 4. Chạy app

```powershell
flutter run --dart-define=SUPABASE_URL=<URL_PROJECT> --dart-define=SUPABASE_ANON_KEY=<KHOA_ANON>
```

Thay hai chỗ trong ngoặc nhọn bằng giá trị ở bước 3. Không ghi khóa vào file trong repo.

Script `scripts/chay_app.ps1` làm việc này tự động trên máy trưởng nhóm, nhưng đang trỏ cứng tới `C:\dev\flutter` và `C:\dev\android-sdk`. Nếu máy bạn cài chỗ khác, sửa ba biến đầu script cho đúng máy mình, hoặc dùng thẳng lệnh `flutter run` ở trên.

### 5. Tài khoản

- Tài khoản khách: bấm Đăng ký trong app, xác nhận email, rồi đăng nhập.
- Tài khoản quản trị: cùng màn đăng nhập. App đọc cột `profiles.role` trên server; tài khoản có role `admin` vào giao diện quản trị, còn lại vào giao diện mua hàng. Khách không tự đổi role được. Muốn có quyền admin trên backend của nhóm, nhờ trưởng nhóm cấp.

## Kiểm tra trước khi gửi thay đổi

```powershell
flutter analyze
flutter test
```

Nếu sửa backend, chạy thêm (cần [Deno](https://deno.com) và Node.js):

```powershell
deno test -A supabase/tests/
node supabase/tests/verify_sql_lexical.mjs
node supabase/tests/verify_error_contract.mjs
```

## Gửi đóng góp

1. Thành viên nhóm được trưởng nhóm thêm làm collaborator thì tạo nhánh trực tiếp trong repo. Người ngoài nhóm bấm Fork.
2. Tạo nhánh riêng cho từng việc, ví dụ `git checkout -b sua-man-gio-hang`.
3. Commit, đẩy nhánh lên, rồi mở Pull Request vào `main`. Ghi rõ đã sửa gì và đã thử thế nào.
4. Thay đổi schema thì thêm file migration mới trong `supabase/migrations/`, không sửa migration đã chạy. Báo trưởng nhóm để đẩy lên backend chung.

Không commit `.env`, `key.properties`, `*.jks`, `scripts/.anon_key` hay bất kỳ khóa nào. `.gitignore` đã chặn các file này, nhưng vẫn nên xem `git status` trước khi commit.

## Đọc thêm

- [Năm use case](design/USE_CASE.md), [ERD](design/ERD.md), [thanh toán VNPay](design/THANH_TOAN.md)
- [Chạy app trên Android, ký APK, lỗi thường gặp](HUONG_DAN_CHAY_APP.md)
- [Kiến trúc](../ARCHITECTURE.md)
