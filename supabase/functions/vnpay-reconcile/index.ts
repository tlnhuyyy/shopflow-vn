import { queryOne, reconciliationConfig, type Claim } from "../_shared/reconcile.ts";
import { requireEnv, supabaseRequest } from "../_shared/supabase.ts";

function timingSafeEqualText(a: string, b: string): boolean {
  // So sánh bí mật không được thoát sớm ở ký tự đầu khác nhau.
  if (a.length !== b.length) return false;
  let diff = 0;
  for (let i = 0; i < a.length; i++) diff |= a.charCodeAt(i) ^ b.charCodeAt(i);
  return diff === 0;
}

Deno.serve(async (request) => {
  if (request.method !== "POST") {
    return Response.json({ error: "METHOD_NOT_ALLOWED" }, { status: 405 });
  }
  try {
    const secret = request.headers.get("x-reconcile-secret");
    if (!secret || !timingSafeEqualText(secret, requireEnv("RECONCILE_SECRET"))) {
      return Response.json({ error: "FORBIDDEN" }, { status: 403 });
    }

    const config = reconciliationConfig(requireEnv("SUPABASE_SERVICE_ROLE_KEY"));

    // Quét các lần thử quá hạn để bắt cả những lần IPN chưa xếp được việc đối soát.
    const swept = await supabaseRequest("/rest/v1/rpc/sweep_stale_payments", config.serviceKey, config.serviceKey, {});
    if (!swept.ok) console.error("vnpay_reconcile_sweep_failed", { status: swept.status });
    // Gắn cờ tra soát cho việc đã hết lượt hỏi.
    const flagged = await supabaseRequest("/rest/v1/rpc/flag_exhausted_reconciliations", config.serviceKey, config.serviceKey, {});
    if (!flagged.ok) console.error("vnpay_reconcile_flag_failed", { status: flagged.status });

    const claimed = await supabaseRequest("/rest/v1/rpc/claim_reconciliations", config.serviceKey, config.serviceKey, {
      p_limit: 20,
    });
    if (!claimed.ok) {
      console.error("vnpay_reconcile_claim_failed", { status: claimed.status });
      return Response.json({ error: "CLAIM_FAILED" }, { status: 502 });
    }
    const claims = await claimed.json() as Claim[];

    const outcomes: Record<string, number> = {};
    // Hỏi tuần tự để tuân theo giới hạn tần suất của VNPay.
    for (const claim of claims) {
      let result: string;
      try {
        result = await queryOne(claim, config);
      } catch {
        result = "query_threw";
      }
      console.info("vnpay_reconcile_item", { txnRef: claim.txn_ref, reason: claim.reason, result });
      outcomes[result] = (outcomes[result] ?? 0) + 1;
    }
    return Response.json({ claimed: claims.length, outcomes }, {
      headers: { "Cache-Control": "no-store" },
    });
  } catch {
    console.error("vnpay_reconcile_error");
    return Response.json({ error: "RECONCILE_UNAVAILABLE" }, { status: 503 });
  }
});
