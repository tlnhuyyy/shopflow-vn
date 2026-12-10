begin;

-- Same policy as claim_reconciliations, scoped to an already authenticated owner.
-- No client-supplied assertion of "cancelled"/"bad signature" can unlock money.
create or replace function public.claim_order_reconciliation(p_order_id bigint)
returns table (txn_ref text, reason text, order_code text, amount_vnd bigint,
               vnp_transaction_no text, transaction_date timestamptz, query_attempts integer)
language sql security definer set search_path = pg_catalog, public, pg_temp as $$
  with picked as (
    update public.payment_reconciliations r
       set query_attempts = r.query_attempts + 1, last_query_at = now()
     where r.id in (
       select r2.id from public.payment_reconciliations r2
       join public.payments p2 on p2.txn_ref = r2.txn_ref
        where p2.order_id = p_order_id and r2.resolved_at is null
          and r2.query_attempts < 20
          and (r2.last_query_at is null or r2.last_query_at < now() - interval '5 minutes')
        order by r2.created_at limit 1 for update of r2 skip locked)
    returning r.txn_ref, r.reason, r.query_attempts)
  select picked.txn_ref, picked.reason, o.order_code, p.amount_vnd,
         p.vnp_transaction_no, p.created_at, picked.query_attempts
    from picked join public.payments p on p.txn_ref = picked.txn_ref
    join public.orders o on o.id = p.order_id;
$$;
revoke all on function public.claim_order_reconciliation(bigint) from public, anon, authenticated;
grant execute on function public.claim_order_reconciliation(bigint) to service_role;
commit;
