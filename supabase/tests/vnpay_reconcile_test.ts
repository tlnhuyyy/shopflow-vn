// Kiểm tra chữ ký QUERYDR, mã RspCode và kết quả confirm_payment trả về.
// Chạy bằng deno test --allow-read supabase/tests/vnpay_reconcile_test.ts.
import { assert, assertEquals, assertFalse, assertRejects } from "jsr:@std/assert@1";
import {
  buildQueryDrRequest,
  newRequestId,
  readQueryDrOutcome,
  verifyQueryDrResponse,
} from "../functions/_shared/vnpay.ts";
import { ipnResults, ketLuanDuocDoiSoat } from "../functions/_shared/ipn-results.ts";

const SECRET = "TESTONLYSECRET0123456789ABCDEF";
const TMN = "TESTTMN1";

const queryBase = {
  tmnCode: TMN,
  hashSecret: SECRET,
  requestId: "abc123def456",
  txnRef: "VP1234567",
  orderCode: "DH20261123000001",
  transactionDate: new Date(Date.UTC(2026, 10, 23, 3, 0, 0)), // 10:00 giờ VN
  createdAt: new Date(Date.UTC(2026, 10, 23, 4, 30, 0)), // 11:30 giờ VN
  ipAddr: "203.0.113.7",
};

async function hmacHex(data: string, secret: string): Promise<string> {
  const key = await crypto.subtle.importKey(
    "raw",
    new TextEncoder().encode(secret),
    { name: "HMAC", hash: "SHA-512" },
    false,
    ["sign"],
  );
  const sig = new Uint8Array(await crypto.subtle.sign("HMAC", key, new TextEncoder().encode(data)));
  return Array.from(sig, (b) => b.toString(16).padStart(2, "0")).join("");
}

// Chữ ký QUERYDR

Deno.test("QUERYDR ky dung chuoi noi bang dau | theo thu tu da khai bao", async () => {
  const body = await buildQueryDrRequest(queryBase);
  // Dựng lại hoàn toàn bằng tay, không gọi hàm nào trong vnpay.ts.
  const expected = await hmacHex([
    "abc123def456",
    "2.1.0",
    "querydr",
    TMN,
    "VP1234567",
    "20261123100000", // vnp_TransactionDate — giờ VN của 03:00 UTC
    "20261123113000", // vnp_CreateDate — giờ VN của 04:30 UTC
    "203.0.113.7",
    "Thanh toan don hang DH20261123000001",
  ].join("|"), SECRET);
  assertEquals(body.vnp_SecureHash, expected);
});

Deno.test("QUERYDR KHONG url-encode: dau cach trong OrderInfo phai con nguyen", async () => {
  // QUERYDR giữ nguyên dấu cách khi ký. PAY mã hóa thành '+'.
  const body = await buildQueryDrRequest(queryBase);
  const sai = await hmacHex([
    "abc123def456", "2.1.0", "querydr", TMN, "VP1234567",
    "20261123100000", "20261123113000", "203.0.113.7",
    "Thanh+toan+don+hang+DH20261123000001",
  ].join("|"), SECRET);
  assert(body.vnp_SecureHash !== sai, "chu ky dang dung quy tac encode cua cong PAY");
});

Deno.test("QUERYDR doi txnRef la doi chu ky", async () => {
  const a = await buildQueryDrRequest(queryBase);
  const b = await buildQueryDrRequest({ ...queryBase, txnRef: "VP1234568" });
  assert(a.vnp_SecureHash !== b.vnp_SecureHash);
});

Deno.test("QUERYDR gui du cac truong bat buoc", async () => {
  const body = await buildQueryDrRequest(queryBase);
  for (const field of [
    "vnp_RequestId", "vnp_Version", "vnp_Command", "vnp_TmnCode", "vnp_TxnRef",
    "vnp_OrderInfo", "vnp_TransactionDate", "vnp_CreateDate", "vnp_IpAddr", "vnp_SecureHash",
  ]) {
    assert(body[field], "thieu " + field);
  }
  assertEquals(body.vnp_Command, "querydr");
  assertEquals(body.vnp_Version, "2.1.0");
});

