// Thay đổi từng migration trong lúc thử rồi chạy run_migrations.mjs để xem lỗi nào được phát hiện.
// Khôi phục tệp sau mỗi ca.

import { readFileSync, writeFileSync, copyFileSync, mkdtempSync } from "node:fs";
import { execFileSync } from "node:child_process";
import { tmpdir } from "node:os";
import { join, basename } from "node:path";

const REPO = "../../..";
const MIG = (n) => `${REPO}/supabase/migrations/${n}`;
const M1 = MIG("20261123000001_init_shopflow_vn.sql");
const M3 = MIG("20261123000003_support_schema.sql");
const M4 = MIG("20261123000004_payment_reconciliation.sql");

const BAK = mkdtempSync(join(tmpdir(), "pg-inject-"));
const FILES = [M1, M3, M4];
const luu = (f) => join(BAK, basename(f));
for (const f of FILES) copyFileSync(f, luu(f));
const khoiPhuc = () => { for (const f of FILES) copyFileSync(luu(f), f); };

function chayCong() {
  try {
    const out = execFileSync(process.execPath, ["run_migrations.mjs", REPO], {
      encoding: "utf8", stdio: "pipe",
    });
    return { do: false, out };
  } catch (e) {
    return { do: true, out: (e.stdout || "") + (e.stderr || "") };
  }
}

function sua(file, truoc, sau) {
  const s = readFileSync(file, "utf8");
  const n = s.split(truoc).length - 1;
  if (n !== 1) throw new Error(`neo xuat hien ${n} lan trong ${basename(file)}: ${truoc.slice(0, 50)}`);
  writeFileSync(file, s.split(truoc).join(sau));
}

const CAC_CA = [
  ["Bỏ DROP FUNCTION — kiểu trả về đổi mà không drop trước", () =>
    sua(M4, "drop function if exists public.create_payment_attempt(bigint);", "-- (tiêm lỗi)")],

  // PostgreSQL phân tích giá trị reversed trong thân hàm lúc gọi. Bước hậu kiểm
  // phát hiện giá trị enum bị thiếu nhờ danh sách bắt buộc.
  ["Bỏ giá trị enum mà thân hàm có dùng (chỉ HẬU KIỂM bắt, không phải lúc chạy)", () =>
    sua(M4, "alter type public.payment_attempt_status add value if not exists 'reversed';", "-- (tiêm lỗi)")],

  ["Bảng đứng sau nhưng được tham chiếu trước (sai thứ tự khai báo)", () =>
    sua(M4, "create table if not exists public.payment_reconciliations", "create table if not exists public.payment_reconciliations_doi_ten")],

  ["Thân hàm dollar-quote bị cắt (đô-la đơn thay vì đôi)", () => {
    const s = readFileSync(M3, "utf8");
    const i = s.indexOf("$$");
    if (i < 0) throw new Error("khong tim thay $$ trong 0003");
    writeFileSync(M3, s.slice(0, i) + "$" + s.slice(i + 2));
  }],

  ["GRANT cho role không tồn tại", () =>
    sua(M1, "grant execute on function public.cancel_expired_orders() to service_role;",
            "grant execute on function public.cancel_expired_orders() to role_nay_khong_ton_tai;")],

  // Câu tạo extension viết sai cần báo lỗi khi nạp migration.
  ["Câu CREATE EXTENSION unaccent viết sai chính tả (WIHT)", () =>
    sua(M1, "create extension if not exists unaccent with schema extensions;",
            "create extension if not exists unaccent wiht schema extensions;")],

  // Tên cột trong thân PL/pgSQL được kiểm khi hàm chạy.
  ["[CHỖ MÙ ĐÃ BIẾT] cột sai tên trong thân hàm PL/pgSQL", () =>
    sua(M4, "set querydr_not_found_at = now()", "set cot_khong_he_ton_tai = now()"), true],
];

console.log("Kiểm tra nền: cổng 8 phải XANH trước khi tiêm.\n");
khoiPhuc();
const nen = chayCong();
if (nen.do) {
  console.log("DỪNG: cổng 8 đã đỏ sẵn khi chưa tiêm gì. Sửa cổng trước.");
  console.log(nen.out.split("\n").slice(-12).join("\n"));
  process.exit(2);
}
console.log("  nền XANH\n");

// Ca có choMu = true kiểm các lỗi thân hàm mà bước nạp migration chưa phát hiện.
let soDo = 0;
let soCanDo = 0;
let choMuConDo = 0;

for (const [ten, lam, choMu] of CAC_CA) {
  khoiPhuc();
  try {
    lam();
  } catch (e) {
    console.log(`  BỎ QUA  | ${ten}\n           (không đặt được neo: ${e.message})`);
    continue;
  }
  if (!choMu) soCanDo += 1;

  const r = chayCong();
  const loi = (r.out.match(/PostgreSQL nói: (.+)/) || r.out.match(/PostgreSQL noi: (.+)/) || [, "(không đọc được)"])[1].trim();

  if (r.do && !choMu) {
    soDo += 1;
    console.log(`  ĐỎ        | ${ten}`);
    console.log(`              PostgreSQL: ${loi}`);
  } else if (r.do && choMu) {
    choMuConDo += 1;
    console.log(`  ĐỎ (BẤT NGỜ) | ${ten}`);
    console.log(`              Chỗ mù này nay bắt được — cập nhật lại tài liệu.`);
  } else if (!r.do && choMu) {
    console.log(`  XANH (ĐÚNG DỰ KIẾN) | ${ten}`);
    console.log(`              Đây là chỗ mù đã ghi trong docs/KIEM_CHUNG.md, không phải lỗi của bộ tiêm.`);
  } else {
    console.log(`  !!! VẪN XANH | ${ten}  <-- cổng 8 KHÔNG bắt được lớp lỗi này, VÀ chưa ai biết`);
  }
}

khoiPhuc();
const sau = chayCong();
console.log("");
console.log("=".repeat(62));
console.log(`${soDo}/${soCanDo} ca đáng lẽ phải đỏ thì đã đỏ.`);
if (choMuConDo) console.log(`${choMuConDo} chỗ mù đã biết nay lại bắt được — nên cập nhật tài liệu.`);
console.log(`Sau khi khôi phục: cổng 8 ${sau.do ? "ĐỎ — KHÔI PHỤC HỎNG, kiểm lại repo ngay!" : "XANH"}`);
process.exit(sau.do ? 2 : (soDo === soCanDo ? 0 : 1));
