-- Tách xếp việc đối soát khỏi create_payment_attempt vì raise exception hoàn tác
-- mọi dòng vừa ghi. Edge Function gọi enqueue_retry_for_order trong giao dịch khác.

set local search_path = pg_catalog, public, pg_temp;

-- Xếp việc cho lần thử còn treo và trả trạng thái để Edge Function ghi log.
create or replace function public.enqueue_retry_for_order(p_order_id bigint)
returns text language plpgsql security definer set search_path = pg_catalog, public, pg_temp as $$
declare v_ref text;
begin
  select p.txn_ref into v_ref
    from public.payments p
   where p.order_id = p_order_id and p.status = 'pending'
   order by p.created_at desc
   limit 1;

  if not found then return 'no_pending_attempt'; end if;

  -- enqueue_reconciliation đã tự chống trùng: việc đang mở thì trả 'already_queued'.
  return public.enqueue_reconciliation(v_ref, 'retry_requested');
end $$;

-- Thay thân create_payment_attempt, giữ kiểu trả về và các quyền đã cấp.
create or replace function public.create_payment_attempt(p_order_id bigint)
returns table (txn_ref text, amount_vnd bigint, created_at timestamptz)
language plpgsql security definer set search_path = pg_catalog, public, pg_temp as $$
declare v_o public.orders; v_ref text; v_created timestamptz; v_not_found timestamptz;
begin
  select * into v_o from public.orders where id = p_order_id for update;
  if not found then raise exception 'ORDER_NOT_FOUND'; end if;
  if v_o.method <> 'vnpay'            then raise exception 'NOT_A_VNPAY_ORDER'; end if;
  if v_o.payment_status = 'paid'      then raise exception 'ORDER_ALREADY_PAID'; end if;
  if v_o.status = 'cancelled'         then raise exception 'ORDER_CANCELLED'; end if;
  if v_o.total_vnd <= 0               then raise exception 'VNPAY_ZERO_AMOUNT'; end if;

  -- khóa đơn trước lần thử. Tái dùng lần thử pending khi đơn còn hạn.
  if v_o.status <> 'pending_payment' or v_o.expires_at is null
       or v_o.expires_at <= clock_timestamp() then
    raise exception 'PAYMENT_WINDOW_CLOSED';
  end if;
  -- Chặn cấp URL khi đơn vẫn còn việc đối soát đang mở.
  if exists (select 1 from public.payment_reconciliations r
               join public.payments p2 on p2.txn_ref = r.txn_ref
              where p2.order_id = p_order_id and r.resolved_at is null) then
    raise exception 'PAYMENT_UNDER_RECONCILIATION';
  end if;
  -- Giao dịch bị đảo tiếp tục chặn lần thử mới dù việc đối soát đã đóng.
  if exists (select 1 from public.payments p3
              where p3.order_id = p_order_id and p3.status = 'reversed') then
    raise exception 'PAYMENT_UNDER_RECONCILIATION';
  end if;
  -- Chỉ cấp lại URL khi QUERYDR đã mở khóa bằng mã 91. Khi từ chối,
  -- Edge Function xếp việc trong giao dịch riêng để tránh bị hoàn tác.
  select p.txn_ref, p.created_at, p.querydr_not_found_at
    into v_ref, v_created, v_not_found
    from public.payments p
   where p.order_id = p_order_id and p.status = 'pending' for update;
  if found then
    if v_not_found is null then
      raise exception 'PAYMENT_UNDER_RECONCILIATION';
    end if;
    -- Ghi rõ payments.txn_ref vì hàm cũng có tham số đầu ra tên txn_ref.
    update public.payments set querydr_not_found_at = null
     where payments.txn_ref = v_ref;
    return query select v_ref, v_o.total_vnd, v_created;
    return;
  end if;

  v_ref := 'VP' || nextval('public.payment_txn_ref_seq')::text;
  -- Trả created_at để PAY ký vnp_CreateDate bằng đúng thời điểm QUERYDR tra cứu.
  insert into public.payments (order_id, gateway, txn_ref, amount_vnd, status)
    values (p_order_id, 'vnpay', v_ref, v_o.total_vnd, 'pending')
    returning payments.created_at into v_created;

  -- hạn giữ gốc không được gia hạn khi thử thanh toán lại.
  update public.orders
     set expires_at = coalesce(v_o.coupon_hold_until, clock_timestamp() + interval '30 minutes'),
         updated_at = now()
   where id = p_order_id;

  return query select v_ref, v_o.total_vnd, v_created;
end $$;

-- ---------------------------------------------------------------------
-- Chỉ service_role được gọi các hàm này.
-- ---------------------------------------------------------------------
revoke execute on function public.enqueue_retry_for_order(bigint) from public, anon, authenticated, service_role;
grant  execute on function public.enqueue_retry_for_order(bigint) to service_role;

revoke execute on function public.create_payment_attempt(bigint) from public, anon, authenticated, service_role;
grant  execute on function public.create_payment_attempt(bigint) to service_role;