Deno.test("QUERYDR tu choi requestId sai dinh dang", async () => {
  // buildQueryDrRequest là hàm async nên kiểm promise bị từ chối.
  for (const bad of ["", "co dau cach", "a".repeat(33), "abc-123"]) {
    await assertRejects(() => buildQueryDrRequest({ ...queryBase, requestId: bad }));
  }
});

Deno.test("newRequestId sinh ma hop le va khong trung", () => {
  const seen = new Set<string>();
  for (let i = 0; i < 50; i++) {
    const id = newRequestId();
    assert(/^[0-9a-zA-Z]{1,32}$/.test(id), "sai dinh dang: " + id);
    assertFalse(seen.has(id), "trung ma");
    seen.add(id);
  }
});

const responsePayload: Record<string, string> = {
  vnp_ResponseId: "resp0001",
  vnp_Command: "querydr",
  vnp_ResponseCode: "00",
  vnp_Message: "Success",
  vnp_TmnCode: TMN,
  vnp_TxnRef: "VP1234567",
  vnp_Amount: "25000000",
  vnp_BankCode: "NCB",
  vnp_PayDate: "20261123100500",
  vnp_TransactionNo: "14012345",
  vnp_TransactionType: "01",
  vnp_TransactionStatus: "00",
  vnp_OrderInfo: "Thanh toan don hang DH20261123000001",
};

async function signedResponse(over: Record<string, string> = {}): Promise<Record<string, string>> {
  const payload = { ...responsePayload, ...over };
  const hash = await hmacHex([
    payload.vnp_ResponseId, payload.vnp_Command, payload.vnp_ResponseCode, payload.vnp_Message,
    payload.vnp_TmnCode, payload.vnp_TxnRef, payload.vnp_Amount, payload.vnp_BankCode,
    payload.vnp_PayDate, payload.vnp_TransactionNo, payload.vnp_TransactionType,
    // vnp_OrderInfo đứng trước các trường khuyến mãi theo đặc tả v2.1.0, mục 2.5.4.
    payload.vnp_TransactionStatus, payload.vnp_OrderInfo,
    "", "", // vnp_PromotionCode, vnp_PromotionAmount vắng
  ].join("|"), SECRET);
  return { ...payload, vnp_SecureHash: hash };
}

Deno.test("verifyQueryDrResponse chap nhan phan hoi ky dung", async () => {
  assert(await verifyQueryDrResponse(await signedResponse(), SECRET));
});

Deno.test("verifyQueryDrResponse tu choi khi so tien bi sua", async () => {
  const payload = await signedResponse();
  payload.vnp_Amount = "25000100";
  assertFalse(await verifyQueryDrResponse(payload, SECRET));
});

Deno.test("verifyQueryDrResponse tu choi khi trang thai giao dich bi sua", async () => {
  // Sửa '02' thành '00' sau khi ký để kiểm việc từ chối phản hồi bị thay nội dung.
  const payload = await signedResponse({ vnp_TransactionStatus: "02" });
  payload.vnp_TransactionStatus = "00";
  assertFalse(await verifyQueryDrResponse(payload, SECRET));
});

Deno.test("verifyQueryDrResponse tu choi sai khoa bi", async () => {
  assertFalse(await verifyQueryDrResponse(await signedResponse(), SECRET + "x"));
});

Deno.test("verifyQueryDrResponse tu choi chu ky thieu hoac sai dinh dang", async () => {
  const payload = await signedResponse();
  for (const bad of [undefined, null, "", "zz", "a".repeat(127), "a".repeat(129), 12345, {}]) {
    assertFalse(
      await verifyQueryDrResponse({ ...payload, vnp_SecureHash: bad }, SECRET),
      "nhan nham: " + String(bad),
    );
  }
});

