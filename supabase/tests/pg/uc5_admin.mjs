// Local PostgreSQL/PGlite only. Supabase auth/storage/cron use nen.mjs stubs.
// Synthetic fixtures, no production connection or real payment transaction.
// Run: node supabase/tests/pg/uc5_admin.mjs
import assert from 'node:assert/strict';
import { fileURLToPath } from 'node:url';
import { dungDbDaMigrate } from './nen.mjs';

const repo = fileURLToPath(new URL('../../../', import.meta.url));
const { db, soMigration } = await dungDbDaMigrate(repo);
let checks = 0;
async function check(name, body) {
  await body();
  checks += 1;
  console.log(`PASS: ${name}`);
}
async function asRole(role, uid, body) {
  assert.ok(['anon', 'authenticated', 'service_role'].includes(role));
  await db.exec('begin');
  try {
    await db.exec(`set local role ${role}`);
    await db.query("select set_config('request.jwt.claim.sub', '', true)");
    await db.query("select set_config('request.jwt.claims', $1, true)",
      [JSON.stringify({ role, ...(uid ? { sub: uid } : {}) })]);
    return await body();
  } finally {
    await db.exec('rollback');
  }
}
async function state(id) {
  return (await db.query('select status, payment_status from public.orders where id=$1', [id])).rows[0];
}

