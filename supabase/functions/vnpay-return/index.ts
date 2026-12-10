import { requireEnv } from "../_shared/supabase.ts";
import { callbackOrderCode, verifySignature } from "../_shared/vnpay.ts";

function page(status: "success" | "failed" | "pending", orderCode: string | null): Response {
  const message = {
    success: "VNPay báo giao dịch thành công. Đơn hàng đang chờ hệ thống xác nhận.",
    failed: "Không thể xác nhận giao dịch thành công từ VNPay.",
    pending: "Giao dịch đang được xử lý. Vui lòng kiểm tra đơn hàng trong ứng dụng.",
  }[status];

  // Flutter chặn điều hướng tới đúng origin + path của VNP_RETURN_URL,
  // bỏ phần query VNPay, đóng WebView rồi đọc lại trạng thái đơn từ Supabase.
  // Nếu đọc HTML, app có thể nhận diện meta shopflow-payment-return bên dưới.
  return new Response(`<!doctype html>
<html lang="vi">
<head>
  <meta charset="utf-8">
  <meta name="viewport" content="width=device-width, initial-scale=1">
  <meta name="shopflow-payment-return" content="${status}">
  <title>Kết quả giao dịch VNPay</title>
</head>
<body>
  <main>
    <h1>Kết quả giao dịch VNPay</h1>
    <p>${message}</p>
    <p>Mã đơn: ${orderCode ?? "Chưa xác định"}</p>
  </main>
</body>
</html>`, {
    headers: {
      "Content-Type": "text/html; charset=utf-8",
      "Cache-Control": "no-store",
      "Content-Security-Policy": "default-src 'none'; frame-ancestors 'none'",
      "Referrer-Policy": "no-referrer",
      "X-Content-Type-Options": "nosniff",
    },
  });
}

Deno.serve(async (request) => {
  if (request.method !== "GET") return new Response(null, { status: 405, headers: { Allow: "GET" } });
  try {
    const query = new URL(request.url).searchParams;
    if (!await verifySignature(query, requireEnv("VNP_HASH_SECRET")) ||
        query.get("vnp_TmnCode") !== requireEnv("VNP_TMN_CODE")) {
      return page("failed", null);
    }

    // callbackOrderCode chỉ trả mã DH gồm chữ số nên an toàn khi đưa vào HTML.
    const orderCode = callbackOrderCode(query);
    const responseCode = query.get("vnp_ResponseCode");
    const transactionStatus = query.get("vnp_TransactionStatus");
    if (responseCode === "00" && transactionStatus === "00") return page("success", orderCode);
    if ((responseCode && responseCode !== "00") ||
        (transactionStatus && !["00", "01"].includes(transactionStatus))) return page("failed", orderCode);
    return page("pending", orderCode);
  } catch {
    return page("pending", null);
  }
});