Deno.test("readQueryDrOutcome tach hai tang ket qua", async () => {
  // vnp_ResponseCode '00' cho biết truy vấn thành công.
  assertEquals(readQueryDrOutcome({ vnp_ResponseCode: "91" }), {
    kind: "query_failed",
    responseCode: "91",
  });
  assertEquals(readQueryDrOutcome({ vnp_ResponseCode: "00", vnp_TransactionStatus: "01" }), {
    kind: "still_pending",
    transactionStatus: "01",
  });
  const settled = readQueryDrOutcome(await signedResponse());
  assertEquals(settled.kind, "settled");
  assert(settled.kind === "settled");
  assertEquals(settled.transactionStatus, "00");
  assertEquals(settled.amountVnd, 250_000); // đã chia 100
  assertEquals(settled.transactionNo, "14012345");
});

Deno.test("readQueryDrOutcome coi giao dich dao la da nga ngu", async () => {
  // Giao dịch 04 phải qua confirm_payment để ghi trạng thái reversed.
  const outcome = readQueryDrOutcome(await signedResponse({ vnp_TransactionStatus: "04" }));
  assertEquals(outcome.kind, "settled");
});

// Mã phản hồi IPN

Deno.test("moi RspCode tra ve VNPay deu thuoc tap hop le", () => {
  const hopLe = new Set(["00", "01", "02", "04", "97", "99"]);
  for (const [result, [code]] of ipnResults) {
    assert(hopLe.has(code), result + " tra ma la: " + code);
  }
});

Deno.test("ket qua da ghi nhan xong phai DUNG vong goi lai cua VNPay", () => {
  // VNPay gọi lại với 01, 04, 97, 99 và dừng với 00, 02.
  const daGhiXong = [
    "ok", "already_processed", "paid_out_of_stock", "paid_order_cancelled",
    "duplicate_payment_for_order", "paid_coupon_unavailable", "gateway_declined",
    "gateway_pending", "reversed_transaction",
  ];
  for (const result of daGhiXong) {
    const outcome = ipnResults.get(result);
    assert(outcome, "thieu " + result);
    assert(["00", "02"].includes(outcome[0]), result + " khong dung vong goi lai: " + outcome[0]);
  }
});

Deno.test("ket qua CHUA ghi gi phai de VNPay goi lai", () => {
  // invalid_amount chưa ghi nhận dữ liệu nên phải yêu cầu VNPay gọi lại.
  for (const result of ["invalid_amount", "amount_mismatch", "unknown_txn_ref"]) {
    const outcome = ipnResults.get(result);
    assert(outcome, "thieu " + result);
    assertFalse(["00", "02"].includes(outcome[0]), result + " dung vong goi lai qua som");
  }
});

Deno.test("lan goi IPN trung tra 02", () => {
  assertEquals(ipnResults.get("already_processed")?.[0], "02");
  assertEquals(ipnResults.get("ok")?.[0], "00");
});

// Đối chiếu kết quả SQL với mã xử lý IPN.

// Đọc migration để kiểm các hàm sẽ được triển khai.
const sql = await Deno.readTextFile(
  new URL("../migrations/20261123000004_payment_reconciliation.sql", import.meta.url),
);
const sql5 = await Deno.readTextFile(
  new URL("../migrations/20261124000005_fix_retry_enqueue.sql", import.meta.url),
);
const sql6 = await Deno.readTextFile(
  new URL("../migrations/20261124000006_fix_unlock_guard.sql", import.meta.url),
);
const erd = await Deno.readTextFile(
  new URL("../../docs/design/erd_v4.sql", import.meta.url),
);

// Cắt đúng một khối if exists để tránh khớp sang nhánh bên cạnh.
function cutGuard(body: string, start: string): string {
  const from = body.indexOf(start);
  if (from < 0) return "";
  const to = body.indexOf("end if;", from);
  return to < 0 ? "" : body.slice(from, to + "end if;".length);
}

// Đọc định nghĩa cuối của mỗi hàm vì migration sau có thể thay thế thân hàm.
// smoke.mjs kiểm riêng hành vi của chuỗi retry_requested, IPN 01 và QUERYDR 91.
const sqlHieuLuc = [sql, sql5, sql6].join(String.fromCharCode(10));

