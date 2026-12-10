const encoder = new TextEncoder();
const vietnamOffsetMs = 7 * 60 * 60 * 1000;
const orderInfoPrefix = "Thanh toan don hang ";

// Tạo URL và xác minh chữ ký cùng dùng cách mã hóa form như mẫu PHP của VNPay.
// Dấu cách phải thành '+' để chuỗi ký khớp.
function encodeField(value: string): string {
  return encodeURIComponent(value)
    .replace(/%20/g, "+")
    .replace(/[!'()*~]/g, (char) => `%${char.charCodeAt(0).toString(16).toUpperCase()}`);
}

function signingQuery(query: URLSearchParams): string {
  return [...query.keys()]
    .filter((key) => key.startsWith("vnp_") &&
      key !== "vnp_SecureHash" && key !== "vnp_SecureHashType")
    .sort()
    .map((key) => `${encodeField(key)}=${encodeField(query.get(key)!)}`)
    .join("&");
}

async function hmac(query: string, hashSecret: string): Promise<Uint8Array> {
  const key = await crypto.subtle.importKey(
    "raw", encoder.encode(hashSecret), { name: "HMAC", hash: "SHA-512" }, false, ["sign"],
  );
  return new Uint8Array(await crypto.subtle.sign("HMAC", key, encoder.encode(query)));
}

function vietnamDate(date: Date): string {
  return new Date(date.getTime() + vietnamOffsetMs).toISOString()
    .slice(0, 19).replace(/[-T:]/g, "");
}

export type PaymentConfig = {
  tmnCode: string;
  hashSecret: string;
  payUrl: URL;
  returnUrl: URL;
};

type PaymentParams = PaymentConfig & {
  txnRef: string;
  amountVnd: bigint;
  orderCode: string;
  ipAddr: string;
  createdAt: Date;
  expiresAt: Date;
};

export function isSupportedPaymentAmount(amountVnd: bigint): boolean {
  // Cổng PAY công bố tối thiểu 5.000đ và vnp_Amount tối đa 12 chữ số.
  return amountVnd >= 5_000n && amountVnd <= 9_999_999_999n;
}

export async function buildPaymentUrl(params: PaymentParams): Promise<string> {
  if (!isSupportedPaymentAmount(params.amountVnd)) throw new Error("Invalid VNPay amount");
  const createDate = vietnamDate(params.createdAt);
  const expireDate = vietnamDate(params.expiresAt);
  if (expireDate <= createDate) throw new Error("Invalid VNPay expiry");

  const query = signingQuery(new URLSearchParams({
    vnp_Version: "2.1.0",
    vnp_Command: "pay",
    vnp_TmnCode: params.tmnCode,
    vnp_Amount: (params.amountVnd * 100n).toString(),
    vnp_CurrCode: "VND",
    vnp_TxnRef: params.txnRef,
    vnp_OrderInfo: orderInfoPrefix + params.orderCode,
    vnp_OrderType: "other",
    vnp_Locale: "vn",
    vnp_ReturnUrl: params.returnUrl.href,
    vnp_IpAddr: params.ipAddr,
    vnp_CreateDate: createDate,
    vnp_ExpireDate: expireDate,
  }));
  const bytes = await hmac(query, params.hashSecret);
  const hash = Array.from(bytes, (byte) => byte.toString(16).padStart(2, "0")).join("");
  const url = new URL(params.payUrl);
  url.search = `${query}&vnp_SecureHash=${hash}`;
  return url.href;
}

export async function verifySignature(query: URLSearchParams, hashSecret: string): Promise<boolean> {
  const supplied = query.get("vnp_SecureHash");
  if (!supplied || !/^[0-9a-f]{128}$/i.test(supplied)) return false;
  const seen = new Set<string>();
  for (const key of query.keys()) {
    if (!key.startsWith("vnp_")) continue;
    if (seen.has(key)) return false;
    seen.add(key);
  }

  const expected = await hmac(signingQuery(query), hashSecret);
  // Cả hai chữ ký đều dài 64 byte. Luôn so hết, kể cả byte đầu tiên sai.
  let diff = 0;
  for (let i = 0; i < expected.length; i++) {
    diff |= expected[i] ^ Number.parseInt(supplied.slice(i * 2, i * 2 + 2), 16);
  }
  return diff === 0;
}

export function callbackAmountVnd(value: string | null): number | null {
  if (!value || !/^\d{1,12}$/.test(value)) return null;
  const scaled = Number(value);
  return scaled > 0 && scaled % 100 === 0 ? scaled / 100 : null;
}

export function callbackOrderCode(query: URLSearchParams): string | null {
  const info = query.get("vnp_OrderInfo");
  if (!info?.startsWith(orderInfoPrefix)) return null;
  const code = info.slice(orderInfoPrefix.length);
  return /^DH\d{11,25}$/.test(code) ? code : null;
}

// QUERYDR hỏi VNPay theo txn_ref khi IPN chưa cho kết quả cuối hoặc xử lý thất bại.
// Thứ tự trường phản hồi theo đặc tả VNPay v2.1.0, mục 2.5.4.
// vnp_OrderInfo đứng sau vnp_TransactionStatus và trước các trường khuyến mãi.
// Phản hồi có chữ ký sai được giữ lại để đối soát ở lần sau.
const queryDrRequestOrder = [
  "vnp_RequestId", "vnp_Version", "vnp_Command", "vnp_TmnCode", "vnp_TxnRef",
  "vnp_TransactionDate", "vnp_CreateDate", "vnp_IpAddr", "vnp_OrderInfo",
] as const;

const queryDrResponseOrder = [
  "vnp_ResponseId", "vnp_Command", "vnp_ResponseCode", "vnp_Message", "vnp_TmnCode",
  "vnp_TxnRef", "vnp_Amount", "vnp_BankCode", "vnp_PayDate", "vnp_TransactionNo",
  "vnp_TransactionType", "vnp_TransactionStatus", "vnp_OrderInfo",
  "vnp_PromotionCode", "vnp_PromotionAmount",
] as const;

export type QueryDrParams = {
  tmnCode: string;
  hashSecret: string;
  requestId: string;
  txnRef: string;
  orderCode: string;
  transactionDate: Date;
  createdAt: Date;
  ipAddr: string;
};

// QUERYDR nối trường bằng dấu | và giữ nguyên giá trị. PAY ký query string đã mã hóa.
function pipeJoin(fields: readonly string[], values: Record<string, string>): string {
  return fields.map((field) => values[field] ?? "").join("|");
}

export function newRequestId(): string {
  // vnp_RequestId tối đa 32 ký tự và phải duy nhất cho mỗi lần hỏi.
  return crypto.randomUUID().replace(/-/g, "");
}

export async function buildQueryDrRequest(params: QueryDrParams): Promise<Record<string, string>> {
  if (!/^[0-9a-zA-Z]{1,32}$/.test(params.requestId)) throw new Error("Invalid QUERYDR request id");
  const body: Record<string, string> = {
    vnp_RequestId: params.requestId,
    vnp_Version: "2.1.0",
    vnp_Command: "querydr",
    vnp_TmnCode: params.tmnCode,
    vnp_TxnRef: params.txnRef,
    vnp_OrderInfo: orderInfoPrefix + params.orderCode,
    vnp_TransactionDate: vietnamDate(params.transactionDate),
    vnp_CreateDate: vietnamDate(params.createdAt),
    vnp_IpAddr: params.ipAddr,
  };
  const bytes = await hmac(pipeJoin(queryDrRequestOrder, body), params.hashSecret);
  body.vnp_SecureHash = Array.from(bytes, (byte) => byte.toString(16).padStart(2, "0")).join("");
  return body;
}

// Trả false khi thiếu chữ ký, sai định dạng hoặc có byte không khớp.
export async function verifyQueryDrResponse(
  payload: Record<string, unknown>,
  hashSecret: string,
): Promise<boolean> {
  const supplied = payload.vnp_SecureHash;
  if (typeof supplied !== "string" || !/^[0-9a-f]{128}$/i.test(supplied)) return false;
  const values: Record<string, string> = {};
  for (const field of queryDrResponseOrder) {
    const value = payload[field];
    if (value === undefined || value === null) continue;
    if (typeof value !== "string" && typeof value !== "number") return false;
    values[field] = String(value);
  }
  const expected = await hmac(pipeJoin(queryDrResponseOrder, values), hashSecret);
  let diff = 0;
  for (let i = 0; i < expected.length; i++) {
    diff |= expected[i] ^ Number.parseInt(supplied.slice(i * 2, i * 2 + 2), 16);
  }
  return diff === 0;
}

// vnp_ResponseCode = '00' nghĩa là truy vấn thành công.
// Đọc vnp_TransactionStatus để biết trạng thái giao dịch.
export type QueryDrOutcome =
  | { kind: "settled"; transactionStatus: string; amountVnd: number | null; transactionNo: string | null }
  | { kind: "still_pending"; transactionStatus: string }
  | { kind: "query_failed"; responseCode: string };

export function readQueryDrOutcome(payload: Record<string, unknown>): QueryDrOutcome {
  const responseCode = String(payload.vnp_ResponseCode ?? "");
  if (responseCode !== "00") return { kind: "query_failed", responseCode };
  const transactionStatus = String(payload.vnp_TransactionStatus ?? "");
  if (transactionStatus === "01") return { kind: "still_pending", transactionStatus };
  const amount = payload.vnp_Amount;
  return {
    kind: "settled",
    transactionStatus,
    amountVnd: callbackAmountVnd(amount === undefined || amount === null ? null : String(amount)),
    transactionNo: typeof payload.vnp_TransactionNo === "string" ? payload.vnp_TransactionNo : null,
  };
}
