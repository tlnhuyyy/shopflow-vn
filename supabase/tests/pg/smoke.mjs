// Chạy các hàm đặt hàng, IPN và đối soát trên PostgreSQL trong PGlite.
// Bộ test dùng dữ liệu mẫu và gọi SQL trực tiếp. Kiểm quyền RLS và Edge Function bằng test riêng.
// Chạy node supabase/tests/pg/smoke.mjs từ gốc repo.

import { dungDbDaMigrate } from "./nen.mjs";

const REPO = process.argv[2];
if (!REPO) {
  console.error("Dùng: node smoke.mjs <đường dẫn repo>");
  process.exit(2);
}

const UID = "11111111-1111-1111-1111-111111111111";

let soLoi = 0;
const bao = (ok, nhan, them = "") => {
  if (!ok) soLoi += 1;
  console.log(`  ${ok ? "ĐẠT  " : "HỎNG "} | ${nhan}${them ? "  — " + them : ""}`);
};

// Gọi hàm và ghi SQLSTATE nếu PostgreSQL báo lỗi.
async function goi(db, nhan, sql, params = []) {
  try {
    const r = await db.query(sql, params);
    return { ok: true, rows: r.rows };
  } catch (e) {
    soLoi += 1;
    console.log(`  HỎNG  | ${nhan}`);
    console.log(`         PostgreSQL nói: ${e.message}`);
    if (e.code) console.log(`         SQLSTATE: ${e.code}`);
    return { ok: false, rows: [], loi: e };
  }
}

/* ------------------------------------------------------------------ Dựng DB */

console.log("=== Dựng DB và chạy 4 migration ===");
let db, soMigration;
try {
  ({ db, soMigration } = await dungDbDaMigrate(REPO));
} catch (e) {
  console.error("DỪNG:", e.message);
  console.error("Chạy `node run_migrations.mjs ../../..` (cổng 8) để lấy chẩn đoán chi tiết.");
  process.exit(2);
}
console.log(`  ${soMigration} migration đã áp. PostgreSQL:`,
  (await db.query("select version()")).rows[0].version.split(",")[0]);
console.log("");

/* ---------------------------------------------------------------- Dữ liệu bịa

   Tối thiểu để đi hết đường đặt hàng. Thêm một món thì phải thêm vì hàm ĐÒI, không
   phải vì cho chắc.                                                                  */

console.log("=== Gieo dữ liệu ===");
const GIEO = `
  insert into auth.users (id, email, phone, raw_user_meta_data)
  values ('${UID}', 'kiemthu@vidu.test', '0900000001',
          '{"full_name":"Nguyễn Văn Kiểm"}'::jsonb);

  insert into public.shipping_areas (ward_code, ward_name, district_code, district_name,
                                     province_code, province_name)
  values ('00001', 'Phường Bến Nghé', '001', 'Quận 1', '79', 'Thành phố Hồ Chí Minh');

  insert into public.shipping_fees (province_code, province_name, fee_vnd)
  values ('79', 'Thành phố Hồ Chí Minh', 25000);

  -- Negative catalog IDs belong to this fixture; positive demo seed IDs stay intact.
  insert into public.brands (id, name) values (-900001, 'Thương hiệu thử');
  insert into public.categories (id, name) values (-900001, 'Danh mục thử');

  insert into public.products (id, sku, title, description, brand_id, category_id,
                               price_vnd, stock, requires_variation)
  values (-900001, 'SMOKE-SKU-001', 'Áo thun cổ tròn', 'Áo thun cotton có dấu tiếng Việt',
          -900001, -900001, 150000, 10, true);

  insert into public.product_variations (id, product_id, label, price_vnd, stock)
  values (-900001, -900001, 'Size M', 150000, 20);

  insert into public.addresses (id, user_id, receiver_name, phone,
                                province_code, province_name, district_code, district_name,
                                ward_code, ward_name, street, is_default)
  values (1, '${UID}', 'Nguyễn Văn Kiểm', '0900000001',
          '79', 'Thành phố Hồ Chí Minh', '001', 'Quận 1',
          '00001', 'Phường Bến Nghé', '12 Lê Lợi', true);

  insert into public.cart_items (user_id, product_id, variation_id, quantity)
  values ('${UID}', -900001, -900001, 2);
`;
// Tăng sequence sau khi gieo ID tường minh để lần chèn sau không trùng khóa.
const DAY_SEQUENCE = `
  select setval(pg_get_serial_sequence('public.' || t, 'id'),
                coalesce((select max(id) from public.addresses), 1))
    from (values ('addresses')) as x(t);
  select setval(pg_get_serial_sequence('public.brands', 'id'),
                coalesce((select max(id) from public.brands), 1));
  select setval(pg_get_serial_sequence('public.categories', 'id'),
                coalesce((select max(id) from public.categories), 1));
  select setval(pg_get_serial_sequence('public.products', 'id'),
                coalesce((select max(id) from public.products), 1));
  select setval(pg_get_serial_sequence('public.product_variations', 'id'),
                coalesce((select max(id) from public.product_variations), 1));
`;