function bodyOf(name: string): string {
  const start = sqlHieuLuc.lastIndexOf("create or replace function public." + name + "(");
  assert(start >= 0, "khong thay ham " + name);
  const after = sqlHieuLuc.slice(start + 10);
  const next = after.indexOf("create or replace function");
  return next < 0 ? after : after.slice(0, next);
}

Deno.test("moi ket qua confirm_payment tra ve deu co trong bang ipnResults", () => {
  const body = bodyOf("confirm_payment");
  const ketQua = [...body.matchAll(/return '([a-z_]+)';/g)].map((m) => m[1]);
  assert(ketQua.length >= 10, "rut duoc qua it ket qua: " + ketQua.length);
  for (const result of ketQua) {
    assert(ipnResults.has(result), "SQL tra '" + result + "' ma bang dich khong co");
  }
});

Deno.test("bang dich khong con ket qua thua so voi SQL", () => {
  const body = bodyOf("confirm_payment");
  const ketQua = new Set([...body.matchAll(/return '([a-z_]+)';/g)].map((m) => m[1]));
  for (const result of ipnResults.keys()) {
    assert(ketQua.has(result), "bang dich co '" + result + "' ma SQL khong bao gio tra");
  }
});

Deno.test("confirm_payment tach rieng nhanh 01 va 04 truoc nhanh tu choi chung", () => {
  const body = bodyOf("confirm_payment");
  const viTri01 = body.indexOf("p_transaction_status = '01'");
  const viTri04 = body.indexOf("p_transaction_status = '04'");
  const viTriTuChoi = body.indexOf("p_transaction_status is distinct from '00'");
  assert(viTri01 > 0, "khong con nhanh rieng cho '01' (C1)");
  assert(viTri04 > 0, "khong con nhanh rieng cho '04' (C2)");
  // Thứ tự quan trọng: nhánh từ chối chung bắt tất cả những gì khác '00'.
  assert(viTri01 < viTriTuChoi, "nhanh '01' nam sau nhanh tu choi chung nen khong bao gio chay");
  assert(viTri04 < viTriTuChoi, "nhanh '04' nam sau nhanh tu choi chung nen khong bao gio chay");
});

Deno.test("nhanh 01 KHONG duoc dat lan thu thanh failed", () => {
  const body = bodyOf("confirm_payment");
  const start = body.indexOf("if p_transaction_status = '01' then");
  const end = body.indexOf("if p_transaction_status = '04' then");
  assert(start > 0 && end > start);
  const nhanh01 = body.slice(start, end);
  assertFalse(nhanh01.includes("status = 'failed'"), "C1 van dat failed — mat dau de doi soat");
  assert(nhanh01.includes("enqueue_reconciliation"), "C1 khong xep hang doi soat");
});

Deno.test("nhanh 04 dat trang thai rieng va gan co can xem lai", () => {
  const body = bodyOf("confirm_payment");
  const start = body.indexOf("if p_transaction_status = '04' then");
  const end = body.indexOf("-- C-05", start);
  assert(start > 0 && end > start);
  const nhanh04 = body.slice(start, end);
  assert(nhanh04.includes("status = 'reversed'"), "C2 chua co trang thai rieng");
  assert(nhanh04.includes("requires_manual_review = true"), "C2 chua gan co can xem lai");
  assert(nhanh04.includes("enqueue_reconciliation"), "C2 khong xep hang doi soat");
});

// Kiểm riêng từng điều kiện chặn, vì nhiều nhánh dùng cùng một mã lỗi.
Deno.test("create_payment_attempt chan khi con viec doi soat chua dong (C4a)", () => {
  const body = bodyOf("create_payment_attempt");
  const guard = cutGuard(body, "if exists (select 1 from public.payment_reconciliations");
  assert(guard, "mat guard theo hang doi soat");
  assert(
    guard.includes("r.resolved_at is null"),
    "guard khong loc viec DANG MO nen chan ca don da doi soat xong",
  );
  // Kiểm điều kiện order_id để một việc đối soát chỉ chặn đúng đơn liên quan.
  assert(
    guard.includes("p2.order_id = p_order_id"),
    "guard khong gioi han theo dung don nen chan nham ca don khac",
  );
  assert(
    guard.includes("raise exception 'PAYMENT_UNDER_RECONCILIATION'"),
    "guard tim thay viec dang mo nhung khong chan",
  );
});

