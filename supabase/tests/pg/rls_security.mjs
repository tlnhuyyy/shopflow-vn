/* Run: node supabase/tests/pg/rls_security.mjs [repo]
 * Uses ALL migrations, including demo seed, and actual PostgreSQL roles/policies.
 * JWT verification, PostgREST, GoTrue, Storage HTTP and concurrent sessions are
 * not simulated. auth/storage/unaccent and pg_cron use the shared runner stubs.
 * Writes run in rollback-only transactions so a failed assertion cannot erase
 * the victim fixture and make later checks pass vacuously.
 */
import assert from 'node:assert/strict';
import { fileURLToPath } from 'node:url';
import { dungDbDaMigrate } from './nen.mjs';

const repo = process.argv[2] ?? fileURLToPath(new URL('../../../', import.meta.url));
const A = 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa';
const B = 'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb';
const { db, soMigration } = await dungDbDaMigrate(repo);
let passed = 0;
let failed = 0;
async function check(name, body) {
  try {
    await body();
    passed += 1;
    console.log(`PASS: ${name}`);
  } catch (error) {
    failed += 1;
    console.error(`FAIL: ${name}\n  ${error.message} (SQLSTATE ${error.code ?? '-'})`);
  }
}

// Every role switch also clears the OTHER claim source to prevent identity leaks.
async function asRole(role, uid, body, { legacy = false, policyOnly = '' } = {}) {
  assert.ok(['anon', 'authenticated', 'service_role'].includes(role));
  await db.exec('begin');
  try {
    // These optional grants test RLS separately from table ACLs. They are NEVER
    // committed, and the primary tests below use unchanged migration privileges.
    if (policyOnly) await db.exec(policyOnly);
    await db.exec(`set local role ${role}`);
    await db.query("select set_config('request.jwt.claim.sub', $1, true)", [legacy ? uid ?? '' : '']);
    await db.query("select set_config('request.jwt.claims', $1, true)",
      [JSON.stringify(uid && !legacy ? { sub: uid, role } : { role })]);
    return await body();
  } finally {
    await db.exec('rollback');
  }
}

const privateTables = ['orders', 'order_items', 'payments', 'cart_items', 'addresses'];
// All IDs are outside the positive demo catalog namespace.
await db.exec(`
  insert into auth.users(id,email) values
    ('${A}','rls-a@example.test'), ('${B}','rls-b@example.test');
  insert into public.categories(id,name) values(-910001,'RLS category');
  insert into public.products(id,sku,title,price_vnd,stock,category_id) values
    (-910001,'RLS-ACTIVE','RLS active',5000,10,-910001),
    (-910002,'RLS-HIDDEN','RLS hidden',5000,10,-910001);
  update public.products set is_active=false where id=-910002;
  insert into public.banners(id,image_url,is_active) values
    (-910001,'https://example.test/active.png',true),
    (-910002,'https://example.test/hidden.png',false);
`);
for (const [uid, id] of [[A, -910001], [B, -910002]]) {
  await db.query(`insert into public.orders
    (id,order_code,user_id,method,subtotal_vnd,total_vnd,shipping_address)
    values($1,$2,$3,'vnpay',5000,5000,'{}')`, [id, `RLS-${id}`, uid]);
  await db.query(`insert into public.order_items
    (id,order_id,product_id,product_name,unit_price_vnd,quantity,line_total_vnd)
    values($1,$1,-910001,'RLS item',5000,1,5000)`, [id]);
  await db.query(`insert into public.payments(id,order_id,gateway,txn_ref,amount_vnd)
    values($1,$1,'vnpay',$2,5000)`, [id, `VP${-id}`]);
  await db.query(`insert into public.cart_items(id,user_id,product_id,quantity)
    values($1,$2,-910001,1)`, [id, uid]);
  await db.query(`insert into public.addresses
    (id,user_id,receiver_name,phone,province_code,province_name,district_code,
     district_name,ward_code,ward_name,street)
    values($1,$2,'RLS receiver','0900000001','79','Province','001','District','00001','Ward','RLS street')`,
    [id, uid]);
}
const victimSnapshots = Object.fromEntries(await Promise.all(privateTables.map(async (table) =>
  [table, (await db.query(`select * from public.${table} where id=-910002`)).rows])));

