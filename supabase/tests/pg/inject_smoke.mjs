// Thay đổi một migration mỗi lần và so kết quả kiểm tĩnh, nạp SQL và chạy hàm.
// Chỉ tính lỗi smoke khi output có dấu hiệu của lỗi đang thử.

import { readFileSync, writeFileSync, copyFileSync, mkdtempSync, existsSync } from "node:fs";
import { execFileSync } from "node:child_process";
import { tmpdir } from "node:os";
import { join, basename } from "node:path";

const REPO = "../../..";
const MIG = (n) => `${REPO}/supabase/migrations/${n}`;
const M4 = MIG("20261123000004_payment_reconciliation.sql");
const M5 = MIG("20261124000005_fix_retry_enqueue.sql");
const M6 = join(REPO, "supabase", "migrations", "20261124000006_fix_unlock_guard.sql");

const DENO = "C:\\dev\\deno\\deno.exe";
const coDeno = existsSync(DENO);

// Chỉ sao lưu các migration được thay trong test này.
const BAK = mkdtempSync(join(tmpdir(), "pg-inject-smoke-"));
const luu = (f) => join(BAK, basename(f));

function chay(cmd, args, cwd) {
  try {
    const out = execFileSync(cmd, args, { encoding: "utf8", stdio: "pipe", cwd });
    return { do: false, out };
  } catch (e) {
    return { do: true, out: (e.stdout || "") + (e.stderr || "") };
  }
}

// Chạy kiểm tĩnh từ gốc repo để các đường dẫn tương đối trỏ đúng.
const cong7 = () => (coDeno ? chay(DENO, ["test", "--allow-read", "supabase/tests/"], REPO) : null);
const cong8 = () => chay(process.execPath, ["run_migrations.mjs", REPO]);
const cong9 = () => chay(process.execPath, ["smoke.mjs", REPO]);

function sua(file, truoc, sau) {
  const s = readFileSync(file, "utf8");
  const n = s.split(truoc).length - 1;
  if (n !== 1) throw new Error(`neo xuat hien ${n} lan trong ${basename(file)}: ${truoc.slice(0, 60)}`);
  writeFileSync(file, s.split(truoc).join(sau));
}