Deno.test("create_payment_attempt chan khi co lan thu da bi dao (C4b)", () => {
  const body = bodyOf("create_payment_attempt");
  const guard = cutGuard(body, "if exists (select 1 from public.payments p3");
  assert(guard, "mat guard theo lan thu da bi dao");
  // Kiểm cả phép so sánh với reversed để phát hiện điều kiện bị đảo.
  assert(
    guard.includes("p3.status = 'reversed'"),
    "guard khong so bang voi 'reversed' — co the dang so nguoc",
  );
  assert(guard.includes("p3.order_id = p_order_id"), "guard khong gioi han theo dung don");
  assert(
    guard.includes("raise exception 'PAYMENT_UNDER_RECONCILIATION'"),
    "guard thay lan thu bi dao nhung khong chan",
  );
});

Deno.test("ba cho chan cua C4 deu dung dung vi tri", () => {
  const body = bodyOf("create_payment_attempt");
  // Hai điều kiện đầu chạy trước khi đọc lần thử pending. Điều kiện còn lại
  // nằm trong nhánh tái dùng lần thử đó.
  const viTriDocPending = body.indexOf("select p.txn_ref, p.created_at, p.querydr_not_found_at");
  assert(viTriDocPending > 0, "khong thay cho doc lan thu pending");
  const chan = [...body.matchAll(/raise exception 'PAYMENT_UNDER_RECONCILIATION'/g)];
  assertEquals(chan.length, 3, "C4 phai co dung ba cho chan");
  assertEquals(
    chan.filter((m) => m.index! < viTriDocPending).length,
    2,
    "hai guard dau phai dung truoc cho doc lan thu pending",
  );
});

Deno.test("enum trang thai lan thu co 'reversed'", () => {
  // ERD là bản thiết kế: ở đó enum được định nghĩa trọn vẹn. Migration thì
  // ALTER TYPE thêm giá trị, và đã có ca kiểm riêng cho việc đó.
  const dong = erd.split("\n").find((l) => l.includes("create type payment_attempt_status"));
  assert(dong, "khong thay enum");
  assert(dong.includes("'reversed'"), "enum chua co 'reversed'");
});

Deno.test("ly do doi soat trong SQL khop voi ly do ma code gui len", () => {
  // enqueue_reconciliation được gọi từ hai nơi với ba lý do. Ràng buộc check
  // trong bảng phải chấp nhận đúng ba lý do đó, không thừa không thiếu.
  const dong = sql.split("\n").find((l) => l.includes("reason             text not null check"));
  assert(dong, "khong thay rang buoc reason");
  for (const reason of ["gateway_pending", "reversed", "ipn_failed"]) {
    assert(dong.includes("'" + reason + "'"), "rang buoc thieu " + reason);
  }
});

Deno.test("bang doi soat chi cho MOT viec dang mo moi txn_ref", () => {
  // Không có chỉ mục duy nhất này thì IPN gọi lại 10 lần sinh 10 dòng, và
  // `on conflict do nothing` trong enqueue_reconciliation thành vô nghĩa.
  assert(
    sql.includes("create unique index if not exists payment_reconciliations_one_open"),
    "thieu chi muc duy nhat cho viec dang mo",
  );
  const chiMuc = sql.slice(sql.indexOf("payment_reconciliations_one_open"));
  assert(chiMuc.slice(0, 200).includes("where resolved_at is null"), "chi muc khong loc viec dang mo");
});

function bodyIn(source: string, name: string): string {
  const start = source.indexOf("create or replace function public." + name + "(");
  if (start < 0) return "";
  const end = source.indexOf("end " + "$".repeat(2) + ";", start);
  return end < 0 ? "" : source.slice(start, end);
}

