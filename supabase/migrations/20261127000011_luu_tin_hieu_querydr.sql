begin;

alter table public.payments add column if not exists gateway_risk_seen_at timestamptz;

-- Preserve evidence across later IPN/QUERYDR writes, including stale replies.
update public.payments p set gateway_risk_seen_at = now()
 where gateway_risk_seen_at is null and
   (p.transaction_status in ('01', '04') or exists (
     select 1 from public.payment_reconciliations r where r.txn_ref = p.txn_ref
       and (r.transaction_status in ('01', '04') or r.reason in ('gateway_pending', 'reversed'))));

create or replace function public.preserve_gateway_risk()
returns trigger language plpgsql set search_path = pg_catalog, public, pg_temp as $$
begin
  if TG_OP = 'UPDATE' and old.gateway_risk_seen_at is not null then
    new.gateway_risk_seen_at := old.gateway_risk_seen_at;
  elsif new.transaction_status in ('01', '04') then
    new.gateway_risk_seen_at := coalesce(new.gateway_risk_seen_at, clock_timestamp());
  end if;
  return new;
end $$;
drop trigger if exists payments_preserve_gateway_risk on public.payments;
create trigger payments_preserve_gateway_risk before insert or update on public.payments
 for each row execute function public.preserve_gateway_risk();

-- Service-only: the Edge caller must verify signature, terminal and txn_ref first.
create or replace function public.record_querydr_pending(p_txn_ref text, p_raw jsonb)
returns boolean language plpgsql security definer set search_path = pg_catalog, public, pg_temp as $$
declare v_order_id bigint;
begin
  if p_raw->>'vnp_ResponseCode' is distinct from '00' or
     p_raw->>'vnp_TransactionStatus' is distinct from '01' then return false; end if;
  select order_id into v_order_id from public.payments where txn_ref = p_txn_ref;
  if not found then return false; end if;
  -- Same order -> payment -> queue lock order as confirm_payment.
  perform 1 from public.orders where id = v_order_id for update;
  -- Even if a final callback raced us, retain the observation without downgrading it.
  update public.payments set gateway_risk_seen_at = coalesce(gateway_risk_seen_at, now()),
    transaction_status = case when status = 'pending' then '01' else transaction_status end,
    response_code = case when status = 'pending' then '00' else response_code end,
    raw_response = case when status = 'pending' then p_raw else raw_response end,
    querydr_not_found_at = null
   where payments.txn_ref = p_txn_ref;
  update public.payment_reconciliations set transaction_status = '01',
    response_code = '00', raw_response = p_raw
   where txn_ref = p_txn_ref and resolved_at is null;
  return true;
end $$;

create or replace function public.mark_querydr_not_found(p_txn_ref text)
returns boolean language plpgsql security definer set search_path = pg_catalog, public, pg_temp as $$
declare v_reason text; v_pay public.payments; v_order_id bigint;
begin
  select order_id into v_order_id from public.payments where txn_ref = p_txn_ref;
  if not found then return false; end if;
  perform 1 from public.orders where id = v_order_id for update;
  select * into v_pay from public.payments where txn_ref = p_txn_ref for update;
  select r.reason into v_reason from public.payment_reconciliations r
   where r.txn_ref = p_txn_ref and r.resolved_at is null for update;
  if not found then return false; end if;
  if v_reason not in ('ipn_failed', 'retry_requested') then return false; end if;
  if v_pay.gateway_risk_seen_at is not null or v_pay.transaction_status in ('01', '04')
     or v_pay.status <> 'pending' then return false; end if;
  update public.payments set querydr_not_found_at = now() where payments.txn_ref = p_txn_ref;
  update public.payment_reconciliations set resolved_at = now(), resolution = 'khong_tim_thay_giao_dich'
   where txn_ref = p_txn_ref and resolved_at is null;
  return true;
end $$;

revoke all on function public.preserve_gateway_risk() from public, anon, authenticated;
revoke all on function public.record_querydr_pending(text, jsonb) from public, anon, authenticated;
revoke all on function public.mark_querydr_not_found(text) from public, anon, authenticated;
grant execute on function public.record_querydr_pending(text, jsonb) to service_role;
grant execute on function public.mark_querydr_not_found(text) to service_role;
commit;
