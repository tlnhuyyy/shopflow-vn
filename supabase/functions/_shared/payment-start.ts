import { isIP } from "node:net";
import { checkoutCors } from "./cors.ts";
import { requireEnv, supabaseRequest } from "./supabase.ts";
import { buildPaymentUrl, isSupportedPaymentAmount } from "./vnpay.ts";
import { reconcileOrder } from "./reconcile.ts";

export const paymentHeaders = { ...checkoutCors, "Cache-Control": "no-store" };
export type Order = { id: bigint; code: string; total: bigint };
type Caller = { anonKey: string; token: string; userId: string };

export function errorResponse(error: string, status: number, order?: Order): Response {
  return Response.json({ error, ...(order ? { order_code: order.code } : {}) }, {
    status, headers: paymentHeaders,
  });
}

export async function authenticate(request: Request): Promise<Caller | Response> {
  const bearer = request.headers.get("Authorization")?.match(/^Bearer ([^\s,]+)$/i);
  if (!bearer) return errorResponse("UNAUTHENTICATED", 401);
  const token = bearer[1];
  const anonKey = requireEnv("SUPABASE_ANON_KEY");
  const auth = await supabaseRequest("/auth/v1/user", anonKey, token);
  if (!auth.ok) {
    return [400, 401, 403].includes(auth.status)
      ? errorResponse("UNAUTHENTICATED", 401)
      : errorResponse("AUTH_UNAVAILABLE", 503);
  }
  const { id: userId } = await auth.json();
  if (typeof userId !== "string" || !userId) return errorResponse("UNAUTHENTICATED", 401);
  return { anonKey, token, userId };
}

export function ownedOrderPath(id: bigint, caller: Caller): string {
  // Lọc theo chủ đơn vì RLS cũng cho admin đọc đơn.
  return `/rest/v1/orders?id=eq.${id}&user_id=eq.${encodeURIComponent(caller.userId)}`;
}

export function paymentConfig(request: Request, remoteAddr: Deno.Addr) {
  const tmnCode = requireEnv("VNP_TMN_CODE");
  const hashSecret = requireEnv("VNP_HASH_SECRET");
  const payUrl = new URL(requireEnv("VNP_PAY_URL"));
  const returnUrl = new URL(requireEnv("VNP_RETURN_URL"));
  if (!/^[a-z0-9]{8}$/i.test(tmnCode) || payUrl.protocol !== "https:" ||
      !payUrl.pathname.endsWith("/vpcpay.html") || payUrl.search || payUrl.hash ||
      payUrl.username || payUrl.password || returnUrl.protocol !== "https:" ||
      returnUrl.username || returnUrl.password || returnUrl.hash || returnUrl.href.length > 255) {
    throw new Error("Invalid VNPay configuration");
  }
  const ipAddr = [request.headers.get("cf-connecting-ip"),
    request.headers.get("x-forwarded-for")?.split(",")[0]?.trim(),
    remoteAddr.transport === "tcp" ? remoteAddr.hostname : null]
    .find((value): value is string => typeof value === "string" && isIP(value) !== 0);
  if (!ipAddr) return errorResponse("CLIENT_IP_UNAVAILABLE", 503);
  return { tmnCode, hashSecret, payUrl, returnUrl, ipAddr, serviceKey: requireEnv("SUPABASE_SERVICE_ROLE_KEY") };
}

export function orderResponse(order: Order, paymentUrl: string | null): Response {
  // Ghi bigint trực tiếp để giữ chính xác giá trị số nguyên.
  return new Response(
    `{"order_id":${order.id},"order_code":${JSON.stringify(order.code)},` +
      `"total_vnd":${order.total},"payment_url":${JSON.stringify(paymentUrl)}}`,
    { headers: { ...paymentHeaders, "Content-Type": "application/json" } },
  );
}

const attemptStatuses = new Map([
  ["ORDER_ALREADY_PAID", 409],
  ["ORDER_CANCELLED", 409],
  ["PAYMENT_WINDOW_CLOSED", 409],
  // Trả 409 khi đơn còn việc đối soát hoặc có giao dịch bị đảo.
  // Đây là xung đột trạng thái trong lúc chờ đối soát.
  ["PAYMENT_UNDER_RECONCILIATION", 409],
  ["NOT_A_VNPAY_ORDER", 422],
  ["VNPAY_ZERO_AMOUNT", 422],
]);