Deno.test("migration 0004 va ERD khong duoc lech nhau", () => {
  // So thân hàm dùng chung giữa ERD và migration.
  for (const name of [
    "confirm_payment", "create_payment_attempt", "enqueue_reconciliation",
    "resolve_reconciliation", "claim_reconciliations", "sweep_stale_payments",
    "flag_exhausted_reconciliations",
  ]) {
    const a = bodyIn(sql, name);
    const b = bodyIn(erd, name);
    assert(a, "migration thieu ham " + name);
    assert(b, "ERD thieu ham " + name);
    assertEquals(a, b, "than ham '" + name + "' lech giua migration va ERD");
  }
});

Deno.test("migration 0004 them trang thai 'reversed' vao enum", () => {
  assert(
    sql.includes("alter type public.payment_attempt_status add value if not exists 'reversed'"),
    "migration khong them 'reversed' — ham se nem loi khi gap giao dich dao",
  );
});

Deno.test("chi ket qua da nga ngu moi duoc dong viec doi soat", () => {
  // Giao dịch đảo vẫn cần tra soát sau khi xử lý mã 04.
  for (const nguyHiem of [
    "reversed_transaction", "gateway_pending", "invalid_amount",
    "amount_mismatch", "unknown_txn_ref",
  ]) {
    assertFalse(
      ketLuanDuocDoiSoat.has(nguyHiem),
      "'" + nguyHiem + "' dong viec doi soat khi chua biet tien o dau",
    );
  }
});

Deno.test("moi ket qua deu phai duoc quyet dinh dong hay giu", () => {
  // Không cho phép một kết quả mới lặng lẽ rơi vào nhánh 'giữ' chỉ vì quên:
  // mỗi kết quả phải nằm trong đúng một trong hai danh sách.
  const phaiGiuLai = new Set([
    "gateway_pending", "reversed_transaction", "invalid_amount",
    "amount_mismatch", "unknown_txn_ref",
  ]);
  for (const result of ipnResults.keys()) {
    const dong = ketLuanDuocDoiSoat.has(result);
    const giu = phaiGiuLai.has(result);
    assert(dong !== giu, "'" + result + "' chua duoc xep vao dong hay giu");
  }
});

Deno.test("luoi quet cuoi cung ton tai va khong phu thuoc IPN", () => {
  // C3: nếu chính lượt enqueue của IPN cũng hỏng thì hàng đợi trống trơn.
  const body = bodyOf("sweep_stale_payments");
  assert(body.includes("p.status = 'pending'"), "luoi quet khong nhin lan thu con treo");
  assert(body.includes("enqueue_reconciliation"), "luoi quet khong xep hang");
  assert(
    body.includes("not exists") && body.includes("r.resolved_at is null"),
    "luoi quet khong tranh tao trung viec dang mo",
  );
});

Deno.test("viec het luot hoi phai noi len cho nguoi xu ly", () => {
  const body = bodyOf("flag_exhausted_reconciliations");
  assert(body.includes("requires_manual_review = true"), "het luot hoi ma khong bao ai");
  assert(body.includes("query_attempts >= p_max_attempts"), "khong nhin so luot da hoi");
});

// Đối soát trước khi thử thanh toán lại

Deno.test("migration DROP create_payment_attempt truoc khi tao lai", () => {
  // Phải drop create_payment_attempt trước khi thêm cột created_at vào kết quả trả về.
  const viTriDrop = sql.indexOf("drop function if exists public.create_payment_attempt(bigint)");
  const viTriTao = sql.indexOf("create or replace function public.create_payment_attempt(");
  assert(viTriDrop > 0, "khong DROP truoc khi tao lai — migration se van khi push");
  assert(viTriTao > 0, "khong thay ham create_payment_attempt");
  assert(viTriDrop < viTriTao, "DROP nam sau CREATE nen vo tac dung");
});

Deno.test("DROP xong phai cap lai quyen cho service_role", () => {
  // DROP FUNCTION xóa luôn mọi GRANT. Quên cấp lại là Edge Function mất quyền gọi.
  assert(
    sql.includes("grant execute on function public.create_payment_attempt(bigint) to service_role;"),
    "DROP roi ma khong cap lai EXECUTE — create-payment se hong",
  );
});

