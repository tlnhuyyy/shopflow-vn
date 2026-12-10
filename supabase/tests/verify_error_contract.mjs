// Đối chiếu mã lỗi checkout giữa migration SQL, Edge Function và câu tiếng Việt trong app.
// Kiểm cả mã HTTP và danh sách mã bắt buộc để phát hiện bảng ánh xạ bị thiếu.
// Chạy bằng node supabase/tests/verify_error_contract.mjs.

import { readFileSync, readdirSync } from 'node:fs';
import { join } from 'node:path';

const MIG = 'supabase/migrations';
const EDGE = 'supabase/functions';
const UI = 'lib/utils/http/payments/payment_gateway.dart';

const read = (p) => readFileSync(p, 'utf8');
const sqlFiles = readdirSync(MIG).filter((f) => f.endsWith('.sql')).sort();

// Chỉ đọc mã SQL thuộc các hàm trên đường checkout.
const CHECKOUT_FUNCS = new Set(['prepare_checkout', 'place_order']);
const ATTEMPT_FUNCS = new Set(['create_payment_attempt']);

// Nhận cả ba cách ném lỗi của PostgreSQL và mã có chữ số.
const RAISE_FORMS = [
  /raise\s+exception\s+'([A-Z0-9_]+)'/gi,                         // raise exception 'X'
  /raise\s+exception\s+using\s+message\s*=\s*'([A-Z0-9_]+)'/gi,   // ... USING MESSAGE = 'X'
  /raise\s+exception\s+'([A-Z0-9_]+)'\s*,/gi,                      // raise exception 'X', arg
];

function raisesByFunction() {
  const out = new Map(); // tên hàm -> Set(mã)
  let seenRaise = 0;
  for (const f of sqlFiles) {
    const lines = read(join(MIG, f)).split(/\r?\n/);
    let current = null;
    lines.forEach((line) => {
      const def = line.match(/^create\s+(?:or\s+replace\s+)?function\s+(?:public\.)?([a-z_]+)/i);
      if (def) current = def[1];
      // Khối DO chạy MỘT lần lúc áp migration (tự kiểm sau khi tạo hàm). Lỗi ném ở
      // đó không bao giờ tới app, nên không được gán cho hàm đứng ngay trước nó.
      if (/^\s*do\s+(\$[a-z_]*\$|language)/i.test(line)) current = null;
      for (const rx of RAISE_FORMS) {
        for (const m of line.matchAll(rx)) {
          seenRaise++;
          if (!current) continue;
          // Mẫu có '%' (vd INVALID_TRANSITION_%_TO_%) là chuỗi định dạng, không phải mã
          // cố định -> UI không thể có câu khớp từng chữ, bỏ qua một cách tường minh.
          if (m[1].includes('%')) continue;
          if (!out.has(current)) out.set(current, new Set());
          out.get(current).add(m[1]);
        }
      }
    });
  }
  return { byFunc: out, seenRaise };
}

