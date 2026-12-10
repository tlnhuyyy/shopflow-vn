// So chữ ký VNPay với giá trị tính độc lập theo đặc tả PAY v2.1.0.
// Chạy bằng deno test --allow-none supabase/tests/vnpay_signature_test.ts.
import { assert, assertEquals, assertFalse } from "jsr:@std/assert@1";
import {
  buildPaymentUrl,
  callbackAmountVnd,
  callbackOrderCode,
  isSupportedPaymentAmount,
  verifySignature,
} from "../functions/_shared/vnpay.ts";

// Khóa mẫu chỉ dùng trong test.
const SECRET = "TESTONLYSECRET0123456789ABCDEF";
const TMN = "TESTTMN1";

const base = {
  tmnCode: TMN,
  hashSecret: SECRET,
  payUrl: new URL("https://sandbox.vnpayment.vn/paymentv2/vpcpay.html"),
  returnUrl: new URL("https://example.supabase.co/functions/v1/vnpay-return"),
  txnRef: "VP1234567",
  amountVnd: 250_000n,
  orderCode: "DH20261123000001",
  ipAddr: "203.0.113.7",
  createdAt: new Date(Date.UTC(2026, 10, 23, 3, 0, 0)), // 10:00 giờ VN
  expiresAt: new Date(Date.UTC(2026, 10, 23, 3, 15, 0)), // 10:15 giờ VN
};

// Mẫu PHP PAY v2.1.0 sắp xếp khóa, urlencode từng trường rồi ký HMAC-SHA512.
// https://sandbox.vnpayment.vn/apis/docs/thanh-toan-pay/pay.html
// https://sandbox.vnpayment.vn/apis/docs/chuyen-doi-thuat-toan/changeTypeHash.html
// Giá trị mong đợi được tính riêng bằng createHmac của Node với khóa mẫu.
const knownPayQuery = "vnp_Amount=25000000&vnp_Command=pay&vnp_CreateDate=20261123100000&vnp_CurrCode=VND&vnp_ExpireDate=20261123101500&vnp_IpAddr=203.0.113.7&vnp_Locale=vn&vnp_OrderInfo=Thanh+toan+don+hang+DH20261123000001&vnp_OrderType=other&vnp_ReturnUrl=https%3A%2F%2Fexample.supabase.co%2Ffunctions%2Fv1%2Fvnpay-return&vnp_TmnCode=TESTTMN1&vnp_TxnRef=VP1234567&vnp_Version=2.1.0";
const knownPayHash = "a5f53d3652e84e46ef41a2b28ff9b239f59f466569ebc2488e2cc9179f178c3a2966cd956ec201af71df6efceebc838a6b9d4f04cb983b907e344695ef9bd54a";
const knownCallbackQuery = "vnp_Amount=25000000&vnp_BankCode=NCB&vnp_BankTranNo=20261123100500&vnp_CardType=ATM&vnp_OrderInfo=Thanh+toan+don+hang+DH20261123000001&vnp_PayDate=20261123100500&vnp_ResponseCode=00&vnp_TmnCode=TESTTMN1&vnp_TransactionNo=12345678&vnp_TransactionStatus=00&vnp_TxnRef=VP1234567";
const knownCallbackHash = "39035b96fd906d376f6386953b9cd91812eae7e417d72c59e5c40526aef6e43caa77716eb04d9a3e5012dc8b60f1274a6aed36c11b76d3486a5313db2040744c";

// Kiểm thứ tự trường, mã hóa query, số tiền, thời gian và chữ ký SHA-512.
Deno.test("PAY v2.1.0 matches literal query and known HMAC, not a reconstructed oracle", async () => {
  const url = new URL(await buildPaymentUrl(base));
  assertEquals(url.search.slice(1), `${knownPayQuery}&vnp_SecureHash=${knownPayHash}`);
});

// Kiểm việc bỏ SecureHashType và chấp nhận thứ tự trường callback bất kỳ.
Deno.test("IPN/Return verifier accepts fixed callback vector and excludes hash metadata", async () => {
  const query = new URLSearchParams(knownCallbackQuery);
  const reversed = new URLSearchParams([...query.entries()].reverse());
  reversed.append("vnp_SecureHashType", "HmacSHA512");
  reversed.append("vnp_SecureHash", knownCallbackHash);
  assert(await verifySignature(reversed, SECRET));
  assertEquals(reversed.get("vnp_SecureHashType"), "HmacSHA512");
  assertEquals(reversed.get("vnp_SecureHash"), knownCallbackHash);
});