// Mỗi ca ghi tệp cần sửa, chuỗi thay thế và dấu hiệu lỗi mong đợi từ smoke.mjs.
const CAC_CA = [
  {
    // Sửa migration định nghĩa mark_querydr_not_found có hiệu lực sau cùng.
    nhan: "Cột sai tên trong thân hàm PL/pgSQL (chỗ mù kinh điển của cổng 8)",
    tep: M6,
    lamHong: () => sua(M6, "update public.payments set querydr_not_found_at = now()",
                           "update public.payments set cot_khong_he_ton_tai = now()"),
    dauHieu: "cot_khong_he_ton_tai",
  },
  {
    nhan: "Đổi giá trị trả về của confirm_payment ('ok' → 'xong')",
    tep: M4,
    lamHong: () => sua(M4, "  return 'ok';\nend $$;", "  return 'xong';\nend $$;"),
    dauHieu: "confirm_payment trả 'ok'",
  },
  {
    nhan: "Bỏ lời gọi adjust_order_stock — kho không bao giờ bị trừ",
    tep: M4,
    lamHong: () => sua(M4, "if not public.adjust_order_stock(v_order.id, false) then",
                           "if false then"),
    dauHieu: "tồn kho bị trừ 2",
  },
  {
    nhan: "Đổi khuôn txn_ref mà enqueue_reconciliation chấp nhận",
    tep: M4,
    lamHong: () => sua(M4, "p_txn_ref !~ '^VP[0-9]{1,19}$'", "p_txn_ref !~ '^ZZ[0-9]{1,19}$'"),
    dauHieu: "invalid_txn_ref",
  },
  {
    // Đặt lệnh xếp việc ngay trước raise để kiểm việc phát hiện câu ghi bị hoàn tác.
    nhan: "C5 — dựng lại lỗi thật: ghi hàng đợi ngay trước câu raise",
    tep: M5,
    lamHong: () => sua(M5, "    if v_not_found is null then\n      raise exception 'PAYMENT_UNDER_RECONCILIATION';",
                           "    if v_not_found is null then\n      perform public.enqueue_reconciliation(v_ref, 'retry_requested');\n      raise exception 'PAYMENT_UNDER_RECONCILIATION';"),
    // Lệnh perform bị hoàn tác ngay nên không đổi hành vi quan sát được.
    // Bài kiểm tĩnh mới đọc được câu lệnh này.
    choMu9: "cổng 9 đo hành vi; câu lệnh bị tiêm vốn không có hành vi nào",
    dauHieu: null,
  },
  {
    // Nhánh mở khóa phải giữ lần thử đã nhận IPN 01 dù QUERYDR trả 91.
    nhan: "C7 — dựng lại lỗi thật: mã 91 mở khóa dù VNPay đã báo '01'",
    tep: M6,
    lamHong: () => sua(M6, "  if v_txn_status in ('01', '04') then return false; end if;",
                           "  -- guard bi go de tiem loi"),
    dauHieu: "TỪ CHỐI mở khóa",
  },
  {
    // Lượt quét cần bỏ qua lần thử đã có dấu mở khóa.
    nhan: "C7b — dựng lại lỗi thật: sweep xếp lại việc vừa đóng bằng mã 91",
    tep: M6,
    lamHong: () => sua(M6, "       and p.querydr_not_found_at is null" + String.fromCharCode(10), ""),
    dauHieu: "sweep KHÔNG xếp lại",
  },
  {
    nhan: "C6 — dựng lại lỗi thật: bỏ tiền tố bảng, cột đụng tham số OUT",
    tep: M5,
    lamHong: () => sua(M5, "    update public.payments set querydr_not_found_at = null\n     where payments.txn_ref = v_ref;",
                           "    update public.payments set querydr_not_found_at = null\n     where txn_ref = v_ref;"),
    dauHieu: "ambiguous",
  },
];

console.log("Tiêm lỗi rồi chạy BA cổng trên cùng một migration hỏng.");
console.log("Đ = đỏ (bắt được) · X = xanh (bỏ lọt) · ? = bỏ qua");
console.log("");

// Chạy thử trên migration nguyên vẹn trước khi bắt đầu từng ca.
{
  const b8 = cong8(), b9 = cong9(), b7 = cong7();
  const xau = [];
  if (b8.do) xau.push("cổng 8");
  if (b9.do) xau.push("cổng 9");
  if (b7 && b7.do) xau.push("cổng 7");
  if (xau.length) {
    console.error(`DỪNG: ${xau.join(", ")} đã ĐỎ khi CHƯA tiêm lỗi. Sửa cho xanh trước đã.`);
    process.exit(2);
  }
  console.log(`  baseline sạch: cổng 8 xanh, cổng 9 xanh, cổng 7 ${b7 ? "xanh" : "BỎ QUA (không có deno)"}`);
  console.log("");
}

let saiDuKien = 0;
const bang = [];

