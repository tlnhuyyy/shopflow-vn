import {
  authenticate, errorResponse, orderResponse, ownedOrderPath, paymentConfig,
  paymentHeaders, startVnpayAttempt, type Order,
} from "../_shared/payment-start.ts";
import { supabaseRequest } from "../_shared/supabase.ts";
import { isSupportedPaymentAmount } from "../_shared/vnpay.ts";

const placeOrderStatuses = new Map([
  ["UNAUTHENTICATED", 401],
  ["ADDRESS_NOT_FOUND", 404],
  ["CART_EMPTY", 409],
  // Trả mã lỗi từ prepare_checkout để app hiển thị đúng nguyên nhân.
  ["CART_ITEMS_UNAVAILABLE", 409],
  ["CART_STOCK_UNAVAILABLE", 409],
  ["VNPAY_AMOUNT_OUT_OF_RANGE", 422],
  ["SHIPPING_ADDRESS_INVALID", 422],
  ["SHIPPING_FEE_UNAVAILABLE", 422],
  ["COUPON_INVALID", 422],
  // Hai mã cùng loại hoặc cùng một mã nhập vào cả hai ô.
  ["COUPON_SAME_TYPE", 422],
  ["VARIATION_REQUIRED", 422],
  ["ORDER_TOTAL_TOO_LARGE", 422],
  ["VNPAY_ZERO_AMOUNT", 422],
]);
const requestFields = new Set(["address_id", "method", "coupon_code", "ship_coupon_code", "note"]);

Deno.serve(async (request, info) => {
  if (request.method === "OPTIONS") return new Response(null, { status: 204, headers: paymentHeaders });
  if (request.method !== "POST") return errorResponse("METHOD_NOT_ALLOWED", 405);
  let order: Order | undefined;

  try {
    const caller = await authenticate(request);
    if (caller instanceof Response) return caller;
    const { anonKey, token } = caller;

    const input = await request.json().catch(() => null);
    if (!input || typeof input !== "object" || Array.isArray(input) ||
        Object.keys(input).some((key) => !requestFields.has(key))) {
      return errorResponse("INVALID_REQUEST", 400);
    }
    const { address_id, method, coupon_code, ship_coupon_code, note } = input;
    if (!Number.isSafeInteger(address_id) || address_id <= 0 ||
        (method !== "cod" && method !== "vnpay") ||
        (coupon_code != null && typeof coupon_code !== "string") ||
        (ship_coupon_code != null && typeof ship_coupon_code !== "string") ||
        (note != null && typeof note !== "string")) {
      return errorResponse("INVALID_REQUEST", 400);
    }

    // Kiểm tra cấu hình VNPay trước khi place_order xoá các món đã đặt khỏi giỏ.
    const vnpay = method === "vnpay" ? paymentConfig(request, info.remoteAddr) : null;
    if (vnpay instanceof Response) return vnpay;
    const placed = await supabaseRequest(
      "/rest/v1/rpc/place_order?select=order_id::text,order_code,total_vnd::text",
      anonKey, token,
      {
        p_address_id: address_id, p_method: method, p_coupon_code: coupon_code ?? null,
        p_ship_coupon_code: ship_coupon_code ?? null, p_note: note ?? null,
      },
    );
    if (!placed.ok) {
      const { code, message } = await placed.json().catch(() => ({}));
      const status = code === "P0001" ? placeOrderStatuses.get(message) : undefined;
      if (status) return errorResponse(message, status);
      console.error("checkout_database_error", { stage: "place_order", status: placed.status, sqlstate: code });
      return errorResponse("CHECKOUT_UNAVAILABLE", 502);
    }
    const [row] = await placed.json();
    order = { id: BigInt(row.order_id), code: row.order_code, total: BigInt(row.total_vnd) };
    if (!vnpay) return orderResponse(order, null);
    // prepare_checkout kiểm tra số tiền trước khi tạo đơn. Nếu vẫn rơi vào nhánh này,
    // trả kèm order_code để app có thể mở lại đơn đã tạo.
    if (!isSupportedPaymentAmount(order.total)) return errorResponse("VNPAY_AMOUNT_OUT_OF_RANGE", 422, order);

    const owned = await supabaseRequest(`${ownedOrderPath(order.id, caller)}&select=id::text`, anonKey, token);
    if (!owned.ok) return errorResponse("CHECKOUT_UNAVAILABLE", 502, order);
    const [ownedRow] = await owned.json();
    const missingOrder = () => errorResponse("ORDER_NOT_FOUND", 404);
    if (ownedRow?.id !== order.id.toString()) return missingOrder();
    return await startVnpayAttempt(order, caller, vnpay, missingOrder);
  } catch {
    console.error("checkout_unavailable", { orderCode: order?.code });
    return errorResponse("CHECKOUT_UNAVAILABLE", 503, order);
  }
});
