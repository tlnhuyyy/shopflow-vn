// Shared verified QUERYDR path for the operations worker and authenticated retry.
// The worker keeps its operations-secret gate; retry-payment checks ownership
// before invoking this module. Never accept a client's claimed gateway outcome.
import { ketLuanDuocDoiSoat } from "./ipn-results.ts";
import { requireEnv, supabaseRequest } from "./supabase.ts";
import {
  buildQueryDrRequest, newRequestId, readQueryDrOutcome, verifyQueryDrResponse,
} from "./vnpay.ts";

export type Claim = {
  txn_ref: string;
  reason: string;
  order_code: string;
  amount_vnd: string;
  vnp_transaction_no: string | null;
  transaction_date: string;
  query_attempts: number;
};

export async function queryOne(claim: Claim, config: {
  tmnCode: string;
  hashSecret: string;
  queryUrl: URL;
  ipAddr: string;
  serviceKey: string;
}): Promise<string> {
  const body = await buildQueryDrRequest({
    tmnCode: config.tmnCode,
    hashSecret: config.hashSecret,
    requestId: newRequestId(),
    txnRef: claim.txn_ref,
    orderCode: claim.order_code,
    transactionDate: new Date(claim.transaction_date),
    createdAt: new Date(),
    ipAddr: config.ipAddr,
  });

  // 0029: chỉ lỗi ở CHÍNH lượt gọi cổng (hết giờ, mạng) mới là "unreachable".
  // Lỗi ghi DB phía sau (vd record_querydr_pending) phải nổi lên như cũ để
  // không bao giờ bị hiểu nhầm thành "VNPay không trả lời".
  let response: Response;
  try {
    response = await fetch(config.queryUrl, {
      method: "POST",
      headers: { "Content-Type": "application/json" },
      body: JSON.stringify(body),
      redirect: "error",
      signal: AbortSignal.timeout(8000),
    });
  } catch {
    return "query_unreachable";
  }
  if (!response.ok) return "query_http_error";

  const payload = await response.json().catch(() => null);
  if (!payload || typeof payload !== "object" || Array.isArray(payload)) return "query_bad_payload";
  // Fail-closed. Chữ ký không khớp thì KHÔNG áp kết quả, và việc nằm lại hàng đợi.
  if (!await verifyQueryDrResponse(payload as Record<string, unknown>, config.hashSecret)) {
    console.error("vnpay_querydr_bad_signature", { txnRef: claim.txn_ref });
    return "query_bad_signature";
  }

  // Chữ ký đúng chỉ cho biết phản hồi do VNPay phát ra. Phải đối chiếu thêm
  // txn_ref và mã terminal, nếu không một phản hồi thành công của giao dịch
  // khác cùng số tiền có thể bị ghi cho txn_ref đang hỏi.
  const fields = payload as Record<string, unknown>;
  if (fields.vnp_TxnRef !== claim.txn_ref ||
      fields.vnp_TmnCode !== config.tmnCode ||
      fields.vnp_Command !== "querydr") {
    console.error("vnpay_querydr_mismatched_response", { txnRef: claim.txn_ref });
    return "query_mismatched_response";
  }

  const outcome = readQueryDrOutcome(payload as Record<string, unknown>);
  // '00' của vnp_ResponseCode chỉ nói CÂU HỎI thành công. Chưa kết luận được thì
  // để nguyên việc trong hàng đợi cho lần chạy sau.
  if (outcome.kind === "query_failed") {
    // Mã 91 = VNPay không tìm thấy giao dịch được hỏi.
    //
    // Lý do: sweep_stale_payments xếp hàng MỌI lần
    // thử treo quá hạn, kể cả đơn khách chỉ mở ra rồi bỏ dở. Nếu 91 cũng để việc
    // nằm lại thì guard chặn thanh toán lại giữ khóa mãi, và khách không thể thanh toán lại
    // được một đơn họ chưa hề trả đồng nào.
    //
    // Mã 91 không được đóng việc đã có tín hiệu thật từ VNPay. Việc sinh từ IPN
    // '01' hoặc '04' nghĩa là ngân hàng đã động tới tiền; lúc đó 91 chỉ có
    // nghĩa "chưa thấy", không phải "không có". Phép lọc theo reason nằm trong
    // mark_querydr_not_found, ở tầng SQL, cùng một giao dịch với việc mở khóa.
    if (outcome.responseCode === "91") {
      const marked = await supabaseRequest(
        "/rest/v1/rpc/mark_querydr_not_found", config.serviceKey, config.serviceKey,
        { p_txn_ref: claim.txn_ref },
      );
      if (!marked.ok) return "resolve_failed";
      // false = việc này có tín hiệu thật, SQL từ chối đóng. Giữ nguyên hàng đợi.
      return await marked.json() === true ? "resolved_khong_tim_thay" : "van_treo_co_tin_hieu_that";
    }
    // 94 (yêu cầu trùng), 02/03/97 (lỗi phía mình), 99 (lỗi khác): đều là lỗi tạm
    // hoặc lỗi cấu hình. Giữ việc lại; hết lượt hỏi thì flag_exhausted gắn cờ.
    return "query_failed_" + outcome.responseCode;
  }
  if (outcome.kind === "still_pending") {
    // A signed 01 is evidence even when the queue reason remains retry_requested.
    // Persist it before returning so a later 91 cannot reopen this payment.
    const recorded = await supabaseRequest(
      "/rest/v1/rpc/record_querydr_pending", config.serviceKey, config.serviceKey,
      { p_txn_ref: claim.txn_ref, p_raw: payload },
    );
    return recorded.ok && await recorded.json() === true ? "still_pending" : "record_pending_failed";
  }

  // Đi qua đúng confirm_payment như IPN, nên mọi guard chống trùng vẫn nguyên vẹn.
  const confirmed = await supabaseRequest("/rest/v1/rpc/confirm_payment", config.serviceKey, config.serviceKey, {
    p_txn_ref: claim.txn_ref,
    p_amount_vnd: outcome.amountVnd,
    p_vnp_transaction_no: outcome.transactionNo ?? claim.vnp_transaction_no,
    p_response_code: String((payload as Record<string, unknown>).vnp_ResponseCode ?? ""),
    p_transaction_status: outcome.transactionStatus,
    p_bank_code: typeof (payload as Record<string, unknown>).vnp_BankCode === "string"
      ? (payload as Record<string, string>).vnp_BankCode
      : null,
    p_raw: payload,
  });
  if (!confirmed.ok) return "confirm_failed";
  const result = String(await confirmed.json());
  // Chỉ đóng việc với các kết quả đã kết luận được (danh sách trắng).
  // reversed_transaction, invalid_amount hay amount_mismatch phải để lại hàng
  // đợi vì chưa biết tiền đang ở đâu.
  if (!ketLuanDuocDoiSoat.has(result)) return "van_treo_" + result;

  const resolved = await supabaseRequest("/rest/v1/rpc/resolve_reconciliation", config.serviceKey, config.serviceKey, {
    p_txn_ref: claim.txn_ref,
    p_resolution: String(result),
  });
  return resolved.ok ? "resolved_" + String(result) : "resolve_failed";
}