for (const ca of CAC_CA) {
  copyFileSync(ca.tep, luu(ca.tep));
  try {
    ca.lamHong();

    const r8 = cong8();
    const r9 = cong9();
    const r7 = cong7();

    // Chỉ tính khi smoke báo đúng lỗi mong đợi.
    let dungLyDo = false;
    if (ca.choMu9) {
      // Ca này dự kiến không đổi kết quả của smoke.
      if (r9.do) {
        saiDuKien += 1;
        console.log(`  CẢNH BÁO | cổng 9 ĐỎ ở ca được tuyên bố là chỗ mù: ${ca.nhan}`);
      } else {
        console.log(`  CHỖ MÙ ĐÃ BIẾT | cổng 9 xanh — ${ca.choMu9}`);
      }
    } else {
      dungLyDo = r9.do && r9.out.includes(ca.dauHieu);
      if (r9.do && !dungLyDo) {
        saiDuKien += 1;
        console.log(`  CẢNH BÁO | cổng 9 đỏ nhưng KHÔNG thấy dấu hiệu "${ca.dauHieu}" — có thể đỏ vì lý do khác`);
        const d = r9.out.split("\n").filter((l) => l.includes("HỎNG")).slice(0, 2);
        for (const l of d) console.log(`             ${l.trim()}`);
      }
      if (!r9.do) {
        saiDuKien += 1;
        console.log(`  CẢNH BÁO | cổng 9 XANH dù đã tiêm lỗi: ${ca.nhan}`);
      }
    }

    bang.push({ nhan: ca.nhan, c7: r7 ? r7.do : null, c8: r8.do, c9: dungLyDo, choMu: !!ca.choMu9 });
  } finally {
    // Khôi phục tệp kể cả khi test phát sinh lỗi.
    copyFileSync(luu(ca.tep), ca.tep);
  }
}

const ky = (b) => (b === null ? "?" : b ? "Đ" : "X");
console.log("");
console.log("| Ca tiêm | cổng 7 | cổng 8 | cổng 9 |");
console.log("|---|---|---|---|");
for (const r of bang) {
  const c9 = r.choMu ? "X (chỗ mù đã biết)" : ky(r.c9);
  console.log(`| ${r.nhan} | ${ky(r.c7)} | ${ky(r.c8)} | ${c9} |`);
}

const chiCong9 = bang.filter((r) => !r.c8 && r.c9 && r.c7 !== true).length;
const cong7Cung = bang.filter((r) => r.c7 === true && r.c9).length;

console.log("");
console.log("=".repeat(62));
console.log(`${bang.filter((r) => r.c9).length}/${bang.length} ca bị cổng 9 bắt đúng lý do.`);
console.log(`${bang.filter((r) => r.c8).length}/${bang.length} ca bị cổng 8 bắt.`);
if (coDeno) {
  console.log(`${cong7Cung}/${bang.length} ca cổng 7 CŨNG bắt được.`);
  console.log(`${chiCong9}/${bang.length} ca CHỈ cổng 9 bắt được.`);
  console.log("");
  console.log("ĐỌC CON SỐ TRÊN CHO ĐÚNG. Bảng này đo khả năng CHẶN TÁI PHÁT, không đo");
  console.log("khả năng PHÁT HIỆN. Cổng 7 bắt được C5 và C6 chỉ vì sau khi cổng 9 tìm ra");
  console.log("hai lỗi đó, người ta mới viết vào cổng 7 hai phép so chuỗi nhắm thẳng vào");
  console.log("chúng. Trước ngày 24/11/2026, cổng 7 chạy xanh 56/56 trong khi cả hai lỗi");
  console.log("vẫn nằm nguyên trong mã — một lỗi khiến khách kẹt vĩnh viễn, một lỗi làm");
  console.log("văng 42702 trên đúng đường gỡ kẹt.");
  console.log("");
  console.log("Phép so chuỗi chỉ bắt được lỗi ĐÃ BIẾT. Gọi thật thì bắt được lỗi CHƯA AI");
  console.log("NGHĨ TỚI. Hai việc khác nhau, và cột 'cổng 7' ở trên chỉ nói về việc thứ nhất.");
} else {
  console.log("Cổng 7 bị bỏ qua (không có deno) — KHÔNG kết luận gì về phần việc riêng của cổng 9.");
}

if (saiDuKien > 0) {
  console.log("");
  console.log(`${saiDuKien} cảnh báo ở trên — đọc kỹ trước khi tin con số nào.`);
  process.exit(1);
}
process.exit(0);