// Đọc mã lỗi và mã HTTP trong bảng ánh xạ của Edge Function.
function edgeMap(name) {
  const parse = (src) => {
    const at = src.indexOf(`${name} = new Map(`);
    if (at < 0) return null;
    const body = src.slice(at, src.indexOf('])', at));
    const m = new Map();
    for (const p of body.matchAll(/\["([A-Z0-9_]+)",\s*(\d{3})\]/g)) m.set(p[1], Number(p[2]));
    // Khoá có mặt nhưng không đọc được số -> coi là lệch, không im lặng.
    const keys = [...body.matchAll(/\["([A-Z0-9_]+)",/g)].map((x) => x[1]);
    for (const k of keys) if (!m.has(k)) m.set(k, null);
    return m;
  };
  for (const dir of readdirSync(EDGE)) {
    let src;
    try { src = read(join(EDGE, dir, 'index.ts')); } catch { continue; }
    const r = parse(src);
    if (r) return r;
  }
  for (const f of readdirSync(join(EDGE, '_shared'))) {
    const r = parse(read(join(EDGE, '_shared', f)));
    if (r) return r;
  }
  return null;
}

// Mã HTTP theo RFC 9110. Dùng 409 cho xung đột trạng thái, 422 cho lỗi
// nghiệp vụ, 401 khi chưa đăng nhập và 404 khi không tìm thấy.
const EXPECTED_STATUS = new Map([
  ['UNAUTHENTICATED', 401],
  ['ADDRESS_NOT_FOUND', 404],
  ['CART_EMPTY', 409],
  ['COUPON_SAME_TYPE', 422],
  ['CART_ITEMS_UNAVAILABLE', 409],
  ['CART_STOCK_UNAVAILABLE', 409],
  ['ORDER_ALREADY_PAID', 409],
  ['ORDER_CANCELLED', 409],
  ['PAYMENT_WINDOW_CLOSED', 409],
  ['PAYMENT_UNDER_RECONCILIATION', 409],
  ['VNPAY_AMOUNT_OUT_OF_RANGE', 422],
  ['SHIPPING_ADDRESS_INVALID', 422],
  ['SHIPPING_FEE_UNAVAILABLE', 422],
  ['COUPON_INVALID', 422],
  ['VARIATION_REQUIRED', 422],
  ['ORDER_TOTAL_TOO_LARGE', 422],
  ['VNPAY_ZERO_AMOUNT', 422],
  ['NOT_A_VNPAY_ORDER', 422],
]);

// Tính cả mã được so sánh trực tiếp trong điều kiện xử lý lỗi.
// Chỉ quét các tệp thuộc đường gọi tương ứng và bỏ chú thích trước khi quét.
function explicitlyHandled(files) {
  const found = new Set();
  const strip = (src) => src.replace(/\/\*[\s\S]*?\*\//g, '').replace(/^[ \t]*\/\/.*$/gm, '');
  for (const p of files) {
    let src;
    try { src = strip(read(p)); } catch { continue; }
    for (const m of src.matchAll(/message\s*===\s*["']([A-Z0-9_]+)["']/g)) found.add(m[1]);
    for (const m of src.matchAll(/["']([A-Z0-9_]+)["']\s*===\s*message/g)) found.add(m[1]);
    for (const m of src.matchAll(/case\s+["']([A-Z0-9_]+)["']\s*:/g)) found.add(m[1]);
    for (const m of src.matchAll(/message\.startsWith\(\s*["']([A-Z0-9_]+)/g)) found.add(m[1]);
  }
  return found;
}

// ---- Tầng 3: những mã UI có câu tiếng Việt ----------------------------------
function uiKeys() {
  const src = read(UI);
  return new Set([...src.matchAll(/'([A-Z0-9_]{4,})'\s*=>/g)].map((m) => m[1]));
}

// ---- Đối chiếu ---------------------------------------------------------------
const { byFunc: raises, seenRaise } = raisesByFunction();
const ui = uiKeys();
const problems = [];

function collect(funcs) {
  const s = new Set();
  for (const fn of funcs) for (const c of raises.get(fn) ?? []) s.add(c);
  return s;
}

const checks = [
  {
    label: 'create-payment (place_order/prepare_checkout)',
    sql: collect(CHECKOUT_FUNCS),
    map: edgeMap('placeOrderStatuses'),
    scope: [join(EDGE, 'create-payment', 'index.ts'), join(EDGE, '_shared', 'payment-start.ts')],
    floor: 8,
    // Kiểm từng mã bắt buộc vì tổng số mã có thể vẫn đạt ngưỡng nếu mất một nhánh.
    required: ['CART_EMPTY', 'CART_ITEMS_UNAVAILABLE', 'CART_STOCK_UNAVAILABLE',
      'VNPAY_AMOUNT_OUT_OF_RANGE', 'SHIPPING_ADDRESS_INVALID', 'COUPON_INVALID'],
  },
  {
    label: 'retry/attempt (create_payment_attempt)',
    sql: collect(ATTEMPT_FUNCS),
    map: edgeMap('attemptStatuses'),
    scope: [join(EDGE, '_shared', 'payment-start.ts'), join(EDGE, 'retry-payment', 'index.ts')],
    floor: 5,
    required: ['ORDER_NOT_FOUND', 'NOT_A_VNPAY_ORDER', 'ORDER_ALREADY_PAID',
      'ORDER_CANCELLED', 'VNPAY_ZERO_AMOUNT', 'PAYMENT_WINDOW_CLOSED'],
  },
];

for (const { label, sql, map, scope, floor, required } of checks) {
  if (!map) { problems.push(`${label}: KHÔNG tìm thấy bảng ánh xạ trong Edge Function`); continue; }
  const handled = explicitlyHandled(scope);

  // Số mã tối thiểu cho mỗi đường gọi.
  if (sql.size < floor) {
    problems.push(`${label}: chỉ nhận ra ${sql.size} mã SQL (sàn ${floor}) — nghi regex sai hoặc hàm bị đổi tên, KHÔNG phải code sạch`);
  }
  for (const code of required) {
    if (!sql.has(code)) {
      problems.push(`${label}: KHÔNG còn thấy SQL ném '${code}' — hàm đã mất câu kiểm này, hoặc regex không đọc được nó`);
    }
  }

  for (const code of [...sql].sort()) {
    if (!map.has(code) && !handled.has(code)) {
      problems.push(`${label}: SQL ném '${code}' nhưng Edge không ánh xạ và cũng không so sánh tường minh -> sẽ thành 502 chung`);
    }
    if (!ui.has(code)) problems.push(`${label}: SQL ném '${code}' nhưng UI không có câu tiếng Việt`);
  }
  for (const [code, status] of [...map].sort()) {
    // Mã Edge tự sinh (UNAUTHENTICATED...) không nhất thiết do SQL ném; chỉ cần UI biết.
    if (!ui.has(code)) problems.push(`${label}: Edge ánh xạ '${code}' nhưng UI không có câu tiếng Việt`);
    if (status === null) problems.push(`${label}: '${code}' có trong bảng nhưng không đọc được mã HTTP`);
    const want = EXPECTED_STATUS.get(code);
    if (want !== undefined && status !== null && status !== want) {
      problems.push(`${label}: '${code}' ánh xạ HTTP ${status} nhưng hợp đồng ghim ${want}`);
    }
    if (want === undefined) {
      problems.push(`${label}: '${code}' chưa có trong EXPECTED_STATUS — thêm mã HTTP mong đợi vào bộ kiểm`);
    }
  }
}

// Báo lỗi nếu số mã toàn cục quá thấp, có thể do sai regex hoặc đường dẫn.
if (seenRaise < 20) problems.push(`Chỉ thấy ${seenRaise} câu ném lỗi trong toàn bộ migration (sàn 20) — nghi regex/đường dẫn sai`);
if (ui.size < 15) problems.push(`Chỉ thấy ${ui.size} mã có câu tiếng Việt trong ${UI} (sàn 15) — nghi regex sai`);

const totalSql = [...new Set([...collect(CHECKOUT_FUNCS), ...collect(ATTEMPT_FUNCS)])].length;
console.log(`Mã SQL trên đường checkout: ${totalSql} · câu ném lỗi quét được: ${seenRaise} · mã UI có câu tiếng Việt: ${ui.size}`);
if (problems.length === 0) {
  console.log('0 lệch hợp đồng mã lỗi');
  process.exit(0);
}
problems.forEach((p) => console.log(p));
console.log(`${problems.length} lệch hợp đồng mã lỗi`);
process.exit(1);
