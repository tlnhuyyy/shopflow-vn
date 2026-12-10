// Nạp migration bằng PostgreSQL trong PGlite và kiểm cấu trúc đã tạo.
// Gọi hàm trong smoke.mjs để kiểm phần thân PL/pgSQL được phân tích lúc chạy.

import { PGlite } from "@electric-sql/pglite";
import { pg_trgm } from "@electric-sql/pglite/contrib/pg_trgm";
import { NEN, UNACCENT, CAU_UNACCENT, thayThe } from "./nen.mjs";
import { readFileSync, readdirSync } from "node:fs";
import { join } from "node:path";

const REPO = process.argv[2];
if (!REPO) {
  console.error("Dùng: node run_migrations.mjs <đường dẫn repo>");
  process.exit(2);
}
const MIG_DIR = join(REPO, "supabase", "migrations");

let soLoi = 0;
const bao = (ok, nhan, them = "") => {
  if (!ok) soLoi += 1;
  console.log(`  ${ok ? "ĐẠT  " : "HỎNG "} | ${nhan}${them ? "  " + them : ""}`);
};

// Dựng phần Supabase tối thiểu trước khi nạp migration.


// Dùng hàm unaccent thay thế vì PGlite thiếu extension. Phần này chỉ kiểm được chữ ký hàm.


// Chỉ thay đúng một câu DDL tạo unaccent để lỗi chính tả vẫn được PostgreSQL báo.

/* ------------------------------------------------------------------ 3. Chạy migration */

const db = await PGlite.create({ extensions: { pg_trgm } });
const phienBan = (await db.query("select version()")).rows[0].version;
console.log("PostgreSQL:", phienBan);
console.log("");

console.log("=== Dựng nền giống Supabase (role, auth, storage, unaccent) ===");
try {
  await db.exec(NEN);
  await db.exec(UNACCENT);
} catch (e) {
  // Dừng nếu không dựng được dữ liệu và schema nền.
  console.error("DỪNG: không dựng được nền Supabase giả:", e.message);
  process.exit(2);
}
console.log("  nền đã dựng (đây là BẢN GIẢ — xem chú thích đầu tệp để biết nó che gì)");
console.log("");

function doanCauLenh(sql, viTri) {
  // Chỉ dùng thông tin này khi in vị trí lỗi.
  if (!Number.isFinite(viTri) || viTri <= 0) return null;
  const truoc = sql.slice(0, viTri);
  const dong = truoc.split("\n").length;
  const batDau = Math.max(truoc.lastIndexOf(";") + 1, 0);
  const doan = sql.slice(batDau, viTri + 160).trim().split("\n").slice(0, 3).join("\n");
  return { dong, doan };
}

const files = readdirSync(MIG_DIR).filter((f) => f.endsWith(".sql")).sort();
let tongThay = 0;
let hong = null;

for (const f of files) {
  const goc = readFileSync(join(MIG_DIR, f), "utf8");
  const { sql, soThay } = thayThe(goc, f);
  tongThay += soThay;

  console.log(`=== ${f} ===`);
  if (soThay) console.log(`  [THAY THẾ] 1 câu: ${CAU_UNACCENT}`);

  // Chuyển nguyên tệp vào PostgreSQL trong một giao dịch. Cắt theo dấu chấm phẩy
  // có thể sai khi gặp chú thích lồng hoặc chuỗi E có dấu nháy thoát.
  try {
    await db.exec(`begin;\n${sql}\ncommit;`);
    console.log("  OK — cả file chạy sạch, đã commit");
  } catch (e) {
    try { await db.exec("rollback;"); } catch { /* đã rollback sẵn */ }
    const viTri = Number(e?.position ?? e?.cause?.position ?? NaN);
    const noi = doanCauLenh(sql, viTri);
    console.log(`  VĂNG. PostgreSQL nói: ${e.message}`);
    if (e?.code) console.log(`  SQLSTATE: ${e.code}`);
    if (noi) {
      console.log(`  Khoảng dòng ${noi.dong}:`);
      console.log(noi.doan.split("\n").map((l) => "    " + l).join("\n"));
    }
    hong = f;
    break;
  }
  console.log("");
}

