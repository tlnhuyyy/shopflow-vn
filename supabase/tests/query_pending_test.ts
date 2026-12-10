import { queryOne } from "../functions/_shared/reconcile.ts";
import { createHmac } from "node:crypto";

Deno.test("signed QUERYDR 01 is persisted before returning; write errors fail closed", async () => {
  const original = fetch;
  const payload: Record<string, string> = {
    vnp_ResponseCode: "00", vnp_TransactionStatus: "01", vnp_TxnRef: "VP123",
    vnp_TmnCode: "DEMOV210", vnp_Command: "querydr", vnp_Amount: "500000",
  };
  const order = ["vnp_ResponseId", "vnp_Command", "vnp_ResponseCode", "vnp_Message", "vnp_TmnCode",
    "vnp_TxnRef", "vnp_Amount", "vnp_BankCode", "vnp_PayDate", "vnp_TransactionNo",
    "vnp_TransactionType", "vnp_TransactionStatus", "vnp_OrderInfo", "vnp_PromotionCode", "vnp_PromotionAmount"];
  payload.vnp_SecureHash = createHmac("sha512", "test-secret").update(order.map((key) => payload[key] ?? "").join("|")).digest("hex");
  const paths: string[] = [];
  let writeOk = true;
  const originalUrl = Deno.env.get("SUPABASE_URL");
  Deno.env.set("SUPABASE_URL", "https://db.test");
  globalThis.fetch = ((url: string | URL | Request, init?: RequestInit) => {
    const target = String(url);
    paths.push(target);
    if (target === "https://gateway.test/") return Promise.resolve(Response.json(payload));
    if (!target.endsWith("/rpc/record_querydr_pending")) throw new Error("Unexpected RPC");
    const body = JSON.parse(String(init?.body));
    if (body.p_txn_ref !== "VP123" || body.p_raw.vnp_TransactionStatus !== "01") throw new Error("Wrong evidence");
    return Promise.resolve(Response.json(writeOk, { status: writeOk ? 200 : 503 }));
  }) as typeof fetch;
  try {
    const claim = { txn_ref: "VP123", reason: "retry_requested", order_code: "DH123", amount_vnd: "5000",
      vnp_transaction_no: null, transaction_date: "2026-11-27T00:00:00Z", query_attempts: 1 };
    const config = { tmnCode: "DEMOV210", hashSecret: "test-secret", queryUrl: new URL("https://gateway.test/"), ipAddr: "127.0.0.1", serviceKey: "test-key" };
    if (await queryOne(claim, config) !== "still_pending" || paths.length !== 2) throw new Error("Pending evidence lost");
    writeOk = false;
    if (await queryOne(claim, config) !== "record_pending_failed") throw new Error("Write failure hidden");
  } finally {
    globalThis.fetch = original;
    if (originalUrl === undefined) Deno.env.delete("SUPABASE_URL"); else Deno.env.set("SUPABASE_URL", originalUrl);
  }
});