Deno.test("migration them cot querydr_not_found_at", () => {
  assert(
    sql.includes("add column if not exists querydr_not_found_at timestamptz"),
    "thieu cot danh dau QUERYDR bao khong tim thay",
  );
});

Deno.test("C4 khong con ky URL moi tren lan thu con treo", () => {
  // Hỏi VNPay về lần thử còn treo trước khi cấp URL thanh toán mới.
  const body = bodyOf("create_payment_attempt");
  const start = body.indexOf("if found then");
  const end = body.indexOf("v_ref := 'VP'");
  assert(start > 0 && end > start, "khong thay nhanh tai dung lan thu pending");
  const nhanh = body.slice(start, end);
  // Không xếp việc trong giao dịch sắp raise exception vì PostgreSQL sẽ hoàn tác dòng vừa thêm.
  assertFalse(
    nhanh.includes("enqueue_reconciliation"),
    "C5: cau ghi nay bi chinh cau raise ngay sau do cuon nguoc. Viec xep hang la cua " +
      "Edge Function, bang mot luot RIENG (enqueue_retry_for_order).",
  );
  assert(
    nhanh.includes("raise exception 'PAYMENT_UNDER_RECONCILIATION'"),
    "khong chan viec cap URL tren lan thu con treo",
  );
  assert(
    nhanh.includes("if v_not_found is null then"),
    "khong co duong mo lai cho don khach chua tra dong nao",
  );
});

Deno.test("mo khoa xong phai xoa dau, de vong sau lai phai hoi lai", () => {
  const body = bodyOf("create_payment_attempt");
  assert(
    body.includes("set querydr_not_found_at = null"),
    "khong xoa dau sau khi cap URL — khach co the bam lai vo han ma khong ai hoi VNPay",
  );
});

Deno.test("ma 91 KHONG duoc dong viec da co tin hieu that tu VNPay", () => {
  // Việc sinh từ IPN '01' hoặc '04' nghĩa là ngân hàng đã động tới tiền. Lúc đó
  // 91 chỉ nói "chưa thấy", không nói "không có".
  const body = bodyOf("mark_querydr_not_found");
  assert(body, "thieu ham mark_querydr_not_found");
  assert(
    body.includes("v_reason not in ('ipn_failed', 'retry_requested')"),
    "khong loc theo ly do — 91 se dong ca viec sinh tu IPN '01' va '04'",
  );
  assert(body.includes("return false"), "khong bao duoc cho worker biet la da tu choi dong");
  // Hai việc phải cùng một giao dịch, nếu không có khoảnh khắc việc đã đóng mà
  // lần thử chưa mở khóa.
  assert(body.includes("querydr_not_found_at = now()"), "khong mo khoa lan thu");
  assert(body.includes("resolved_at = now()"), "khong dong viec doi soat");
});

Deno.test("khong hoi lai day hon cua so chong trung 5 phut cua VNPay", () => {
  const body = bodyOf("claim_reconciliations");
  assert(
    body.includes("r2.last_query_at < now() - interval '5 minutes'"),
    "lay viec khong gian theo last_query_at — tieu luot hoi vo ich",
  );
});

Deno.test("ly do 'retry_requested' duoc chap nhan o ca bang lan ham", () => {
  const rangBuoc = sql.split("\n").find((l) => l.includes("reason             text not null check"));
  assert(rangBuoc?.includes("'retry_requested'"), "rang buoc bang thieu retry_requested");
  const body = bodyOf("enqueue_reconciliation");
  assert(body.includes("'retry_requested'"), "ham tu choi ly do retry_requested");
});

// Kiểm việc xếp đối soát và điều kiện mở khóa ngay trong mã nguồn.
// Một lệnh ghi bị hoàn tác có thể không làm thay đổi kết quả của test hành vi.

const paymentStart = await Deno.readTextFile(
  new URL("../functions/_shared/payment-start.ts", import.meta.url),
);