console.log("=".repeat(62));
if (hong) {
  console.log(`KẾT QUẢ: VĂNG tại ${hong}. \`supabase db push\` sẽ thất bại y như vậy.`);
  process.exit(1);
}
console.log(`KẾT QUẢ: cả ${files.length} migration chạy sạch.`);
console.log(`(${tongThay} câu unaccent được thay bằng no-op; pg_cron dùng catalog stub và được ghi riêng ở trên — KHÔNG kiểm extension/scheduler thật)`);
console.log("");

// Kiểm cấu trúc bắt buộc sau khi nạp migration.

console.log("Hậu kiểm (mỗi dòng là điều kiện đậu):");

const PHAI_CO = [
  ["bảng payment_reconciliations",
   "select count(*) c from pg_tables where schemaname='public' and tablename='payment_reconciliations'", 1],
  ["cột payments.querydr_not_found_at",
   "select count(*) c from information_schema.columns where table_schema='public' and table_name='payments' and column_name='querydr_not_found_at'", 1],
  ["giá trị enum 'reversed'",
   "select count(*) c from pg_enum e join pg_type t on t.oid=e.enumtypid where t.typname='payment_attempt_status' and e.enumlabel='reversed'", 1],
  ["6 hàm đối soát",
   "select count(*) c from pg_proc p join pg_namespace n on n.oid=p.pronamespace where n.nspname='public' and p.proname in ('enqueue_reconciliation','resolve_reconciliation','claim_reconciliations','mark_querydr_not_found','sweep_stale_payments','flag_exhausted_reconciliations')", 6],
  ["view shipping_provinces",
   "select count(*) c from pg_views where schemaname='public' and viewname='shipping_provinces'", 1],
  ["4 policy avatar trên storage.objects",
   "select count(*) c from pg_policies where schemaname='storage' and tablename='objects' and policyname like 'avatar_%'", 4],
  ["chỉ MỘT overload create_payment_attempt",
   "select count(*) c from pg_proc p join pg_namespace n on n.oid=p.pronamespace where n.nspname='public' and p.proname='create_payment_attempt'", 1],
];

for (const [nhan, q, mong] of PHAI_CO) {
  const c = Number((await db.query(q)).rows[0].c);
  bao(c === mong, nhan, `(được ${c}, cần ${mong})`);
}

// Kiểm chữ ký create_payment_attempt có đủ ba cột đầu ra.
{
  const r = await db.query(`
    select p.proargnames as ten, p.proretset as nhieu_hang
      from pg_proc p join pg_namespace n on n.oid = p.pronamespace
     where n.nspname = 'public' and p.proname = 'create_payment_attempt'`);
  const ten = r.rows[0]?.ten ?? [];
  const ra = ten.slice(1); // bỏ tham số vào p_order_id
  const mong = ["txn_ref", "amount_vnd", "created_at"];
  bao(
    r.rows[0]?.nhieu_hang === true && JSON.stringify(ra) === JSON.stringify(mong),
    "create_payment_attempt trả về (txn_ref, amount_vnd, created_at)",
    `(được [${ra.join(", ")}])`,
  );
}

console.log("");
console.log("Đếm tham khảo (KHÔNG phải điều kiện đậu):");
for (const [nhan, q] of [
  ["bảng  ", "select count(*) c from pg_tables where schemaname='public'"],
  ["view  ", "select count(*) c from pg_views where schemaname='public'"],
  ["hàm   ", "select count(*) c from pg_proc p join pg_namespace n on n.oid=p.pronamespace where n.nspname='public'"],
  ["enum  ", "select count(*) c from pg_type t join pg_namespace n on n.oid=t.typnamespace where n.nspname='public' and t.typtype='e'"],
  ["index ", "select count(*) c from pg_indexes where schemaname='public'"],
  ["policy public", "select count(*) c from pg_policies where schemaname='public'"],
  ["policy storage", "select count(*) c from pg_policies where schemaname='storage'"],
]) {
  console.log(`  ${nhan}: ${Number((await db.query(q)).rows[0].c)}`);
}

await db.close();

console.log("");
if (soLoi > 0) {
  console.log(`${soLoi} hậu kiểm HỎNG — migration chạy được nhưng không tạo ra thứ đáng lẽ phải có.`);
  process.exit(1);
}
console.log("Mọi hậu kiểm ĐẠT.");
console.log("Nhắc lại: cổng này KHÔNG kiểm thân hàm PL/pgSQL, và KHÔNG phải Supabase.");
process.exit(0);
