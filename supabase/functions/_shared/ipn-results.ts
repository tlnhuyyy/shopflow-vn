// Tách bảng mã RspCode để test có thể nhập riêng mà không khởi động Deno.serve.
// RspCode theo tài liệu IPN của VNPay:
// 00 nhận thành công, 01 không tìm thấy đơn, 02 đơn đã xác nhận.
// 04 số tiền không hợp lệ, 97 sai chữ ký, 99 lỗi không xác định.
// VNPay gọi lại tối đa 10 lần, cách 5 phút, khi nhận 01, 04, 97 hoặc 99.
// Trả 00 hoặc 02 cho kết quả đã ghi nhận để VNPay ngừng gọi lại.
// Chỉ các kết quả đã kết luận mới đóng việc đối soát.
// Giao dịch đảo, chưa hoàn tất hoặc sai số tiền vẫn nằm trong hàng đợi.
export const ketLuanDuocDoiSoat: ReadonlySet<string> = new Set([
  "ok", "already_processed", "gateway_declined", "paid_out_of_stock",
  "paid_order_cancelled", "duplicate_payment_for_order", "paid_coupon_unavailable",
]);

export const ipnResults = new Map<string, readonly [string, string]>([
  ["ok", ["00", "Confirm Success"]],
  // Trả 02 khi đơn đã được xác nhận để VNPay dừng gửi IPN lặp.
  ["already_processed", ["02", "Order already confirmed"]],
  ["paid_out_of_stock", ["00", "Payment recorded; review stock"]],
  ["paid_order_cancelled", ["00", "Payment recorded; order cancelled"]],
  ["duplicate_payment_for_order", ["00", "Additional payment recorded"]],
  ["paid_coupon_unavailable", ["00", "Payment recorded; coupon unavailable"]],
  ["amount_mismatch", ["04", "Amount mismatch"]],
  ["unknown_txn_ref", ["01", "Order not found"]],
  ["gateway_declined", ["00", "Decline recorded"]],
  // Sai số tiền trả 04 để VNPay gửi lại IPN, vì confirm_payment chưa ghi nhận gì.
  ["invalid_amount", ["04", "Invalid amount"]],
  // Giao dịch 01 chưa hoàn tất đã được xếp hàng đối soát. Trả 00 để dừng IPN lặp,
  // rồi lấy kết quả cuối bằng QUERYDR.
  ["gateway_pending", ["00", "Pending transaction recorded for reconciliation"]],
  // Giao dịch đảo 04 đã được ghi nhận và gắn cờ tra soát nên trả 00.
  ["reversed_transaction", ["00", "Reversed transaction recorded for reconciliation"]],
]);