try {
  const { rows: [user] } = await db.query(
    "insert into auth.users(email) values('uc5-fixture@example.test') returning id");
  const uid = user.id;
  await check('SQL owner bootstraps first admin by trimmed, case-insensitive email', async () => {
    assert.equal((await db.query(
      "select public.set_profile_role_by_email(' UC5-FIXTURE@example.test ', 'admin') as id")).rows[0].id, uid);
    assert.equal((await db.query('select role from public.profiles where id=$1', [uid])).rows[0].role, 'admin');
  });
  for (const role of ['anon', 'authenticated']) {
    await check(`${role} cannot call role-management RPC (including app admin)`, async () => {
      await assert.rejects(asRole(role, uid, () => db.query(
        "select public.set_profile_role_by_email('uc5-fixture@example.test', 'customer')")),
      { code: '42501' });
    });
  }
  await check('service_role can revoke admin, then grant admin again', () => asRole('service_role', null, async () => {
    await db.query("select public.set_profile_role_by_email('uc5-fixture@example.test', 'customer')");
    // Harness has no Supabase default SELECT grants for service_role.
    // Inspect as owner without changing production ACLs.
    await db.exec('reset role');
    assert.equal((await db.query('select role from public.profiles where id=$1', [uid])).rows[0].role, 'customer');
    await db.exec('set local role service_role');
    await db.query("select public.set_profile_role_by_email('uc5-fixture@example.test', 'admin')");
    await db.exec('reset role');
    assert.equal((await db.query('select role from public.profiles where id=$1', [uid])).rows[0].role, 'admin');
  }));
  for (const [email, role, message] of [
    [null, 'admin', 'EMAIL_REQUIRED'], ['', 'admin', 'EMAIL_REQUIRED'],
    ['uc5-fixture@example.test', null, 'ROLE_REQUIRED'],
    ['missing@example.test', 'admin', 'USER_NOT_FOUND'],
  ]) {
    await check(message, () => assert.rejects(db.query(
      'select public.set_profile_role_by_email($1,$2)', [email, role]), { message }));
  }

  await db.exec(`insert into public.products(id,sku,title,price_vnd,stock)
    values(-950001,'UC5-FIXTURE','UC5 fixture',5000,10)`);
  async function order(code, method, status, paid, allocated) {
    const { rows: [row] } = await db.query(`insert into public.orders
      (order_code,user_id,method,status,payment_status,stock_allocated,subtotal_vnd,total_vnd,shipping_address,expires_at)
      values($1,$2,$3,$4,$5,$6,5000,5000,'{}',now()+interval '1 hour') returning id`,
    [code, uid, method, status, paid, allocated]);
    await db.query(`insert into public.order_items
      (order_id,product_id,product_name,unit_price_vnd,quantity,line_total_vnd)
      values($1,-950001,'UC5 fixture',5000,1,5000)`, [row.id]);
    return row.id;
  }
  const vnpay = await order('UC5-VNPAY', 'vnpay', 'confirmed', 'paid', true);
  const cod = await order('UC5-COD', 'cod', 'pending_payment', 'unpaid', false);
  const missingStock = await order('UC5-STOCK', 'vnpay', 'paid_out_of_stock', 'paid', false);
  const pending = await order('UC5-PENDING', 'vnpay', 'pending_payment', 'unpaid', false);

  for (const [label, id, isCod] of [['VNPay paid', vnpay, false], ['COD', cod, true]]) {
    await check(`${label}: all UI fulfillment stages reach completed; history and payment correct`,
      () => asRole('authenticated', uid, async () => {
        if (isCod) {
          assert.equal((await db.query('select public.confirm_cod_order($1) as result', [id])).rows[0].result, 'ok');
          assert.deepEqual(await state(id), { status: 'confirmed', payment_status: 'unpaid' });
        }
        for (const status of ['packing', 'shipping', 'delivered', 'completed']) {
          await db.query('select public.advance_order_status($1,$2,$3)', [id, status, 'UC5 test']);
          assert.deepEqual(await state(id), {
            status, payment_status: isCod && ['packing', 'shipping'].includes(status) ? 'unpaid' : 'paid',
          });
        }
        const { rows } = await db.query(
          'select to_status,changed_by from public.order_status_history where order_id=$1 order by id', [id]);
        assert.deepEqual(rows.map(r => r.to_status), [...(isCod ? ['confirmed'] : []), 'packing', 'shipping', 'delivered', 'completed']);
        assert.ok(rows.every(r => r.changed_by === uid));
      }));
  }
  await check('customer cannot advance an order', async () => {
    await db.query("select public.set_profile_role_by_email('uc5-fixture@example.test','customer')");
    await assert.rejects(asRole('authenticated', uid, () => db.query(
      "select public.advance_order_status($1,'packing')", [vnpay])), { message: 'FORBIDDEN_ADMIN_ONLY' });
    await db.query("select public.set_profile_role_by_email('uc5-fixture@example.test','admin')");
  });
  await check('skipping confirmed to completed is rejected', () => assert.rejects(
    asRole('authenticated', uid, () => db.query("select public.advance_order_status($1,'completed')", [vnpay])),
    { message: 'INVALID_TRANSITION_confirmed_TO_completed' }));
  for (const [id, status] of [[pending, 'pending_payment'], [vnpay, 'confirmed'], [vnpay, 'packing']]) {
    await check(`${status} -> cancelled works from UI`, () => asRole('authenticated', uid, async () => {
      if (status === 'packing') await db.query("select public.advance_order_status($1,'packing')", [id]);
      await db.query("select public.advance_order_status($1,'cancelled')", [id]);
      assert.equal((await state(id)).status, 'cancelled');
    }));
  }
  for (const action of ['retry_stock', 'request_refund']) {
    await check(`paid_out_of_stock: ${action}`, () => asRole('authenticated', uid, async () => {
      const result = (await db.query('select public.resolve_paid_out_of_stock($1,$2) as result', [missingStock, action])).rows[0].result;
      assert.equal(result, action === 'retry_stock' ? 'ok' : 'refund_pending');
      assert.deepEqual(await state(missingStock), { status: action === 'retry_stock' ? 'confirmed' : 'cancelled', payment_status: 'paid' });
    }));
  }
  console.log(`PASS: ${checks} checks; ${soMigration} migrations; local PGlite only.`);
} catch (error) {
  console.error(`FAIL: ${error.message} (SQLSTATE ${error.code ?? '-'})`);
  process.exitCode = 1;
} finally {
  await db.close();
}
