import {
  authenticate, errorResponse, ownedOrderPath, paymentConfig, paymentHeaders, startVnpayAttempt,
} from "../_shared/payment-start.ts";
import { supabaseRequest } from "../_shared/supabase.ts";

const forbidden = () => errorResponse("ORDER_ACCESS_DENIED", 403);

Deno.serve(async (request, info) => {
  if (request.method === "OPTIONS") return new Response(null, { status: 204, headers: paymentHeaders });
  if (request.method !== "POST") return errorResponse("METHOD_NOT_ALLOWED", 405);

  try {
    const caller = await authenticate(request);
    if (caller instanceof Response) return caller;

    const input = await request.json().catch(() => null);
    if (!input || typeof input !== "object" || Array.isArray(input) ||
        Object.keys(input).length !== 1 || !Number.isSafeInteger(input.order_id) || input.order_id <= 0) {
      return errorResponse("INVALID_REQUEST", 400);
    }

    const id = BigInt(input.order_id);
    const owned = await supabaseRequest(
      `${ownedOrderPath(id, caller)}&select=id::text,order_code,total_vnd::text`, caller.anonKey, caller.token,
    );
    if (!owned.ok) return errorResponse("CHECKOUT_UNAVAILABLE", 502);
    const [row] = await owned.json();
    if (row?.id !== id.toString()) return forbidden();

    const vnpay = paymentConfig(request, info.remoteAddr);
    if (vnpay instanceof Response) return vnpay;
    return await startVnpayAttempt({ id, code: row.order_code, total: BigInt(row.total_vnd) }, caller, vnpay, forbidden);
  } catch {
    console.error("retry_payment_unavailable");
    return errorResponse("CHECKOUT_UNAVAILABLE", 503);
  }
});