try {
  await db.exec(GIEO);
  await db.exec(DAY_SEQUENCE);
  console.log("  xong (1 người dùng, 1 sản phẩm + 1 biến thể, 1 địa chỉ, 1 dòng giỏ)");
} catch (e) {
  console.error("DỪNG: không gieo được dữ liệu:", e.message, e.code ? `(${e.code})` : "");
  process.exit(2);
}

// auth.uid() đọc biến phiên này. Không đặt thì mọi hàm ném UNAUTHENTICATED.
await db.query("select set_config('request.jwt.claim.sub', $1, false)", [UID]);
const uidThay = (await db.query("select auth.uid()::text u")).rows[0].u;
bao(uidThay === UID, "auth.uid() trả đúng người dùng đang đăng nhập", uidThay ?? "null");
console.log("");

/* -------------------------------------------------------- 1. Đường đặt hàng */

console.log("=== Đường đặt hàng ===");

const bao1 = await goi(db, "quote_checkout(địa chỉ 1)",
  "select * from public.quote_checkout(1, null)");
if (bao1.ok) {
  const q = bao1.rows[0] ?? {};
  // 2 x 150000 + 25000 = 325000
  bao(q.subtotal_vnd === "300000", "tạm tính 2 x 150.000", `được ${q.subtotal_vnd}`);
  bao(q.shipping_fee_vnd === "25000", "phí ship Hồ Chí Minh", `được ${q.shipping_fee_vnd}`);
  bao(q.total_vnd === "325000", "tổng tiền", `được ${q.total_vnd}`);
}

const dat = await goi(db, "place_order(địa chỉ 1, vnpay)",
  "select * from public.place_order(1, 'vnpay', null, 'Giao giờ hành chính')");
let orderId = null, orderCode = null;
if (dat.ok && dat.rows[0]) {
  orderId = Number(dat.rows[0].order_id);
  orderCode = dat.rows[0].order_code;
  bao(Number(dat.rows[0].total_vnd) === 325000, "đơn ghi đúng tổng tiền",
    `được ${dat.rows[0].total_vnd}`);
  bao(typeof orderCode === "string" && orderCode.length > 0, "đơn có mã", orderCode ?? "null");
} else {
  bao(false, "place_order trả về một đơn");
}

if (orderId) {
  const g = await goi(db, "đọc lại đơn vừa đặt", `
    select o.status::text st, o.payment_status::text ps, o.total_vnd::text tv,
           (select count(*) from public.order_items i where i.order_id = o.id)::text so_dong,
           (select stock from public.product_variations where id = -900001)::text ton
      from public.orders o where o.id = $1`, [orderId]);
  if (g.ok && g.rows[0]) {
    const o = g.rows[0];
    bao(o.st === "pending_payment", "đơn ở trạng thái chờ thanh toán", o.st);
    bao(o.ps === "unpaid", "đơn chưa trả tiền", o.ps);
    bao(o.so_dong === "1", "đơn có 1 dòng hàng", o.so_dong);
    // Đơn VNPay trừ kho khi confirm_payment ghi nhận tiền. Đơn COD trừ kho khi xác nhận.
    // Nếu nhiều khách đã trả tiền cho hàng cuối, đơn có thể sang paid_out_of_stock.
    bao(o.ton === "20", "tồn kho chưa bị trừ khi mới đặt (trừ lúc xác nhận trả tiền)",
      `được ${o.ton}, cần 20`);
  }
  const gio = await goi(db, "giỏ hàng sau khi đặt",
    "select count(*)::text c from public.cart_items where user_id = $1", [UID]);
  if (gio.ok) bao(gio.rows[0].c === "0", "giỏ hàng đã được dọn", `còn ${gio.rows[0].c} dòng`);
}

let txnRef = null, soTien = null;
if (orderId) {
  const ln = await goi(db, "create_payment_attempt(đơn vừa đặt)",
    "select * from public.create_payment_attempt($1)", [orderId]);
  if (ln.ok && ln.rows[0]) {
    txnRef = ln.rows[0].txn_ref;
    soTien = Number(ln.rows[0].amount_vnd);
    bao(/^VP[0-9]{1,19}$/.test(txnRef ?? ""), "txn_ref đúng khuôn VNPay", txnRef ?? "null");
    bao(soTien === 325000, "số tiền lần thử khớp đơn", `được ${soTien}`);
    bao(ln.rows[0].created_at instanceof Date || typeof ln.rows[0].created_at === "string",
      "lần thử có mốc thời gian");
  }
}
console.log("");