Deno.test("fixed callback vector rejects changed amount and wrong secret", async () => {
  const query = new URLSearchParams(`${knownCallbackQuery}&vnp_SecureHash=${knownCallbackHash}`);
  assertFalse(await verifySignature(query, SECRET + "x"));
  const changed = new URLSearchParams(query);
  changed.set("vnp_Amount", "25000100");
  assertFalse(await verifySignature(changed, SECRET));
});

Deno.test("GMT+7 date rolls across UTC year boundary", async () => {
  const url = new URL(await buildPaymentUrl({
    ...base,
    createdAt: new Date("2026-12-31T17:00:00Z"),
    expiresAt: new Date("2026-12-31T17:15:00Z"),
  }));
  assertEquals(url.searchParams.get("vnp_CreateDate"), "20270101000000");
  assertEquals(url.searchParams.get("vnp_ExpireDate"), "20270101001500");
});

// Tính chữ ký riêng theo tài liệu VNPay 2.1.0.
function encodeIndependently(s: string): string {
  // encodeURIComponent rồi đổi %20 thành '+', và ép ký tự mà encodeURIComponent bỏ sót.
  let out = "";
  for (const ch of s) {
    if (/[A-Za-z0-9\-_.]/.test(ch)) out += ch;
    else if (ch === " ") out += "+";
    else {
      for (const byte of new TextEncoder().encode(ch)) {
        out += "%" + byte.toString(16).toUpperCase().padStart(2, "0");
      }
    }
  }
  return out;
}

async function signIndependently(pairs: Record<string, string>): Promise<string> {
  const query = Object.keys(pairs).sort()
    .map((k) => `${encodeIndependently(k)}=${encodeIndependently(pairs[k])}`)
    .join("&");
  const key = await crypto.subtle.importKey(
    "raw", new TextEncoder().encode(SECRET),
    { name: "HMAC", hash: "SHA-512" }, false, ["sign"],
  );
  const sig = new Uint8Array(await crypto.subtle.sign("HMAC", key, new TextEncoder().encode(query)));
  return Array.from(sig, (b) => b.toString(16).padStart(2, "0")).join("");
}

Deno.test("buildPaymentUrl ky trung voi ban dung lai doc lap", async () => {
  const href = await buildPaymentUrl(base);
  const url = new URL(href);
  const produced = url.searchParams.get("vnp_SecureHash");
  assert(produced, "khong co vnp_SecureHash trong URL");

  const expected = await signIndependently({
    vnp_Version: "2.1.0",
    vnp_Command: "pay",
    vnp_TmnCode: TMN,
    vnp_Amount: "25000000", // 250.000 x 100
    vnp_CurrCode: "VND",
    vnp_TxnRef: base.txnRef,
    vnp_OrderInfo: "Thanh toan don hang " + base.orderCode,
    vnp_OrderType: "other",
    vnp_Locale: "vn",
    vnp_ReturnUrl: base.returnUrl.href,
    vnp_IpAddr: base.ipAddr,
    vnp_CreateDate: "20261123100000",
    vnp_ExpireDate: "20261123101500",
  });
  assertEquals(produced, expected, "chu ky lech giua vnpay.ts va ban dung lai doc lap");
});

Deno.test("vnp_Amount nhan dung 100 lan", async () => {
  const url = new URL(await buildPaymentUrl(base));
  assertEquals(url.searchParams.get("vnp_Amount"), "25000000");
});

Deno.test("gio ghi theo GMT+7 chu khong phai UTC", async () => {
  const url = new URL(await buildPaymentUrl(base));
  // 03:00 UTC tương ứng 10:00 giờ Việt Nam.
  assertEquals(url.searchParams.get("vnp_CreateDate"), "20261123100000");
  assertEquals(url.searchParams.get("vnp_ExpireDate"), "20261123101500");
});

Deno.test("verifySignature chap nhan chinh URL minh vua ky", async () => {
  const url = new URL(await buildPaymentUrl(base));
  assert(await verifySignature(url.searchParams, SECRET));
});