export async function startVnpayAttempt(
  order: Order,
  caller: Caller,
  config: Exclude<ReturnType<typeof paymentConfig>, Response>,
  missingOrder: () => Response,
  allowReconciliation = true,
): Promise<Response> {
  const { serviceKey, ...vnpay } = config;
  const attempted = await supabaseRequest(
    "/rest/v1/rpc/create_payment_attempt?select=txn_ref,amount_vnd::text,created_at",
    serviceKey, serviceKey, { p_order_id: order.id.toString() },
  );
  if (!attempted.ok) {
    const { code, message } = await attempted.json().catch(() => ({}));
    if (code === "P0001" && message === "ORDER_NOT_FOUND") return missingOrder();
    const status = code === "P0001" ? attemptStatuses.get(message) : undefined;
    // Gọi RPC xếp việc đối soát trong một giao dịch riêng.
    // raise exception trong create_payment_attempt hoàn tác mọi ghi chép cùng giao dịch.
    if (status === 409 && message === "PAYMENT_UNDER_RECONCILIATION") {
      // Giới hạn thời gian xếp việc để khách sớm nhận mã 409. Lượt quét định kỳ có thể xếp lại.
      // Chỉ ghi thành công khi RPC xác nhận đã xếp việc.
      try {
        const ketQua = await Promise.race([
          supabaseRequest("/rest/v1/rpc/enqueue_retry_for_order",
            serviceKey, serviceKey, { p_order_id: order.id.toString() })
            .then(async (r) => (r.ok ? await r.json().catch(() => null) : null)),
          new Promise<"timeout">((ok) => setTimeout(() => ok("timeout"), 3000)),
        ]);
        console.info("payment_retry_enqueue_result", {
          orderId: order.id.toString(),
          ketQua,
          daTaoViec: ketQua === "queued",
        });
      } catch {
        // Ghi log lỗi xếp việc rồi tiếp tục xử lý yêu cầu thanh toán lại.
        console.error("payment_retry_enqueue_failed", { orderId: order.id.toString() });
      }
      // Thanh toán lại dùng phiên của khách. Kết quả đã xác minh từ VNPay mới được dùng
      // để xử lý hàng đợi đối soát.
      if (allowReconciliation) {
        try {
          const doiSoat = await reconcileOrder(order.id, serviceKey);
          if (doiSoat.resolved) {
            return await startVnpayAttempt(order, caller, config, missingOrder, false);
          }
          // Nếu VNPay không phản hồi và lần thử chưa có tín hiệu từ cổng, SQL cho
          // ký lại URL trên txn_ref cũ trong giới hạn số lần mở khóa.
          if (doiSoat.unreachable) {
            const unlocked = await supabaseRequest("/rest/v1/rpc/mark_querydr_unreachable",
              serviceKey, serviceKey, { p_order_id: order.id.toString() });
            const moKhoa = unlocked.ok && await unlocked.json().catch(() => false) === true;
            console.warn("payment_retry_querydr_unreachable", { orderId: order.id.toString(), moKhoa });
            if (moKhoa) return await startVnpayAttempt(order, caller, config, missingOrder, false);
          }
        } catch {
          console.error("payment_retry_reconcile_failed", { orderId: order.id.toString() });
        }
      }
    }
    if (status) return errorResponse(message, status, order);
    console.error("payment_attempt_database_error", { status: attempted.status, sqlstate: code });
    return errorResponse("CHECKOUT_UNAVAILABLE", 502, order);
  }
  const [attempt] = await attempted.json();
  const amount = BigInt(attempt.amount_vnd);
  if (amount !== order.total) throw new Error("Payment attempt amount differs from order");
  if (!isSupportedPaymentAmount(amount)) return errorResponse("VNPAY_AMOUNT_OUT_OF_RANGE", 422, order);

  // Projection trả bigint dưới dạng text cùng expires_at sau khi gọi RPC.
  const saved = await supabaseRequest(`${ownedOrderPath(order.id, caller)}&select=expires_at,status,payment_status`,
    caller.anonKey, caller.token);
  if (!saved.ok) return errorResponse("CHECKOUT_UNAVAILABLE", 502, order);
  const [paymentOrder] = await saved.json();
  if (!paymentOrder) return missingOrder();
  if (paymentOrder.payment_status === "paid") return errorResponse("ORDER_ALREADY_PAID", 409, order);
  if (paymentOrder.status === "cancelled") return errorResponse("ORDER_CANCELLED", 409, order);
  // Dùng giờ hiện tại để kiểm hạn thanh toán. Dùng payments.created_at để
  // vnp_CreateDate của PAY khớp vnp_TransactionDate trong QUERYDR.
  const bayGio = new Date();
  const createdAt = new Date(attempt.created_at);
  const expiresAt = new Date(paymentOrder.expires_at ?? 0);
  if (!Number.isFinite(createdAt.getTime())) return errorResponse("CHECKOUT_UNAVAILABLE", 502, order);
  if (paymentOrder.status !== "pending_payment" || !Number.isFinite(expiresAt.getTime()) ||
      Math.floor(expiresAt.getTime() / 1000) <= Math.floor(bayGio.getTime() / 1000)) {
    return errorResponse("PAYMENT_WINDOW_CLOSED", 409, order);
  }
  return orderResponse(order, await buildPaymentUrl({
    ...vnpay, amountVnd: amount, txnRef: attempt.txn_ref, orderCode: order.code,
    createdAt, expiresAt,
  }));
}