/* -------------------------------------------- 2. IPN thành công (tiền vào thật) */

console.log("=== VNPay báo thành công (giả lập IPN 00/00) ===");
if (txnRef) {
  const ok = await goi(db, "confirm_payment(00, 00)", `
    select public.confirm_payment($1, $2, '14200001', '00', '00', 'NCB',
      '{"vnp_TxnRef":"x","vnp_ResponseCode":"00"}'::jsonb) as kq`, [txnRef, soTien]);
  // confirm_payment trả 'ok', tương ứng RspCode 00.
  if (ok.ok) bao(ok.rows[0].kq === "ok", "confirm_payment trả 'ok'", ok.rows[0].kq);

  const sau = await goi(db, "đọc lại đơn sau IPN", `
    select o.status::text st, o.payment_status::text ps,
           (select p.status::text from public.payments p where p.txn_ref = $1) pst,
           (select stock::text from public.product_variations where id = -900001) ton
      from public.orders o where o.id = $2`, [txnRef, orderId]);
  if (sau.ok && sau.rows[0]) {
    bao(sau.rows[0].ps === "paid", "đơn chuyển sang đã trả tiền", sau.rows[0].ps);
    bao(sau.rows[0].st === "confirmed", "đơn chuyển sang đã xác nhận", sau.rows[0].st);
    bao(sau.rows[0].pst === "success", "lần thử chuyển sang thành công", sau.rows[0].pst);
    // 20 - 2 = 18. Đây mới là lúc kho bị trừ.
    bao(sau.rows[0].ton === "18", "tồn kho bị trừ 2 ĐÚNG LÚC xác nhận trả tiền",
      `được ${sau.rows[0].ton}, cần 18`);
  }

  // Gọi lại y hệt. VNPay CÓ gửi IPN trùng; lần hai không được cộng tiền lần nữa.
  const lai = await goi(db, "confirm_payment lần hai, cùng txn_ref", `
    select public.confirm_payment($1, $2, '14200001', '00', '00', 'NCB',
      '{"lap":true}'::jsonb) as kq`, [txnRef, soTien]);
  if (lai.ok) {
    // IPN lặp trả 'already_processed', tương ứng RspCode 02.
    bao(lai.rows[0].kq === "already_processed", "IPN trùng trả đúng 'already_processed'",
      `trả '${lai.rows[0].kq}'`);
  }

  // Ca số tiền lệch cần dùng lần thử pending để không thoát sớm vì đã thành công.

  const la = await goi(db, "confirm_payment với txn_ref lạ", `
    select public.confirm_payment('VP999999999', 325000, '1', '00', '00', 'NCB',
      '{}'::jsonb) as kq`);
  if (la.ok) bao(la.rows[0].kq === "unknown_txn_ref", "txn_ref lạ bị từ chối", la.rows[0].kq);
}
console.log("");

/* ------------------------------------------------------- 3. Đường đối soát */

console.log("=== Đường đối soát ===");

/* Mỗi ca dưới đây cần một lần thử RIÊNG đang ở trạng thái chờ. Dùng chung một lần
   thử thì ca trước làm đổi trạng thái và ca sau không còn chạy tới nhánh của nó —
   lần viết đầu của tệp này mắc đúng lỗi đó: ca "số tiền lệch" ăn vào lần thử đã
   thành công nên trả 'already_processed', xanh vì lý do sai.                        */
async function datDonMoi(nhan, soLuong) {
  await db.exec(`
    insert into public.cart_items (user_id, product_id, variation_id, quantity)
    values ('${UID}', -900001, -900001, ${soLuong});
  `);
  const d = await goi(db, `place_order — ${nhan}`,
    "select * from public.place_order(1, 'vnpay', null, null)");
  if (!d.ok || !d.rows[0]) return null;
  const l = await goi(db, `create_payment_attempt — ${nhan}`,
    "select * from public.create_payment_attempt($1)", [Number(d.rows[0].order_id)]);
  if (!l.ok || !l.rows[0]) return null;
  return { orderId: Number(d.rows[0].order_id), txnRef: l.rows[0].txn_ref };
}