try {
  console.log(`RLS: ${soMigration} migrations; PostgreSQL roles + real policies`);
  // A runner regression to NULL identity would invalidate every isolation test.
  await check('claims-only auth.uid() resolves sub', () => asRole('authenticated', A, async () => {
    assert.equal((await db.query('select auth.uid()::text as uid')).rows[0].uid, A);
  }));
  await check('legacy auth.uid() resolves sub', () => asRole('authenticated', A, async () => {
    assert.equal((await db.query('select auth.uid()::text as uid')).rows[0].uid, A);
  }, { legacy: true }));
  await check('legacy sub takes precedence over JSON sub', () => asRole('authenticated', A, async () => {
    await db.query("select set_config('request.jwt.claim.sub', $1, true)", [B]);
    assert.equal((await db.query('select auth.uid()::text as uid')).rows[0].uid, B);
  }));
  await check('anon has NULL auth.uid()', () => asRole('anon', null, async () => {
    assert.equal((await db.query('select auth.uid() as uid')).rows[0].uid, null);
  }));
  await check('storage.foldername removes filename, including root files', async () => {
    const { rows: [row] } = await db.query(`select storage.foldername($1) as nested,
      storage.foldername($2) as root, storage.foldername('a/b/photo.png') as deep`, [`${A}/photo.png`, A]);
    assert.deepEqual(row, { nested: [A], root: [], deep: ['a', 'b'] });
  });

  for (const [label, uid, ownId] of [['A', A, -910001], ['B', B, -910002]]) {
    await check(`${label} is a non-admin, non-owner role without BYPASSRLS`, () => asRole('authenticated', uid, async () => {
      const { rows: [row] } = await db.query(`select current_user as role, r.rolsuper, r.rolbypassrls,
        public.is_admin() as admin from pg_roles r where r.rolname=current_user`);
      assert.deepEqual(row, { role: 'authenticated', rolsuper: false, rolbypassrls: false, admin: false });
      const { rows } = await db.query(`select c.relname from pg_class c join pg_namespace n on n.oid=c.relnamespace
        where n.nspname='public' and c.relname=any($1::text[])
          and (not c.relrowsecurity or pg_get_userbyid(c.relowner)=current_user)`, [privateTables]);
      assert.deepEqual(rows, []);
    }));
    for (const table of privateTables) {
      await check(`${label} reads own ${table}`, () => asRole('authenticated', uid, async () => {
        // No WHERE user_id: PostgreSQL must apply the real policy to all rows.
        const { rows } = await db.query(`select id::text as id from public.${table} order by id`);
        assert.deepEqual(rows, [{ id: String(ownId) }]);
      }));
      await check(`${label} cannot read the other customer's ${table}`, () => asRole('authenticated', uid, async () => {
        const otherId = label === 'A' ? -910002 : -910001;
        assert.deepEqual((await db.query(`select * from public.${table} where id=$1`, [otherId])).rows, []);
      }));
    }
  }

  const changes = { orders: "note='intrusion'", order_items: "product_name='intrusion'",
    payments: "bank_code='intrusion'", cart_items: 'quantity=2', addresses: "street='intrusion'" };
  for (const table of privateTables) {
    for (const operation of ['update', 'delete']) {
      const sql = operation === 'update'
        ? `update public.${table} set ${changes[table]} where id=-910002 returning id`
        : `delete from public.${table} where id=-910002 returning id`;
      await check(`A cannot ${operation} B's ${table} (deployed ACL + RLS)`, () => asRole('authenticated', A, async () => {
        if (['orders', 'order_items', 'payments'].includes(table)) {
          // Actual migrations deny these writes at table ACL, before RLS.
          await assert.rejects(db.query(sql), { code: '42501', message: `permission denied for table ${table}` });
        } else {
          assert.equal((await db.query(sql)).rows.length, 0);
        }
      }));
      if (['orders', 'order_items', 'payments'].includes(table)) {
        await check(`RLS itself blocks A ${operation} B's ${table} with temporary table privilege`,
          () => asRole('authenticated', A, async () => {
            assert.equal((await db.query(sql)).rows.length, 0);
          }, { policyOnly: `grant ${operation} on public.${table} to authenticated` }));
      }
    }
  }
  for (const [table, change] of [['cart_items', 'quantity=2'], ['addresses', "street='own update'"]]) {
    await check(`A can update own ${table} (positive write control)`, () => asRole('authenticated', A, async () => {
      assert.deepEqual((await db.query(`update public.${table} set ${change} where id=-910001 returning id::text`)).rows,
        [{ id: '-910001' }]);
    }));
  }
  await check('anon cannot SELECT orders (deployed ACL)', () => asRole('anon', null, async () => {
    await assert.rejects(db.query('select * from public.orders'),
      { code: '42501', message: 'permission denied for table orders' });
  }));
  await check('anon sees zero orders even with temporary SELECT privilege (RLS)', () => asRole('anon', null, async () => {
    assert.deepEqual((await db.query('select * from public.orders')).rows, []);
  }, { policyOnly: 'grant select on public.orders to anon' }));
  for (const table of ['products', 'categories', 'banners']) {
    await check(`anon reads public ${table}`, () => asRole('anon', null, async () => {
      assert.deepEqual((await db.query(`select id::text from public.${table} where id=-910001`)).rows, [{ id: '-910001' }]);
    }));
  }
  for (const table of ['products', 'banners']) {
    await check(`anon cannot read inactive ${table}`, () => asRole('anon', null, async () => {
      assert.deepEqual((await db.query(`select id from public.${table} where id=-910002`)).rows, []);
    }));
  }
  // Explicit list from 0011/0012; absence of a function (42883) must NOT pass.
  const revoked = [
    ['preserve_gateway_risk', 'select public.preserve_gateway_risk()'],
    ['record_querydr_pending', "select public.record_querydr_pending('VP910002','{}'::jsonb)"],
    ['mark_querydr_not_found', "select public.mark_querydr_not_found('VP910002')"],
    ['claim_order_reconciliation', 'select * from public.claim_order_reconciliation(-910002)'],
  ];
  for (const role of ['anon', 'authenticated']) {
    for (const [name, sql] of revoked) {
      await check(`${role} cannot execute ${name} (0011/0012)`, () => asRole(role, role === 'anon' ? null : A, async () => {
        await assert.rejects(db.query(sql), { code: '42501', message: `permission denied for function ${name}` });
      }));
    }
  }
  for (const [, sql] of revoked.slice(1)) {
    await check(`service_role positive RPC control: ${sql}`, () => asRole('service_role', null, () => db.query(sql)));
  }
  // Verify every rollback preserved B's rows and field values after attack attempts.
  for (const table of privateTables) {
    await check(`B's ${table} survives unchanged`, async () => {
      const { rows } = await db.query(`select * from public.${table} where id=-910002`);
      assert.deepEqual(rows, victimSnapshots[table]);
    });
  }
} finally {
  await db.close();
}
console.log(`RLS SUMMARY: ${passed} passed; ${failed} failed`);
console.log('LIMITS: local claims/stub auth+storage; no JWT/HTTP/GoTrue, real Storage, cron scheduler, VNPay or concurrency; fresh PGlite DB only.');
process.exitCode = failed ? 1 : 0;
