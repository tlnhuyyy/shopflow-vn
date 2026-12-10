// PostgreSQL behavior tests. pg_cron is a catalog stub: this does NOT test scheduling.
import assert from 'node:assert/strict';
import { PGlite } from '@electric-sql/pglite';
import { pg_trgm } from '@electric-sql/pglite/contrib/pg_trgm';
import { NEN, UNACCENT, thayThe } from './nen.mjs';
import { readFileSync, readdirSync } from 'node:fs';
const db = await PGlite.create({ extensions: { pg_trgm } });
await db.exec(NEN);
await db.exec(UNACCENT);
const dir = new URL('../../migrations/', import.meta.url);
const files = readdirSync(dir).filter(f => f.endsWith('.sql') && (f < '20261126000007' || f.startsWith('202611270000'))).sort();
for (const f of files) {
  const source = readFileSync(new URL(f, dir), 'utf8');
  const sql = thayThe(source, f).sql;
  await db.exec(/^\s*begin;/i.test(sql) ? sql : `begin;\n${sql}\ncommit;`);
}
const uid = '11111111-1111-1111-1111-111111111111';
await db.query(`insert into auth.users(id,email) values($1,'test@example.test')`, [uid]);
await db.query(`insert into public.orders(order_code,user_id,method,subtotal_vnd,total_vnd,shipping_address,expires_at)
  values('DH123',$1,'vnpay',5000,5000,'{}',now()+interval '30 minutes')`, [uid]);
const attempt = (await db.query('select * from public.create_payment_attempt(1)')).rows[0];
const ref = attempt.txn_ref;
await db.query(`select public.enqueue_retry_for_order(1)`);
// A valid, signed 01 observation must survive later writes and a subsequent 91.
await db.query(`select public.record_querydr_pending($1,$2)`, [ref, {vnp_ResponseCode:'00',vnp_TransactionStatus:'01'}]);
assert.equal((await db.query(`select transaction_status from public.payments where txn_ref=$1`,[ref])).rows[0].transaction_status,'01');
await db.query(`update public.payments set transaction_status='02' where txn_ref=$1`,[ref]);
assert.equal((await db.query(`select public.mark_querydr_not_found($1) as ok`,[ref])).rows[0].ok,false);
console.log('PASS: QUERYDR 01 is sticky; later 91 cannot unlock');
// A separate abandoned attempt can be claimed once, never across orders or within 5 minutes.
await db.query(`insert into public.orders(order_code,user_id,method,subtotal_vnd,total_vnd,shipping_address,expires_at)
  values('DH124',$1,'vnpay',5000,5000,'{}',now()+interval '30 minutes')`, [uid]);
const second = (await db.query('select * from public.create_payment_attempt(2)')).rows[0];
await db.query('select public.enqueue_retry_for_order(2)');
assert.equal((await db.query('select * from public.claim_order_reconciliation(2)')).rows.length,1);
assert.equal((await db.query('select * from public.claim_order_reconciliation(2)')).rows.length,0);
assert.equal((await db.query('select public.mark_querydr_not_found($1) as ok',[second.txn_ref])).rows[0].ok,true);
await db.query('select * from public.create_payment_attempt(2)');
assert.equal((await db.query('select querydr_not_found_at from public.payments where txn_ref=$1',[second.txn_ref])).rows[0].querydr_not_found_at,null);
await db.exec('set role authenticated');
await assert.rejects(db.query('select * from public.claim_order_reconciliation(1)'), /permission denied/);
await db.exec('reset role');
console.log('PASS: scoped claim, cooldown, unlock and service-only permission');
await db.query(`update public.orders set expires_at=now()-interval '1 minute' where id=2`);
assert.equal(Number((await db.query('select public.cancel_expired_orders() as n')).rows[0].n),1);
assert.equal(Number((await db.query('select public.cancel_expired_orders() as n')).rows[0].n),0);
console.log('PASS: expiration cancels once');
for (const f of files.filter(f => f.startsWith('202611270000'))) {
  await db.exec(thayThe(readFileSync(new URL(f,dir),'utf8'),f).sql);
}
assert.equal((await db.query(`select * from cron.job where jobname='huy_don_het_han' and schedule='* * * * *'`)).rows.length,1);
console.log('PASS: new migrations replay; cron job is unique (catalog stub only)');
await db.close();
