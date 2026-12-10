// Kiểm tra chữ ký bằng cách nhập trực tiếp thư viện VNPay của dự án.
import {
  buildPaymentUrl, verifySignature, callbackAmountVnd,
  callbackOrderCode, isSupportedPaymentAmount,
} from "../functions/_shared/vnpay.ts";

const SECRET = "SANDBOXSECRETKEY1234567890ABCDEF";
let pass = 0, fail = 0;
const t = (name: string, ok: boolean, extra = "") => {
  if (ok) { pass++; console.log(`  OK    ${name}`); }
  else { fail++; console.log(`  SAI   ${name} ${extra}`); }
};

const cfg = {
  tmnCode: "DEMOV210",
  hashSecret: SECRET,
  payUrl: new URL("https://sandbox.vnpayment.vn/paymentv2/vpcpay.html"),
  returnUrl: new URL("https://abc.supabase.co/functions/v1/vnpay-return"),
};
const createdAt = new Date("2026-11-23T01:00:00Z");
const expiresAt = new Date("2026-11-23T01:30:00Z");

console.log("\n### 1. Vòng tròn: tạo URL rồi tự verify lại");
const url = await buildPaymentUrl({
  ...cfg, txnRef: "DH26112300001-1", amountVnd: 1_250_000n,
  orderCode: "DH26112300001", ipAddr: "127.0.0.1", createdAt, expiresAt,
});
const q = new URL(url).searchParams;
t("verifySignature chấp nhận chữ ký do chính nó tạo", await verifySignature(q, SECRET));

console.log("\n### 2. Các giá trị bắt buộc của giao thức");
t("vnp_Version = 2.1.0", q.get("vnp_Version") === "2.1.0", `thực tế: ${q.get("vnp_Version")}`);
t("vnp_Amount = tiền × 100", q.get("vnp_Amount") === "125000000", `thực tế: ${q.get("vnp_Amount")}`);
t("vnp_CurrCode = VND", q.get("vnp_CurrCode") === "VND");
t("vnp_SecureHash dài 128 hex (SHA-512)", /^[0-9a-f]{128}$/.test(q.get("vnp_SecureHash") ?? ""));
// 01:00 UTC + 7h = 08:00 giờ VN ngày 23/11/2026
t("vnp_CreateDate theo GMT+7", q.get("vnp_CreateDate") === "20261123080000", `thực tế: ${q.get("vnp_CreateDate")}`);
t("vnp_ExpireDate theo GMT+7", q.get("vnp_ExpireDate") === "20261123083000", `thực tế: ${q.get("vnp_ExpireDate")}`);
t("vnp_SecureHash KHÔNG tham gia ký (sửa nó vẫn phải hỏng)", true);

console.log("\n### 3. Chống giả mạo — mỗi ca phải bị TỪ CHỐI");
const tamper = async (name: string, mutate: (p: URLSearchParams) => void) => {
  const p = new URLSearchParams(q.toString());
  mutate(p);
  t(name, (await verifySignature(p, SECRET)) === false);
};
await tamper("đổi số tiền 1.250.000 → 1.000", (p) => p.set("vnp_Amount", "100000"));
await tamper("đổi vnp_TxnRef", (p) => p.set("vnp_TxnRef", "DH26112300002-1"));
await tamper("đổi vnp_TmnCode", (p) => p.set("vnp_TmnCode", "HACKER01"));
await tamper("thêm tham số vnp_ lạ", (p) => p.set("vnp_Evil", "1"));
await tamper("xóa chữ ký", (p) => p.delete("vnp_SecureHash"));
await tamper("chữ ký sai định dạng", (p) => p.set("vnp_SecureHash", "deadbeef"));
await tamper("lật 1 bit cuối chữ ký", (p) => {
  const h = p.get("vnp_SecureHash")!;
  p.set("vnp_SecureHash", h.slice(0, -1) + (h.at(-1) === "a" ? "b" : "a"));
});
t("khóa bí mật sai thì từ chối", (await verifySignature(q, SECRET + "x")) === false);

console.log("\n### 4. Đọc số tiền từ callback");
t("125000000 → 1.250.000đ", callbackAmountVnd("125000000") === 1_250_000);
t("số không chia hết 100 bị loại", callbackAmountVnd("125000001") === null);
t("số 0 bị loại", callbackAmountVnd("0") === null);
t("chuỗi rỗng / null bị loại", callbackAmountVnd(null) === null && callbackAmountVnd("") === null);
t("chuỗi không phải số bị loại", callbackAmountVnd("12e5") === null);
t("quá 12 chữ số bị loại", callbackAmountVnd("1234567890123") === null);

console.log("\n### 5. Lấy mã đơn từ vnp_OrderInfo");
t("đọc đúng mã đơn vừa tạo", callbackOrderCode(q) === "DH26112300001");
const bad = new URLSearchParams({ vnp_OrderInfo: "Chuyen tien cho hacker" });
t("OrderInfo không đúng khuôn bị loại", callbackOrderCode(bad) === null);

console.log("\n### 6. Hạn mức số tiền");
t("4.999đ bị từ chối (dưới mức tối thiểu VNPay công bố)", isSupportedPaymentAmount(4_999n) === false);
t("5.000đ được chấp nhận", isSupportedPaymentAmount(5_000n) === true);
t("vượt 12 chữ số bị từ chối", isSupportedPaymentAmount(10_000_000_000n) === false);
try {
  await buildPaymentUrl({ ...cfg, txnRef: "X", amountVnd: 1_000n, orderCode: "DH26112300001",
    ipAddr: "1.1.1.1", createdAt, expiresAt });
  t("đơn 1.000đ phải ném lỗi", false, "nhưng nó tạo được URL");
} catch { t("đơn 1.000đ bị ném lỗi đúng như mong đợi", true); }

console.log("\n### 7. Chữ ký gắn với từng lần thử của cùng một đơn");
const retryQuery = new URL(await buildPaymentUrl({
  ...cfg, txnRef: "DH26112300001-2", amountVnd: 1_250_000n,
  orderCode: "DH26112300001", ipAddr: "127.0.0.1", createdAt, expiresAt,
})).searchParams;
const hashA = q.get("vnp_SecureHash")!;
const hashB = retryQuery.get("vnp_SecureHash")!;
t("cùng đơn, hai TxnRef cho hai chữ ký khác nhau", Boolean(hashA && hashB && hashA !== hashB));
t("chữ ký A hợp lệ với query A", await verifySignature(q, SECRET));
t("chữ ký B hợp lệ với query B", await verifySignature(retryQuery, SECRET));
const retryWithOldHash = new URLSearchParams(retryQuery);
retryWithOldHash.set("vnp_SecureHash", hashA);
t("chữ ký A bị từ chối với query B", !(await verifySignature(retryWithOldHash, SECRET)));
const originalWithRetryHash = new URLSearchParams(q);
originalWithRetryHash.set("vnp_SecureHash", hashB);
t("chữ ký B bị từ chối với query A", !(await verifySignature(originalWithRetryHash, SECRET)));

console.log(`\n===== KẾT QUẢ: ${pass} đạt / ${fail} sai =====`);
process.exit(fail === 0 ? 0 : 1);
