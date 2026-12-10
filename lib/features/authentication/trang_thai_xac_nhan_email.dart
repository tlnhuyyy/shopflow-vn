// Supabase cũng phát signedIn khi đăng nhập bằng mật khẩu hoặc Google.
// Chỉ xử lý một lần cho mỗi lượt chờ xác nhận email để tránh mở RoleGate hai lần.
bool dangChoXacNhanEmail = false;
