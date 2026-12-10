// Kiểm tra delimiter, thân hàm, search_path và BOM trong migration SQL.
// PostgreSQL chấp nhận $$ hoặc $tag$ để bao thân hàm. Một dấu $ đơn sẽ làm
// migration lỗi cú pháp ngay khi nạp.
// Chạy bằng node supabase/tests/verify_sql_lexical.mjs.

import { readFileSync, readdirSync } from 'node:fs';
import { join } from 'node:path';

const MIG = 'supabase/migrations';
const files = readdirSync(MIG).filter((f) => f.endsWith('.sql')).sort();
const problems = [];

// Báo lỗi nếu không tìm thấy đủ migration để kiểm tra.
if (files.length < 3) problems.push(`Chỉ thấy ${files.length} file .sql trong ${MIG} — nghi sai đường dẫn`);

let totalFuncs = 0;
let totalBodies = 0;

for (const f of files) {
  const src = readFileSync(join(MIG, f), 'utf8');
  const lines = src.split(/\r?\n/);

  // 1. Dấu `$` đơn dùng làm delimiter. Hai dạng thật đã gặp: `as $` cuối dòng, và
  //    `$;` / `end $;` cuối dòng.
  lines.forEach((line, i) => {
    if (/\bas\s+\$\s*$/i.test(line)) {
      problems.push(`${f}:${i + 1}  mở thân hàm bằng '$' ĐƠN, PostgreSQL cần '$$' hoặc '$tag$'`);
    }
    if (/(^|[^$])\$\s*;\s*$/.test(line) && !/\$\$\s*;\s*$/.test(line)) {
      problems.push(`${f}:${i + 1}  đóng thân hàm bằng '$' ĐƠN, PostgreSQL cần '$$' hoặc '$tag$'`);
    }
  });

  // 2. Số dấu `$$` phải CHẴN. Lẻ nghĩa là có thân hàm chưa đóng → mọi câu sau nó bị
  //    PostgreSQL hiểu là văn bản bên trong thân, lỗi sẽ hiện ở chỗ hoàn toàn khác.
  const dd = (src.match(/\$\$/g) ?? []).length;
  if (dd % 2 !== 0) problems.push(`${f}  có ${dd} dấu '$$' — số LẺ, tức còn một thân hàm chưa đóng`);
  totalBodies += dd / 2;

  // 3. Mỗi `create function` / `create or replace function` phải có một thân hàm.
  //    Hàm `language sql` một dòng dùng `return ...` thì không cần, nên chỉ đếm để đối chiếu.
  const defs = (src.match(/create\s+(?:or\s+replace\s+)?function/gi) ?? []).length;
  totalFuncs += defs;

  // 4. `security definer` mà thiếu `set search_path` là lỗ hổng leo thang quyền:
  //    kẻ gọi có thể dựng schema giả để chiếm quyền hàm. Đây là luật của Supabase.
  const blocks = src.split(/create\s+(?:or\s+replace\s+)?function/i).slice(1);
  blocks.forEach((b) => {
    const head = b.slice(0, 400);
    const name = (b.match(/^\s*(?:public\.)?([a-z_]+)/i) ?? [, '?'])[1];
    if (/security\s+definer/i.test(head) && !/set\s+search_path/i.test(head)) {
      problems.push(`${f}  hàm '${name}' là SECURITY DEFINER nhưng không ghim 'set search_path'`);
    }
  });

  // 5. BOM ở đầu file làm `psql` và một số trình chạy migration vỡ ở câu đầu tiên.
  if (src.charCodeAt(0) === 0xfeff) problems.push(`${f}  có BOM UTF-8 ở đầu file`);
}

// Kiểm tra số hàm và thân hàm tối thiểu để phát hiện lỗi nhận diện.
if (totalFuncs < 10) problems.push(`Chỉ nhận ra ${totalFuncs} 'create function' — nghi regex sai, không phải code sạch`);
if (totalBodies < 5) problems.push(`Chỉ nhận ra ${totalBodies} thân hàm '$$...$$' — nghi regex sai`);

console.log(`SQL: ${files.length} file · ${totalFuncs} create function · ${totalBodies} thân hàm $$...$$`);
if (problems.length === 0) {
  console.log('0 vấn đề cú pháp từ vựng');
  process.exit(0);
}
problems.forEach((p) => console.log(p));
console.log(`${problems.length} vấn đề cú pháp từ vựng`);
process.exit(1);