// Đơn riêng cho ca số tiền lệch, để KHÔNG làm bẩn lần thử dùng cho đối soát.
const donLech = await datDonMoi("đơn cho ca số tiền lệch", 1);
if (donLech) {
  const sai = await goi(db, "confirm_payment với số tiền sai (lần thử đang chờ)", `
    select public.confirm_payment($1, 1000, '14200002', '00', '00', 'NCB',
      '{}'::jsonb) as kq`, [donLech.txnRef]);
  if (sai.ok) bao(sai.rows[0].kq === "amount_mismatch", "số tiền lệch bị từ chối",
    `trả '${sai.rows[0].kq}'`);

  const conCho = await goi(db, "lần thử sau khi bị từ chối vì số tiền",
    "select status::text st from public.payments where txn_ref = $1", [donLech.txnRef]);
  // Số tiền từ chối đặt lần thử sang 'failed'.
  if (conCho.ok) bao(conCho.rows[0].st === "failed",
    "số tiền lệch đánh dấu lần thử là 'failed'", conCho.rows[0].st);
}

// Đơn cho đường đối soát: lần thử này phải còn nguyên trạng thái 'pending'.
const donDoiSoat = await datDonMoi("đơn cho đường đối soát", 1);
const txn2 = donDoiSoat?.txnRef ?? null;

if (txn2) {
  const tt = await goi(db, "lần thử dùng cho đối soát còn đang chờ",
    "select status::text st from public.payments where txn_ref = $1", [txn2]);
  if (tt.ok) bao(tt.rows[0].st === "pending", "lần thử ở trạng thái pending",
    tt.rows[0].st);

  const eq = await goi(db, "enqueue_reconciliation(ipn_failed)",
    "select public.enqueue_reconciliation($1, 'ipn_failed', '00', '00', '{}'::jsonb) as kq",
    [txn2]);
  if (eq.ok) bao(eq.rows[0].kq === "queued", "việc được xếp vào hàng đợi", eq.rows[0].kq);

  const eqLap = await goi(db, "enqueue_reconciliation lần hai cùng txn_ref",
    "select public.enqueue_reconciliation($1, 'ipn_failed', null, null, null) as kq", [txn2]);
  if (eqLap.ok) bao(eqLap.rows[0].kq === "already_queued",
    "xếp trùng trả đúng 'already_queued'", `trả '${eqLap.rows[0].kq}'`);

  const eqXau = await goi(db, "enqueue_reconciliation với txn_ref sai khuôn",
    "select public.enqueue_reconciliation('KHONG-PHAI-VP', 'ipn_failed') as kq");
  if (eqXau.ok) bao(eqXau.rows[0].kq === "invalid_txn_ref", "txn_ref sai khuôn bị chặn",
    eqXau.rows[0].kq);

  const claim = await goi(db, "claim_reconciliations(10)",
    "select * from public.claim_reconciliations(10)");
  if (claim.ok) {
    bao(claim.rows.length === 1, "nhận đúng 1 việc", `được ${claim.rows.length}`);
    const v = claim.rows[0] ?? {};
    bao(v.txn_ref === txn2, "đúng txn_ref đang chờ", String(v.txn_ref));
    bao(Number(v.query_attempts) === 1, "số lần hỏi tăng lên 1", String(v.query_attempts));
    bao(v.order_code != null, "việc mang theo mã đơn để tra tay", String(v.order_code));
  }

  // QUERYDR trả 91 'không tìm thấy giao dịch'. Chỉ được đóng việc do hệ thống tự hỏi.
  const mk = await goi(db, "mark_querydr_not_found(việc ipn_failed)",
    "select public.mark_querydr_not_found($1) as kq", [txn2]);
  if (mk.ok) bao(mk.rows[0].kq === true, "việc ipn_failed được đánh dấu không tìm thấy",
    String(mk.rows[0].kq));

  const cot = await goi(db, "cột querydr_not_found_at sau khi đánh dấu",
    "select querydr_not_found_at is not null as co from public.payments where txn_ref = $1",
    [txn2]);
  if (cot.ok) bao(cot.rows[0].co === true, "payments.querydr_not_found_at đã được ghi",
    String(cot.rows[0].co));

  const mkLa = await goi(db, "mark_querydr_not_found với txn_ref không có việc",
    "select public.mark_querydr_not_found('VP111111111') as kq");
  if (mkLa.ok) bao(mkLa.rows[0].kq === false, "không có việc đang mở thì trả false",
    String(mkLa.rows[0].kq));

  // mark_querydr_not_found đã đóng việc khi đặt dấu mở khóa.
  const dong = await goi(db, "việc đã được đóng bởi chính mark_querydr_not_found", `
    select resolution, (resolved_at is not null) as da_dong
      from public.payment_reconciliations where txn_ref = $1`, [txn2]);
  if (dong.ok && dong.rows[0]) {
    bao(dong.rows[0].da_dong === true, "việc đã đóng", String(dong.rows[0].da_dong));
    bao(dong.rows[0].resolution === "khong_tim_thay_giao_dich",
      "lý do đóng ghi đúng", String(dong.rows[0].resolution));
  }

  // Việc cũ đã đóng nên xếp được một việc MỚI cho cùng txn_ref. Giờ mới kiểm resolve.
  const eq2 = await goi(db, "enqueue_reconciliation(retry_requested) sau khi việc cũ đã đóng",
    "select public.enqueue_reconciliation($1, 'retry_requested') as kq", [txn2]);
  if (eq2.ok) bao(eq2.rows[0].kq === "queued", "việc cũ đóng rồi thì xếp được việc mới",
    eq2.rows[0].kq);

  const rs = await goi(db, "resolve_reconciliation(đóng việc mới)",
    "select public.resolve_reconciliation($1, 'da_doi_soat_tay') as kq", [txn2]);
  if (rs.ok) bao(rs.rows[0].kq === true, "việc được đóng bằng tay", String(rs.rows[0].kq));

  const rsLai = await goi(db, "resolve_reconciliation lần hai",
    "select public.resolve_reconciliation($1, 'lap') as kq", [txn2]);
  if (rsLai.ok) bao(rsLai.rows[0].kq === false, "đóng một việc đã đóng thì trả false",
    String(rsLai.rows[0].kq));
}