Deno.test("sua mot dong tien la chu ky hong", async () => {
  const url = new URL(await buildPaymentUrl(base));
  url.searchParams.set("vnp_Amount", "25000100"); // tang them 1 dong
  assertFalse(await verifySignature(url.searchParams, SECRET));
});

Deno.test("sai khoa bi la chu ky hong", async () => {
  const url = new URL(await buildPaymentUrl(base));
  assertFalse(await verifySignature(url.searchParams, SECRET + "x"));
});

// Lặp vnp_Amount cũng đổi chuỗi ký, nên ca này có thể bị từ chối vì HMAC sai.
Deno.test("khoa vnp_ thuong lap lai bi tu choi (chu ky hong san, KHONG kiem guard)", async () => {
  const url = new URL(await buildPaymentUrl(base));
  url.searchParams.append("vnp_Amount", "1");
  assertFalse(await verifySignature(url.searchParams, SECRET));
});

// vnp_SecureHash không nằm trong chuỗi ký. Lặp trường này để kiểm tra
// việc phát hiện khóa trùng khi HMAC vẫn khớp.
Deno.test("lap vnp_SecureHash bi tu choi (ca nay THUC SU kiem guard)", async () => {
  const url = new URL(await buildPaymentUrl(base));
  const valid = url.searchParams.get("vnp_SecureHash")!;
  url.searchParams.append("vnp_SecureHash", valid);
  assertFalse(await verifySignature(url.searchParams, SECRET));
});

Deno.test("chu ky sai dinh dang bi tu choi", async () => {
  const url = new URL(await buildPaymentUrl(base));
  for (const bad of ["", "zz", "G".repeat(128), "a".repeat(127), "a".repeat(129)]) {
    url.searchParams.set("vnp_SecureHash", bad);
    assertFalse(await verifySignature(url.searchParams, SECRET), `nhan nham: "${bad.slice(0, 12)}"`);
  }
});

Deno.test("gioi han so tien theo cong PAY", () => {
  assertFalse(isSupportedPaymentAmount(4_999n));
  assert(isSupportedPaymentAmount(5_000n));
  assert(isSupportedPaymentAmount(9_999_999_999n));
  assertFalse(isSupportedPaymentAmount(10_000_000_000n));
  assertFalse(isSupportedPaymentAmount(0n));
});

Deno.test("buildPaymentUrl tu choi so tien ngoai gioi han", async () => {
  for (const amountVnd of [0n, 4_999n, 10_000_000_000n]) {
    let threw = false;
    try { await buildPaymentUrl({ ...base, amountVnd }); } catch { threw = true; }
    assert(threw, `khong nem loi voi ${amountVnd}`);
  }
});

Deno.test("buildPaymentUrl tu choi han het truoc luc tao", async () => {
  let threw = false;
  try {
    await buildPaymentUrl({ ...base, expiresAt: base.createdAt });
  } catch { threw = true; }
  assert(threw, "han bang luc tao ma van cho qua");
});

Deno.test("callbackAmountVnd chia 100 va tu choi so le", () => {
  assertEquals(callbackAmountVnd("25000000"), 250_000);
  assertEquals(callbackAmountVnd("25000001"), null); // khong chia het 100
  assertEquals(callbackAmountVnd("0"), null);
  assertEquals(callbackAmountVnd(null), null);
  assertEquals(callbackAmountVnd("abc"), null);
  assertEquals(callbackAmountVnd("1234567890123"), null); // qua 12 chu so
});

Deno.test("callbackOrderCode chi nhan dung tien to va dinh dang DH", () => {
  const q = (info: string) => new URLSearchParams({ vnp_OrderInfo: info });
  assertEquals(callbackOrderCode(q("Thanh toan don hang DH20261123000001")), "DH20261123000001");
  assertEquals(callbackOrderCode(q("DH20261123000001")), null); // thieu tien to
  assertEquals(callbackOrderCode(q("Thanh toan don hang XX20261123000001")), null);
  assertEquals(callbackOrderCode(q("Thanh toan don hang DH123")), null); // qua ngan
  assertEquals(callbackOrderCode(new URLSearchParams()), null);
});
