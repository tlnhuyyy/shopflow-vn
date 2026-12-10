# Kiến trúc ShopFlow VN

Flutter xử lý giao diện và gọi Supabase. PostgreSQL giữ dữ liệu và chạy nghiệp vụ qua RPC. Edge Functions kết nối với VNPay. Cách cài và chạy nằm ở [README](README.md).

## Thành phần

| Thành phần | Trách nhiệm và file liên quan |
|---|---|
| Flutter / GetX | Màn hình và controller nằm trong `lib/features/`. App khởi tạo Supabase và controller ở [main.dart](lib/main.dart#L1). |
| Thanh toán trên app | `CodGateway` xử lý COD. `VnpayGateway` mở trang VNPay trong WebView. [payment_gateway.dart](lib/utils/http/payments/payment_gateway.dart#L109). |
| Supabase Auth | Client khởi tạo ở [main.dart](lib/main.dart#L31). App đăng nhập bằng email và mật khẩu ở [login.dart](lib/features/authentication/screens/login/login.dart). Đăng ký cần xác nhận email qua SMTP Gmail trong Supabase Auth. Màn quên mật khẩu nằm ở [password_recovery.dart](lib/features/authentication/screens/login/password_recovery.dart). Từ 08/12/2026, màn đăng nhập bỏ nút Google/Facebook vì phía nhà cung cấp chưa cấu hình OAuth. [social_buttons.dart](lib/features/authentication/screens/login/widgets/social_buttons.dart) còn mã OAuth và hiện chưa được gọi. Sau đăng nhập, `RoleGate` chuyển khách và admin tới màn tương ứng. [admin_shell.dart](lib/features/admin/admin_shell.dart). |
| PostgreSQL | Lưu sản phẩm, biến thể, giỏ, địa chỉ, coupon, đơn, dòng đơn, lần thanh toán và lịch sử. [Migration 0001](supabase/migrations/20261123000001_init_shopflow_vn.sql#L78), [ERD](docs/design/ERD.md). |
| Edge Functions | [create-payment](supabase/functions/create-payment/index.ts), [retry-payment](supabase/functions/retry-payment/index.ts), [vnpay-ipn](supabase/functions/vnpay-ipn/index.ts), [vnpay-return](supabase/functions/vnpay-return/index.ts), [vnpay-reconcile](supabase/functions/vnpay-reconcile/index.ts). Các hàm dùng chung mã trong `_shared`. |

## Từ giỏ hàng đến giao hàng

1. `prepare_checkout` kiểm giỏ, địa chỉ, giá và coupon. `quote_checkout` trả báo giá. `place_order` tạo đơn và chụp lại thông tin dòng hàng tại lúc mua. [Migration 0003](supabase/migrations/20261123000003_support_schema.sql#L260), [place_order](supabase/migrations/20261123000003_support_schema.sql#L458).
2. App gửi mã định danh và lựa chọn của khách tới `create-payment`. Hàm gọi `place_order` bằng JWT của khách. COD trả đơn chờ xác nhận. VNPay tạo lần thử rồi ký URL PAY từ số tiền server tính. [create-payment](supabase/functions/create-payment/index.ts#L28), [payment-start.ts](supabase/functions/_shared/payment-start.ts#L78).
3. IPN kiểm chữ ký rồi gọi `confirm_payment`. Return hiển thị kết quả cho khách. Worker dùng QUERYDR để đối soát các lần thanh toán chưa rõ kết quả. [IPN](supabase/functions/vnpay-ipn/index.ts), [Return](supabase/functions/vnpay-return/index.ts), [reconcile.ts](supabase/functions/_shared/reconcile.ts), [confirm_payment](supabase/migrations/20261123000004_payment_reconciliation.sql#L196), [sơ đồ thanh toán](docs/design/THANH_TOAN.md).
4. Admin dùng `confirm_cod_order` để xác nhận đơn COD và cấp kho. `advance_order_status` chuyển các bước giao hàng. Với COD, hàm ghi đã thu tiền khi chuyển sang `delivered`. [confirm_cod_order](supabase/migrations/20261123000001_init_shopflow_vn.sql#L878), [advance_order_status](supabase/migrations/20261123000001_init_shopflow_vn.sql#L963).

`orders.status` theo dõi đơn, `orders.payment_status` theo dõi tiền của đơn, còn `payments.status` theo dõi từng lần thanh toán. Đơn đã thu tiền mà thiếu kho có thể vào `paid_out_of_stock`. Nếu cần hoàn tiền, hệ thống đánh dấu chờ xử lý tay. Đơn `cancelled` vẫn có thể còn khoản phải hoàn. [Migration 0001](supabase/migrations/20261123000001_init_shopflow_vn.sql#L910), [migration 0004](supabase/migrations/20261123000004_payment_reconciliation.sql#L196).

## Quyền truy cập

- App nhận URL và anon key public qua compile-time defines. Edge Functions lấy khóa ký và service role từ biến môi trường. Migration 0002 bỏ bảng chứa thông tin xác thực PayHere. [env_config.dart](lib/utils/constants/env_config.dart#L1), [payment-start.ts](supabase/functions/_shared/payment-start.ts#L38), [migration 0002](supabase/migrations/20261123000002_drop_payhere.sql#L4).
- RLS và quyền theo cột kiểm soát đọc ghi. RPC kiểm quyền khi thay đổi đơn. [RLS](supabase/migrations/20261123000001_init_shopflow_vn.sql#L1019), [quyền RPC](supabase/migrations/20261123000001_init_shopflow_vn.sql#L1115).
- Migration 0014 tạo `set_profile_role_by_email` và thu quyền gọi của PUBLIC, anon và authenticated. ACL ghi nhận trên production là `postgres=X/postgres | service_role=X/postgres`. [Hàm](supabase/migrations/20261129000014_cap_thu_quyen_admin.sql#L18), [GRANT](supabase/migrations/20261129000014_cap_thu_quyen_admin.sql#L51).
- Worker đối soát kiểm secret trong header. Giá trị này chỉ dùng để cấu hình backend. [vnpay-reconcile](supabase/functions/vnpay-reconcile/index.ts#L17).

## Lịch chạy và dữ liệu demo

Migration 0010 tạo job `huy_don_het_han` chạy mỗi phút. Migration 0016 bỏ job trùng và dựng lại lịch đối soát qua `pg_net`. Khi chạy, lịch lấy secret từ Vault để gửi POST. `cron.job.command` chỉ giữ câu lệnh tham chiếu Vault. [Migration 0010](supabase/migrations/20261127000010_lich_huy_don_het_han.sql), [migration 0016](supabase/migrations/20261130000016_don_cum_cron.sql).

Lịch trên production theo lần đọc `cron.job` ngày 08/12/2026. Job trùng `huy_don_het_han` có trong ghi nhận ngày 29 và 30/11 đã được bỏ.

| Job | Lịch | Công việc |
|---|---|---|
| `shopflow-vnpay-reconcile` | `*/5 * * * *` | Gọi worker đối soát. Đọc lịch chỉ xác nhận cấu hình. |
| `shopflow-cancel-expired-orders` | `* * * * *` | Chạy `select public.cancel_expired_orders();` |

Migration 0019 chuyển dữ liệu demo sang nước hoa Mykonos, với 18 sản phẩm đang bán trong 3 danh mục. 12 sản phẩm demo cũ được ẩn bằng `is_active = false` và vẫn còn trong DB. [Migration 0019](supabase/migrations/20261208000019_doi_sang_nuoc_hoa_mykonos.sql), [nguồn ảnh](docs/ANH_NGUON.md).

Đơn sandbox `DH26112900006` (`VP6`) dùng NCB, số tiền 229.000 VND, mã VNPay `15752868`. Đơn ghi nhận đã thu tiền lúc 11:11:39 UTC ngày 29/11/2026 và là lần đầu có `raw_response` trong dự án. Nhóm thao tác UC5 trên máy ảo Android qua sáu chặng tới `completed`. Kết quả ghi nhận cho luồng này. Các nhánh lỗi, Realtime, QUERYDR và môi trường VNPay thương mại cần lần thử riêng. [Thanh toán](docs/design/THANH_TOAN.md), [use case](docs/design/USE_CASE.md).