const sweep = await goi(db, "sweep_stale_payments(0 phút)",
  "select public.sweep_stale_payments(interval '0 minutes', 100) as c");
if (sweep.ok) bao(Number.isFinite(Number(sweep.rows[0].c)),
  "quét được các lần thử treo", `${sweep.rows[0].c} lần thử`);

const flag = await goi(db, "flag_exhausted_reconciliations(1)",
  "select public.flag_exhausted_reconciliations(1) as c");
if (flag.ok) bao(Number.isFinite(Number(flag.rows[0].c)),
  "đánh dấu được đơn cần người xem", `${flag.rows[0].c} đơn`);

console.log("");

// Kiểm tín hiệu giao dịch chưa hoàn tất, giao dịch đảo và việc cấp lại URL.

console.log("=== C1 / C2 / C4 — ba đường mất tiền ===");

/* Một số nhánh BẮT BUỘC phải ném. Khung `goi` ở trên coi mọi exception là HỎNG, nên
   cần khung ngược lại: không ném mới là HỎNG.                                      */
async function phaiNem(db, nhan, chuoiTrongLoi, sql, params = []) {
  try {
    await db.query(sql, params);
    bao(false, nhan, "KHÔNG ném — đáng lẽ phải ném");
    return false;
  } catch (e) {
    const khop = String(e.message).includes(chuoiTrongLoi);
    bao(khop, nhan, khop ? `ném '${chuoiTrongLoi}'` : `ném nhầm: ${e.message}`);
    return khop;
  }
}

// Giao dịch 01 chưa hoàn tất vẫn giữ lần thử pending.
const donC1 = await datDonMoi("đơn cho C1 (trạng thái 01)", 1);
if (donC1) {
  const r = await goi(db, "confirm_payment với vnp_TransactionStatus '01'", `
    select public.confirm_payment($1, $2, '14200003', '00', '01', 'NCB', '{}'::jsonb) as kq`,
    [donC1.txnRef, 175000]);
  if (r.ok) bao(r.rows[0].kq === "gateway_pending", "C1 trả 'gateway_pending'",
    `trả '${r.rows[0].kq}'`);

  const tt = await goi(db, "trạng thái lần thử sau C1", `
    select p.status::text st,
           (select r.reason from public.payment_reconciliations r
             where r.txn_ref = p.txn_ref and r.resolved_at is null) ly_do
      from public.payments p where p.txn_ref = $1`, [donC1.txnRef]);
  if (tt.ok && tt.rows[0]) {
    bao(tt.rows[0].st === "pending", "C1 GIỮ NGUYÊN lần thử ở 'pending', không 'failed'",
      tt.rows[0].st);
    bao(tt.rows[0].ly_do === "gateway_pending", "C1 để lại việc đối soát đang mở",
      String(tt.rows[0].ly_do));
  }

  // C4: đơn còn việc đối soát chưa đóng thì KHÔNG được cấp URL thanh toán mới.
  await phaiNem(db, "C4 chặn mở lần thử mới khi còn việc đối soát",
    "PAYMENT_UNDER_RECONCILIATION",
    "select * from public.create_payment_attempt($1)", [donC1.orderId]);
}

