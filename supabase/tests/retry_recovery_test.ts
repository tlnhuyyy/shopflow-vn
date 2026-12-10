import { startVnpayAttempt } from "../functions/_shared/payment-start.ts";
import { createHmac } from "node:crypto";

Deno.test("owner retry recovers through signed QUERYDR 91, then rechecks create guard", async () => {
  const originalFetch = fetch;
  const saved = new Map<string, string | undefined>();
  for (const [name, value] of Object.entries({ SUPABASE_URL: "https://db.test", VNP_QUERY_URL: "https://gateway.test/",
    VNP_TMN_CODE: "DEMOV210", VNP_HASH_SECRET: "test-secret", VNP_RECONCILE_IP: "127.0.0.1" })) {
    saved.set(name, Deno.env.get(name)); Deno.env.set(name, value);
  }
  const payload: Record<string, string> = { vnp_ResponseCode: "91", vnp_TxnRef: "VP123",
    vnp_TmnCode: "DEMOV210", vnp_Command: "querydr" };
  const fields = ["vnp_ResponseId", "vnp_Command", "vnp_ResponseCode", "vnp_Message", "vnp_TmnCode",
    "vnp_TxnRef", "vnp_Amount", "vnp_BankCode", "vnp_PayDate", "vnp_TransactionNo",
    "vnp_TransactionType", "vnp_TransactionStatus", "vnp_OrderInfo", "vnp_PromotionCode", "vnp_PromotionAmount"];
  payload.vnp_SecureHash = createHmac("sha512", "test-secret").update(fields.map(key => payload[key] ?? "").join("|")).digest("hex");
  let attempts = 0, marked = false;
  globalThis.fetch = ((url: string | URL | Request, init?: RequestInit) => {
    const target = new URL(String(url));
    const body = init?.body ? JSON.parse(String(init.body)) : {};
    let response: Response;
    if (target.pathname.includes("create_payment_attempt")) {
      attempts++;
      response = marked ? Response.json([{txn_ref:"VP123", amount_vnd:"5000", created_at:new Date().toISOString()}])
        : Response.json({ code:"P0001", message:"PAYMENT_UNDER_RECONCILIATION" }, {status:400});
    } else if (target.pathname.endsWith("enqueue_retry_for_order")) {
      response = Response.json("queued");
    } else if (target.pathname.endsWith("claim_order_reconciliation")) {
      if (body.p_order_id !== "123") throw new Error("Cross-order claim");
      response = Response.json([{txn_ref:"VP123", order_code:"DH123", amount_vnd:"5000", reason:"retry_requested",
        vnp_transaction_no:null, transaction_date:new Date().toISOString(), query_attempts:1}]);
    } else if (target.hostname === "gateway.test") {
      response = Response.json(payload);
    } else if (target.pathname.endsWith("mark_querydr_not_found")) {
      marked = true; response = Response.json(true);
    } else if (target.pathname === "/rest/v1/orders") {
      if (target.searchParams.get("user_id") !== "eq.owner") throw new Error("Missing ownership filter");
      response = Response.json([{expires_at:new Date(Date.now()+60000).toISOString(), status:"pending_payment", payment_status:"unpaid"}]);
    } else throw new Error("Unexpected request");
    return Promise.resolve(response);
  }) as typeof fetch;
  const config = {tmnCode:"DEMOV210", hashSecret:"test-secret", payUrl:new URL("https://gateway.test/vpcpay.html"),
    returnUrl:new URL("https://db.test/return"), ipAddr:"127.0.0.1", serviceKey:"service-key"};
  try {
    const run = () => startVnpayAttempt({id:123n,code:"DH123",total:5000n},
      {anonKey:"anon-key",token:"owner-jwt",userId:"owner"}, config, () => new Response(null,{status:403}));
    const response = await run();
    if (response.status !== 200 || attempts !== 2 || !(await response.json()).payment_url) throw new Error("Owner recovery did not recheck state");
    payload.vnp_SecureHash = "0".repeat(128);
    attempts = 0; marked = false;
    const refused = await run();
    if (refused.status !== 409 || marked || attempts !== 1) throw new Error("Invalid gateway evidence unlocked payment");
  } finally {
    globalThis.fetch = originalFetch;
    for (const [name,value] of saved) { if (value === undefined) Deno.env.delete(name); else Deno.env.set(name,value); }
  }
});