export function reconciliationConfig(serviceKey: string) {
  const queryUrl = new URL(requireEnv("VNP_QUERY_URL"));
  if (queryUrl.protocol !== "https:" || queryUrl.search || queryUrl.hash ||
      queryUrl.username || queryUrl.password) throw new Error("Invalid VNPay query URL");
  return { tmnCode: requireEnv("VNP_TMN_CODE"), hashSecret: requireEnv("VNP_HASH_SECRET"),
    queryUrl, ipAddr: requireEnv("VNP_RECONCILE_IP"), serviceKey };
}

// Only called AFTER the caller's ownership has been verified by retry-payment.
// The service-only RPC claims this order atomically with the worker's same cooldown.
// 0029: "unreachable" = VNPay KHÔNG trả lời (hết giờ, lỗi mạng, HTTP lỗi, thân
// rỗng). Khác hẳn với một câu trả lời có chữ ký nói "đang chờ": câu đó là tín
// hiệu thật và không bao giờ được dùng để mở khoá.
export type ReconcileOutcome = { resolved: boolean; unreachable: boolean };

export async function reconcileOrder(orderId: bigint, serviceKey: string): Promise<ReconcileOutcome> {
  const config = reconciliationConfig(serviceKey);
  const claimed = await supabaseRequest("/rest/v1/rpc/claim_order_reconciliation", serviceKey, serviceKey,
    { p_order_id: orderId.toString() });
  if (!claimed.ok) return { resolved: false, unreachable: false };
  const claims = await claimed.json() as Claim[];
  let resolved = false;
  let unreachable = false;
  for (const claim of claims) {
    let result: string;
    try {
      result = await queryOne(claim, config);
    } catch {
      // Lỗi ngoài lượt gọi cổng (ghi DB...): KHÔNG coi là unreachable.
      result = "query_internal_error";
    }
    resolved = result.startsWith("resolved_") || resolved;
    unreachable = unreachable ||
      result === "query_unreachable" || result === "query_http_error" || result === "query_bad_payload";
  }
  return { resolved, unreachable };
}