// --- C2: vnp_TransactionStatus '04' = giao dịch ĐẢO. Ngân hàng ĐÃ trừ tiền của khách.
const donC2 = await datDonMoi("đơn cho C2 (trạng thái 04)", 1);
if (donC2) {
  const r = await goi(db, "confirm_payment với vnp_TransactionStatus '04'", `
    select public.confirm_payment($1, 175000, '14200004', '00', '04', 'NCB', '{}'::jsonb) as kq`,
    [donC2.txnRef]);
  if (r.ok) bao(r.rows[0].kq === "reversed_transaction", "C2 trả 'reversed_transaction'",
    `trả '${r.rows[0].kq}'`);

  const tt = await goi(db, "trạng thái sau C2", `
    select p.status::text st, o.requires_manual_review xem_tay,
           (o.manual_review_reason is not null) co_ly_do
      from public.payments p join public.orders o on o.id = p.order_id
     where p.txn_ref = $1`, [donC2.txnRef]);
  if (tt.ok && tt.rows[0]) {
    // 'reversed' là giá trị enum được thêm bằng `alter type ... add value` trong
    // migration 0004. Dòng này là lần đầu nó được GHI vào một hàng thật.
    bao(tt.rows[0].st === "reversed", "C2 đặt lần thử sang enum 'reversed'", tt.rows[0].st);
    bao(tt.rows[0].xem_tay === true, "C2 gắn cờ đơn cần người xem lại",
      String(tt.rows[0].xem_tay));
    bao(tt.rows[0].co_ly_do === true, "C2 ghi lý do cho người đối soát đọc",
      String(tt.rows[0].co_ly_do));
  }
}

// --- C4, phần khó nhất: khách bị treo được mở lại ĐÚNG MỘT LẦN sau mã 91.
const donC4 = await datDonMoi("đơn cho C4 (mở lại đúng một lần)", 1);
if (donC4) {
  // create_payment_attempt từ chối lần thử đang treo. Edge Function phải xếp việc
  // qua giao dịch khác vì raise exception hoàn tác mọi ghi chép của lần gọi này.
  await phaiNem(db, "C4 lần đầu bấm lại: bị chặn",
    "PAYMENT_UNDER_RECONCILIATION",
    "select * from public.create_payment_attempt($1)", [donC4.orderId]);

  const v0 = await goi(db, "sau câu raise: hàng đợi đối soát", `
    select count(*)::text c from public.payment_reconciliations
     where txn_ref = $1 and resolved_at is null`, [donC4.txnRef]);
  if (v0.ok) bao(v0.rows[0].c === "0",
    "C5: câu raise KHÔNG để lại việc nào — SQL không tự xếp hàng được",
    `${v0.rows[0].c} việc`);

  // Việc xếp hàng là của tầng gọi, bằng một giao dịch riêng.
  const eqR = await goi(db, "enqueue_retry_for_order (Edge Function gọi lượt riêng)",
    "select public.enqueue_retry_for_order($1) as kq", [donC4.orderId]);
  if (eqR.ok) bao(eqR.rows[0].kq === "queued",
    "C5: lượt riêng xếp được việc", `trả '${eqR.rows[0].kq}'`);

  const v = await goi(db, "việc vừa được xếp", `
    select reason from public.payment_reconciliations
     where txn_ref = $1 and resolved_at is null`, [donC4.txnRef]);
  if (v.ok) bao(v.rows[0]?.reason === "retry_requested",
    "việc mang lý do 'retry_requested'", String(v.rows[0]?.reason));

  // QUERYDR trả 91 "không thấy giao dịch" → mở khóa đúng một lần.
  const mk = await goi(db, "mark_querydr_not_found (giả lập QUERYDR mã 91)",
    "select public.mark_querydr_not_found($1) as kq", [donC4.txnRef]);
  if (mk.ok) bao(mk.rows[0].kq === true, "mã 91 mở khóa cho khách thử lại",
    String(mk.rows[0].kq));

  const lai = await goi(db, "C4 bấm lại sau khi được mở khóa",
    "select * from public.create_payment_attempt($1)", [donC4.orderId]);
  if (lai.ok && lai.rows[0]) {
    bao(lai.rows[0].txn_ref === donC4.txnRef,
      "dùng LẠI đúng txn_ref cũ, không sinh mã mới", String(lai.rows[0].txn_ref));
  }

  // Và chỉ một lần: dấu mở khóa bị xóa ngay khi cấp URL, nên lần sau phải hỏi lại.
  await phaiNem(db, "C4 bấm lần nữa: lại bị chặn (mở khóa chỉ dùng được MỘT lần)",
    "PAYMENT_UNDER_RECONCILIATION",
    "select * from public.create_payment_attempt($1)", [donC4.orderId]);
}

console.log("");

// IPN 01 ghi tín hiệu vào payments dù lý do trong hàng đợi vẫn là retry_requested.
// QUERYDR 91 sau đó phải giữ lần thử đang khóa.

console.log("=== C7: mã 91 KHÔNG được mở khóa khi VNPay đã báo '01' ===");