// Bỏ chú thích để chỉ tìm các câu lệnh SQL thực sự được chạy.
const boChuThich = (s: string) =>
  s.split("\n").filter((l) => !/^\s*--/.test(l)).join("\n");

Deno.test("C5 — create_payment_attempt KHONG con cau ghi truoc cau raise", () => {
  const i = sql5.indexOf("create or replace function public.create_payment_attempt");
  assert(i > 0, "migration 0005 thieu create_payment_attempt");
  const than = boChuThich(sql5.slice(i));
  assertFalse(
    than.includes("perform public.enqueue_reconciliation"),
    "cau `perform enqueue_reconciliation` da quay lai: no bi chinh cau raise ngay sau do cuon nguoc, " +
      "nen viec doi soat KHONG BAO GIO ton tai va khach bi ket vinh vien",
  );
});

Deno.test("C5 — Edge Function xep viec doi soat bang mot luot RIENG", () => {
  assert(
    paymentStart.includes("enqueue_retry_for_order"),
    "payment-start.ts khong goi enqueue_retry_for_order — duong khoi phuc C5 da mat",
  );
  const i = paymentStart.indexOf("PAYMENT_UNDER_RECONCILIATION");
  const j = paymentStart.indexOf("enqueue_retry_for_order");
  assert(j > i, "loi goi phai nam trong nhanh xu ly PAYMENT_UNDER_RECONCILIATION");
});

Deno.test("C6 — cot txn_ref phai viet du tien to bang", () => {
  const i = sql5.indexOf("create or replace function public.create_payment_attempt");
  const than = boChuThich(sql5.slice(i));
  assert(
    than.includes("where payments.txn_ref = v_ref"),
    "thieu tien to bang: ham co tham so OUT ten txn_ref nen PostgreSQL nem 42702 ambiguous",
  );
});

Deno.test("C7 — mark_querydr_not_found phai hoi them bang payments", () => {
  const i = sql6.indexOf("create or replace function public.mark_querydr_not_found");
  assert(i > 0, "migration 0006 thieu mark_querydr_not_found");
  const than = boChuThich(sql6.slice(i));
  assert(
    than.includes("v_txn_status in ('01', '04')"),
    "mat guard: ly do trong hang doi co the LAC HAU (on conflict do nothing), nen ma 91 " +
      "se mo khoa du VNPay da bao giao dich chua hoan tat — xem cong 9, muc C7",
  );
});

Deno.test("C7b — sweep_stale_payments phai bo qua lan thu vua duoc mo khoa", () => {
  const i = sql6.indexOf("create or replace function public.sweep_stale_payments");
  assert(i > 0, "migration 0006 thieu sweep_stale_payments");
  const than = boChuThich(sql6.slice(i));
  assert(
    than.includes("p.querydr_not_found_at is null"),
    "thieu dieu kien: sweep se xep lai viec cho lan thu vua duoc ma 91 mo khoa va chan lai khach",
  );
});

Deno.test("C7c — enqueue_retry_for_order phai tu choi khi da mo khoa", () => {
  const i = sql6.indexOf("create or replace function public.enqueue_retry_for_order");
  assert(i > 0, "migration 0006 thieu enqueue_retry_for_order");
  const than = boChuThich(sql6.slice(i));
  assert(
    than.includes("already_unlocked"),
    "mat guard: luot khoi phuc cua Edge la mot giao dich RIENG nen co the den SAU ma 91, " +
      "khi do no khoa lai dung khach vua duoc mo",
  );
});

Deno.test("Edge — luot khoi phuc phai co tran thoi gian va log noi dung su that", () => {
  assert(
    paymentStart.includes("Promise.race"),
    "thieu tran thoi gian: khach dang o duong loi va chi doi ma 409, mot fetch treo giu ho lai",
  );
  assertFalse(
    paymentStart.includes('ok: queued.ok'),
    "log cu ghi ok:true ca khi RPC tra 'no_pending_attempt' — tuc bao da tao viec trong khi khong",
  );
});
