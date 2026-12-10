-- Mở khóa thanh toán dựa vào tín hiệu lưu trên lần thử.
-- IPN đến sau có thể cập nhật payments trong khi lý do hàng đợi vẫn là retry_requested.

set local search_path = pg_catalog, public, pg_temp;

-- Kiểm tra bảng payments trước khi xử lý mã 91.
create or replace function public.mark_querydr_not_found(p_txn_ref text)
returns boolean language plpgsql security definer set search_path = pg_catalog, public, pg_temp as $$
declare v_reason text; v_status text; v_txn_status text;
begin
  select r.reason into v_reason from public.payment_reconciliations r
   where r.txn_ref = p_txn_ref and r.resolved_at is null for update;
  if not found then return false; end if;
  if v_reason not in ('ipn_failed', 'retry_requested') then return false; end if;

  -- enqueue_reconciliation giữ dòng đã có, nên lý do hàng đợi có thể cũ hơn lần thử.
  select p.status, p.transaction_status into v_status, v_txn_status
    from public.payments p where p.txn_ref = p_txn_ref for update;
  if not found then return false; end if;
  -- '01' = chưa hoàn tất, '04' = đã đảo (ngân hàng đã trừ tiền). Cả hai đều là
  -- tín hiệu thật từ VNPay. Mã 91 không được phép xóa chúng.
  if v_txn_status in ('01', '04') then return false; end if;
  if v_status <> 'pending' then return false; end if;

  update public.payments set querydr_not_found_at = now()
   where payments.txn_ref = p_txn_ref and payments.status = 'pending';
  update public.payment_reconciliations
     set resolved_at = now(), resolution = 'khong_tim_thay_giao_dich'
   where txn_ref = p_txn_ref and resolved_at is null;
  return true;
end $$;

-- Không xếp lại việc vừa được mở khóa bằng mã 91. Dấu mở khóa chỉ được xóa khi cấp URL mới.
create or replace function public.sweep_stale_payments(
  p_older_than interval default interval '30 minutes',
  p_limit      integer  default 100
) returns integer language plpgsql security definer set search_path = pg_catalog, public, pg_temp as $$
declare v_count integer := 0; v_row record;
begin
  for v_row in
    select p.txn_ref from public.payments p
     where p.status = 'pending'
       and p.gateway = 'vnpay'
       and p.created_at < now() - p_older_than
       and p.querydr_not_found_at is null
       and not exists (select 1 from public.payment_reconciliations r
                        where r.txn_ref = p.txn_ref and r.resolved_at is null)
     order by p.created_at
     limit greatest(1, least(coalesce(p_limit, 100), 500))
  loop
    if public.enqueue_reconciliation(v_row.txn_ref, 'ipn_failed') = 'queued' then
      v_count := v_count + 1;
    end if;
  end loop;
  return v_count;
end $$;

-- Giao dịch xếp lại có thể đến sau lúc mở khóa, nên kiểm tra querydr_not_found_at.
-- Chỉ mục duy nhất bảo đảm mỗi đơn có nhiều nhất một lần thử pending.
create or replace function public.enqueue_retry_for_order(p_order_id bigint)
returns text language plpgsql security definer set search_path = pg_catalog, public, pg_temp as $$
declare v_ref text; v_not_found timestamptz;
begin
  select p.txn_ref, p.querydr_not_found_at into v_ref, v_not_found
    from public.payments p
   where p.order_id = p_order_id and p.status = 'pending';
  if not found then return 'no_pending_attempt'; end if;
  if v_not_found is not null then return 'already_unlocked'; end if;
  return public.enqueue_reconciliation(v_ref, 'retry_requested');
end $$;

-- ---------------------------------------------------------------------
-- 4. Quyền. `create or replace` giữ nguyên GRANT, nhưng ghi lại cho rõ ràng:
-- ba hàm này đều là việc của hệ thống, không phải của khách.
-- ---------------------------------------------------------------------
revoke all on function public.mark_querydr_not_found(text)   from public, anon, authenticated;
revoke all on function public.sweep_stale_payments(interval, integer) from public, anon, authenticated;
revoke all on function public.enqueue_retry_for_order(bigint) from public, anon, authenticated;
grant execute on function public.mark_querydr_not_found(text)   to service_role;
grant execute on function public.sweep_stale_payments(interval, integer) to service_role;
grant execute on function public.enqueue_retry_for_order(bigint) to service_role;