const donC7 = await datDonMoi("đơn cho C7 (IPN 01 đến sau)", 1);
if (donC7) {
  // Tạo việc đối soát mở với lý do retry_requested.
  const q1 = await goi(db, "xếp việc 'retry_requested'",
    "select public.enqueue_reconciliation($1, 'retry_requested') as kq", [donC7.txnRef]);
  if (q1.ok) bao(q1.rows[0].kq === "queued", "C7 dựng được việc 'retry_requested'",
    `trả '${q1.rows[0].kq}'`);

  // Gửi IPN 01 để cập nhật transaction_status.
  const ipn = await goi(db, "IPN '01' đến sau việc đang mở", `
    select public.confirm_payment($1, 175000, null, '00', '01', 'NCB', '{}'::jsonb) as kq`,
    [donC7.txnRef]);
  if (ipn.ok) bao(ipn.rows[0].kq === "gateway_pending", "C7 IPN '01' trả 'gateway_pending'",
    `trả '${ipn.rows[0].kq}'`);

  const tt = await goi(db, "dấu vết sau IPN '01'", `
    select p.transaction_status ts,
           (select r.reason from public.payment_reconciliations r
             where r.txn_ref = p.txn_ref and r.resolved_at is null) ly_do
      from public.payments p where p.txn_ref = $1`, [donC7.txnRef]);
  if (tt.ok && tt.rows[0]) {
    bao(tt.rows[0].ts === "01", "C7 lần thử GHI ĐƯỢC transaction_status '01'",
      String(tt.rows[0].ts));
    // Lý do trong hàng đợi vẫn là retry_requested.
    bao(tt.rows[0].ly_do === "retry_requested",
      "C7 lý do trong hàng đợi VẪN LÀ lý do cũ — on conflict do nothing",
      String(tt.rows[0].ly_do));
  }

  // Mã 91 đến sau không được mở khóa lần thử đã có IPN 01.
  const mk = await goi(db, "mark_querydr_not_found sau khi đã nhận '01'",
    "select public.mark_querydr_not_found($1) as kq", [donC7.txnRef]);
  if (mk.ok) bao(mk.rows[0].kq === false,
    "C7 mã 91 TỪ CHỐI mở khóa vì đã có tín hiệu thật từ VNPay",
    `trả ${mk.rows[0].kq} (phải là false)`);

  const dau = await goi(db, "dấu mở khóa", `
    select (querydr_not_found_at is null) chua_mo from public.payments where txn_ref = $1`,
    [donC7.txnRef]);
  if (dau.ok) bao(dau.rows[0].chua_mo === true, "C7 không đặt dấu mở khóa",
    String(dau.rows[0].chua_mo));

  // 4. Và khách vẫn bị chặn, tức không có URL mới nào được ký trên txn_ref ấy.
  await phaiNem(db, "C7 không cấp lại URL trên cùng txn_ref",
    "PAYMENT_UNDER_RECONCILIATION",
    "select * from public.create_payment_attempt($1)", [donC7.orderId]);
}

// Lượt quét bỏ qua việc vừa đóng bằng mã 91.
const donC7b = await datDonMoi("đơn cho C7b (sweep xếp lại)", 1);
if (donC7b) {
  await goi(db, "xếp việc 'ipn_failed'",
    "select public.enqueue_reconciliation($1, 'ipn_failed')", [donC7b.txnRef]);
  const mk = await goi(db, "mã 91 đóng việc và mở khóa",
    "select public.mark_querydr_not_found($1) as kq", [donC7b.txnRef]);
  if (mk.ok) bao(mk.rows[0].kq === true, "C7b mã 91 mở khóa được khi CHƯA có tín hiệu nào",
    String(mk.rows[0].kq));

  // Đặt lần thử đủ cũ để rơi vào khoảng quét.
  await goi(db, "đẩy lần thử về quá khứ", `
    update public.payments set created_at = now() - interval '90 minutes' where txn_ref = $1`,
    [donC7b.txnRef]);

  const sw = await goi(db, "sweep_stale_payments vòng 1",
    "select public.sweep_stale_payments() as c");
  const con = await goi(db, "hàng đợi sau sweep", `
    select count(*)::text c from public.payment_reconciliations
     where txn_ref = $1 and resolved_at is null`, [donC7b.txnRef]);
  if (sw.ok && con.ok) bao(con.rows[0].c === "0",
    "C7b sweep KHÔNG xếp lại việc cho lần thử vừa được mở khóa",
    `${con.rows[0].c} việc mở (sweep báo ${sw.rows[0].c})`);

  // Và dấu mở khóa vẫn còn, nên khách dùng được đúng một lần như thiết kế.
  const lai = await goi(db, "C7b khách bấm lại sau khi được mở khóa",
    "select * from public.create_payment_attempt($1)", [donC7b.orderId]);
  if (lai.ok && lai.rows[0]) bao(lai.rows[0].txn_ref === donC7b.txnRef,
    "C7b khách vẫn lấy lại được đúng txn_ref cũ", String(lai.rows[0].txn_ref));
}

