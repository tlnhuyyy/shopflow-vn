import { ipnResults } from "../_shared/ipn-results.ts";
import { requireEnv, supabaseRequest } from "../_shared/supabase.ts";
import { callbackAmountVnd, verifySignature } from "../_shared/vnpay.ts";

function reply(RspCode: string, Message: string): Response {
  return Response.json({ RspCode, Message }, { status: 200, headers: { "Cache-Control": "no-store" } });
}

function systemError(): Response {
  return reply("99", "Processing error");
}

// Nếu confirm_payment lỗi, PostgreSQL hoàn tác thay đổi nhưng tiền có thể đã bị trừ.
// Gọi enqueue_reconciliation trong một giao dịch riêng để giữ việc tra soát.
// Hàm này bắt lỗi của chính nó để IPN còn trả được mã lỗi.
async function queueForReconciliation(txnRef: string | null, raw: unknown): Promise<void> {
  if (!txnRef) return;
  try {
    const serviceKey = requireEnv("SUPABASE_SERVICE_ROLE_KEY");
    const queued = await supabaseRequest("/rest/v1/rpc/enqueue_reconciliation", serviceKey, serviceKey, {
      p_txn_ref: txnRef,
      p_reason: "ipn_failed",
      p_raw: raw ?? null,
    });
    console.info("vnpay_ipn_reconciliation_queued", { txnRef, ok: queued.ok, status: queued.status });
  } catch {
    // Ghi log để người vận hành kiểm tra khi xếp việc đối soát thất bại.
    console.error("vnpay_ipn_reconciliation_queue_failed", { txnRef });
  }
}

Deno.serve(async (request) => {
  if (request.method !== "GET") return reply("99", "Unsupported method");
  let txnRef: string | null = null;
  let raw: Record<string, string | null> | null = null;
  try {
    const query = new URL(request.url).searchParams;
    if (!await verifySignature(query, requireEnv("VNP_HASH_SECRET")) ||
        query.get("vnp_TmnCode") !== requireEnv("VNP_TMN_CODE")) {
      return reply("97", "Invalid signature");
    }

    txnRef = query.get("vnp_TxnRef");
    // ERD chỉ sinh VP + sequence. Giới hạn giá trị dùng để tra cứu và ghi log.
    if (!txnRef || !/^VP\d{1,19}$/.test(txnRef)) return reply("01", "Order not found");
    const amount = callbackAmountVnd(query.get("vnp_Amount"));
    const transactionNo = query.get("vnp_TransactionNo");
    const responseCode = query.get("vnp_ResponseCode");
    const transactionStatus = query.get("vnp_TransactionStatus");
    const bankCode = query.get("vnp_BankCode");
    // Chỉ giữ trường đối soát cần thiết, kể cả trong raw_response.
    raw = {
      vnp_TxnRef: txnRef,
      vnp_Amount: query.get("vnp_Amount"),
      vnp_TransactionNo: transactionNo,
      vnp_ResponseCode: responseCode,
      vnp_TransactionStatus: transactionStatus,
      vnp_BankCode: bankCode,
      vnp_PayDate: query.get("vnp_PayDate"),
    };
    const serviceKey = requireEnv("SUPABASE_SERVICE_ROLE_KEY");
    const confirmed = await supabaseRequest("/rest/v1/rpc/confirm_payment", serviceKey, serviceKey, {
      p_txn_ref: txnRef,
      p_amount_vnd: amount,
      p_vnp_transaction_no: transactionNo,
      p_response_code: responseCode,
      p_transaction_status: transactionStatus,
      p_bank_code: bankCode,
      p_raw: raw,
    });
    if (!confirmed.ok) {
      console.error("vnpay_ipn_rpc_error", { txnRef, status: confirmed.status });
      await queueForReconciliation(txnRef, raw);
      return systemError();
    }

    const result = await confirmed.json();
    const outcome = ipnResults.get(result);
    if (!outcome) {
      console.error("vnpay_ipn_unknown_result", { txnRef });
      await queueForReconciliation(txnRef, raw);
      return systemError();
    }
    console.info("vnpay_ipn_result", { txnRef, result });
    return reply(outcome[0], outcome[1]);
  } catch {
    console.error("vnpay_ipn_error", { txnRef });
    await queueForReconciliation(txnRef, raw);
    return systemError();
  }
});