// Lượt xếp việc đến muộn phải giữ dấu mở khóa.
const donC7c = await datDonMoi("đơn cho C7c (lượt khôi phục đến muộn)", 1);
if (donC7c) {
  await goi(db, "xếp việc 'ipn_failed'",
    "select public.enqueue_reconciliation($1, 'ipn_failed')", [donC7c.txnRef]);
  await goi(db, "mã 91 mở khóa",
    "select public.mark_querydr_not_found($1)", [donC7c.txnRef]);
  // Việc xếp hàng dùng giao dịch riêng nên có thể tới sau mã 91.
  const tre = await goi(db, "enqueue_retry_for_order đến SAU khi đã mở khóa",
    "select public.enqueue_retry_for_order($1) as kq", [donC7c.orderId]);
  if (tre.ok) bao(tre.rows[0].kq === "already_unlocked",
    "C7c lượt khôi phục đến muộn KHÔNG khóa lại khách",
    `trả '${tre.rows[0].kq}' (phải là 'already_unlocked')`);
}

console.log("");

/* ------------------------------------------------------ 4. Vài hàm còn lại */

console.log("=== Vài hàm khác trên đường đi của người dùng ===");

const tim = await goi(db, "vn_normalize (bỏ dấu tiếng Việt)",
  "select public.vn_normalize('Áo Thun Cổ Tròn') as t");
if (tim.ok) {
  // Ở đây `unaccent` là BẢN GIẢ. Nên dòng này chỉ chứng minh hàm GỌI ĐƯỢC
  // và trả về chữ thường, KHÔNG chứng minh việc bỏ dấu trên Supabase thật.
  bao(typeof tim.rows[0].t === "string" && tim.rows[0].t === tim.rows[0].t.toLowerCase(),
    "vn_normalize chạy được và trả chữ thường", `"${tim.rows[0].t}" (unaccent là bản giả)`);
}

const huy = await goi(db, "cancel_expired_orders()",
  "select public.cancel_expired_orders() as c");
if (huy.ok) bao(Number.isFinite(Number(huy.rows[0].c)), "hàm hủy đơn quá hạn chạy được",
  `${huy.rows[0].c} đơn`);

const ad = await goi(db, "is_admin()", "select public.is_admin() as b");
if (ad.ok) bao(ad.rows[0].b === false, "người dùng thường không phải admin",
  String(ad.rows[0].b));

// Chữ ký thật chỉ có 5 tham số và trả về void — tỉnh/huyện/xã được TRA từ
// shipping_areas theo ward_code, không do người gọi truyền vào. Lần viết đầu của
// tệp này truyền 11 tham số và PostgreSQL từ chối thẳng (42883).
const dc = await goi(db, "save_shipping_address(thêm địa chỉ mới)",
  "select public.save_shipping_address('Trần Thị B', '0900000002', '99 Nguyễn Huệ', '00001')");
if (dc.ok) {
  const d = await goi(db, "đếm địa chỉ sau khi lưu", `
    select count(*)::text c,
           (select province_name from public.addresses where receiver_name = 'Trần Thị B') tinh
      from public.addresses where user_id = $1`, [UID]);
  if (d.ok) {
    bao(d.rows[0].c === "2", "người dùng có 2 địa chỉ", `được ${d.rows[0].c}`);
    bao(d.rows[0].tinh === "Thành phố Hồ Chí Minh",
      "tên tỉnh được TRA từ shipping_areas, không do người gọi truyền",
      String(d.rows[0].tinh));
  }
}

// `delete_shipping_address` CHƯA được gọi ở đây. Nó ném exception cho địa chỉ không
// phải của mình, mà khung `goi` trên coi mọi exception là HỎNG — nên muốn kiểm nó
// phải thêm một khung "phải ném đúng lỗi này". Ghi ra đây để không ai tưởng là đã kiểm.

console.log("");

/* ------------------------------------------------------------------ Kết luận */

await db.close();

console.log("=".repeat(62));
if (soLoi > 0) {
  console.log(`CỔNG 9 ĐỎ: ${soLoi} điều kiện không đạt.`);
  console.log("Mỗi dòng HỎNG ở trên là một lỗi mà cổng 8 và `supabase db push` đều cho đi lọt.");
  process.exit(1);
}
console.log("CỔNG 9 XANH: đường đặt hàng và đường đối soát đã được THỰC THI, không chỉ được tạo.");
console.log("Nhắc lại: đây KHÔNG phải VNPay, KHÔNG kiểm RLS, và KHÔNG phủ hết nhánh.");
process.exit(0);
