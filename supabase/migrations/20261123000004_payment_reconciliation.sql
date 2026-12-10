-- Hàng đợi và các hàm đối soát giao dịch VNPay.

-- ---------------------------------------------------------------------
-- 1. Trạng thái mới cho lần thử thanh toán
-- ---------------------------------------------------------------------
-- PostgreSQL 12 trở lên cho phép ALTER TYPE ADD VALUE trong một giao dịch, miễn
-- Là giá trị mới không được dùng trong chính giao dịch đó. Các hàm bên dưới chỉ
-- nhắc tới 'reversed' trong thân plpgsql, nơi literal được phân giải lúc chạy.
alter type public.payment_attempt_status add value if not exists 'reversed';

-- ---------------------------------------------------------------------
-- 2. Cột đánh dấu QUERYDR đã trả "không tìm thấy giao dịch"
-- ---------------------------------------------------------------------
alter table public.payments
  add column if not exists querydr_not_found_at timestamptz;

-- ---------------------------------------------------------------------
-- 3. Hàng đợi đối soát
-- ---------------------------------------------------------------------
create table if not exists public.payment_reconciliations (
  id                 bigserial primary key,
  txn_ref            text not null,
  reason             text not null check (reason in ('gateway_pending', 'reversed', 'ipn_failed', 'retry_requested')),
  response_code      text,
  transaction_status text,
  raw_response       jsonb,
  query_attempts     integer not null default 0 check (query_attempts >= 0),
  last_query_at      timestamptz,
  resolved_at        timestamptz,
  resolution         text,
  created_at         timestamptz not null default now()
);
-- Mỗi txn_ref chỉ có một việc đang mở. Nhờ vậy IPN gọi lại 10 lần vẫn chỉ sinh một dòng.
create unique index if not exists payment_reconciliations_one_open
  on public.payment_reconciliations (txn_ref) where resolved_at is null;
create index if not exists payment_reconciliations_queue
  on public.payment_reconciliations (created_at) where resolved_at is null;

-- Chỉ service_role có quyền bỏ qua RLS để đọc hàng đợi đối soát.
alter table public.payment_reconciliations enable row level security;

-- ---------------------------------------------------------------------
-- 4. Hàm nghiệp vụ
-- ---------------------------------------------------------------------

-- Thêm created_at vào kết quả của create_payment_attempt bằng cách drop rồi tạo lại.
-- Cấp lại quyền EXECUTE sau khi tạo hàm.
drop function if exists public.create_payment_attempt(bigint);

-- ---------------------------------------------------------------------
create or replace function public.enqueue_reconciliation(
  p_txn_ref            text,
  p_reason             text,
  p_response_code      text default null,
  p_transaction_status text default null,
  p_raw                jsonb default null
) returns text language plpgsql security definer set search_path = pg_catalog, public, pg_temp as $$
declare v_id bigint;
begin
  if p_txn_ref is null or p_txn_ref !~ '^VP[0-9]{1,19}$' then return 'invalid_txn_ref'; end if;
  if p_reason not in ('gateway_pending', 'reversed', 'ipn_failed', 'retry_requested') then return 'invalid_reason'; end if;
  insert into public.payment_reconciliations
      (txn_ref, reason, response_code, transaction_status, raw_response)
    values (p_txn_ref, p_reason, p_response_code, p_transaction_status, p_raw)
    on conflict do nothing
    returning id into v_id;
  if v_id is null then return 'already_queued'; end if;
  return 'queued';
end $$;

-- ---------------------------------------------------------------------
create or replace function public.resolve_reconciliation(p_txn_ref text, p_resolution text)
returns boolean language plpgsql security definer set search_path = pg_catalog, public, pg_temp as $$
begin
  update public.payment_reconciliations
     set resolved_at = now(), resolution = p_resolution
   where txn_ref = p_txn_ref and resolved_at is null;
  return found;
end $$;

-- ---------------------------------------------------------------------
create or replace function public.claim_reconciliations(p_limit integer default 20)
returns table (txn_ref text, reason text, order_code text, amount_vnd bigint,
               vnp_transaction_no text, transaction_date timestamptz, query_attempts integer)
language plpgsql security definer set search_path = pg_catalog, public, pg_temp as $$
begin
  return query
  with picked as (
    update public.payment_reconciliations r
       set query_attempts = r.query_attempts + 1, last_query_at = now()
     where r.id in (
       select r2.id from public.payment_reconciliations r2
        where r2.resolved_at is null and r2.query_attempts < 20
          -- QUERYDR trả mã 94 nếu hỏi lại trong vòng 5 phút.
          and (r2.last_query_at is null or r2.last_query_at < now() - interval '5 minutes')
        order by r2.created_at
        limit greatest(1, least(coalesce(p_limit, 20), 100))
        for update skip locked)
    returning r.txn_ref, r.reason, r.created_at, r.query_attempts)
  -- QUERYDR đối chiếu transaction_date với vnp_CreateDate của yêu cầu
  -- thanh toán, nên dùng thời điểm tạo lần thử.
  select picked.txn_ref, picked.reason, o.order_code, p.amount_vnd, p.vnp_transaction_no,
         p.created_at, picked.query_attempts
    from picked
    join public.payments p on p.txn_ref = picked.txn_ref
    join public.orders   o on o.id = p.order_id;
end $$;

-- ---------------------------------------------------------------------
create or replace function public.mark_querydr_not_found(p_txn_ref text)
returns boolean language plpgsql security definer set search_path = pg_catalog, public, pg_temp as $$
declare v_reason text;
begin
  select r.reason into v_reason from public.payment_reconciliations r
   where r.txn_ref = p_txn_ref and r.resolved_at is null for update;
  if not found then return false; end if;
  -- Mã 91 chỉ đóng việc đã xếp chủ động và chưa nhận tín hiệu từ VNPay.
  -- Việc đã có IPN 01 hoặc 04 vẫn cần tra soát.
  if v_reason not in ('ipn_failed', 'retry_requested') then return false; end if;

  update public.payments set querydr_not_found_at = now()
   where txn_ref = p_txn_ref and status = 'pending';
  update public.payment_reconciliations
     set resolved_at = now(), resolution = 'khong_tim_thay_giao_dich'
   where txn_ref = p_txn_ref and resolved_at is null;
  return true;
end $$;

-- ---------------------------------------------------------------------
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

-- ---------------------------------------------------------------------
create or replace function public.flag_exhausted_reconciliations(p_max_attempts integer default 20)
returns integer language plpgsql security definer set search_path = pg_catalog, public, pg_temp as $$
declare v_count integer;
begin
  with can_kiem as (
    select distinct p.order_id
      from public.payment_reconciliations r
      join public.payments p on p.txn_ref = r.txn_ref
     where r.resolved_at is null and r.query_attempts >= p_max_attempts)
  update public.orders o
     set requires_manual_review = true,
         manual_review_reason = coalesce(o.manual_review_reason,
           'Đối soát VNPay đã hết lượt hỏi mà chưa có kết luận — cần tra soát thủ công'),
         updated_at = now()
    from can_kiem
   where o.id = can_kiem.order_id and not o.requires_manual_review;
  get diagnostics v_count = row_count;
  return v_count;
end $$;

-- ---------------------------------------------------------------------
create or replace function public.confirm_payment(
  p_txn_ref            text,
  p_amount_vnd         bigint,
  p_vnp_transaction_no text,
  p_response_code      text,
  p_transaction_status text,
  p_bank_code          text,
  p_raw                jsonb
) returns text
language plpgsql security definer set search_path = pg_catalog, public, pg_temp as $$
declare
  v_pay   public.payments;
  v_order public.orders;
  v_order_id bigint;
begin
  if p_amount_vnd is null or p_amount_vnd <= 0 then return 'invalid_amount'; end if;

  -- Tra khóa ngoại trước, khóa đơn rồi đọc lại và khóa lần thử.
  select p.order_id into v_order_id from public.payments p where p.txn_ref = p_txn_ref;
  if not found then return 'unknown_txn_ref'; end if;
  select * into v_order from public.orders where id = v_order_id for update;
  if not found then return 'unknown_txn_ref'; end if;
  select * into v_pay from public.payments
   where txn_ref = p_txn_ref and order_id = v_order_id for update;
  if not found then return 'unknown_txn_ref'; end if;
  if v_pay.status = 'success' then return 'already_processed'; end if;
  -- Kết quả cuối '00' có thể chuyển lần thử 'reversed' sang thành công
  -- nếu ngân hàng hoàn tất giao dịch muộn.

  -- vnp_TransactionStatus '01' là giao dịch chưa hoàn tất. Giữ lần thử
  -- ở trạng thái 'pending' và đưa vào hàng đợi đối soát.
  if p_transaction_status = '01' then
    update public.payments
       set response_code = p_response_code, transaction_status = p_transaction_status,
           raw_response = p_raw
     where id = v_pay.id;
    perform public.enqueue_reconciliation(p_txn_ref, 'gateway_pending',
                                          p_response_code, p_transaction_status, p_raw);
    return 'gateway_pending';
  end if;

  -- vnp_TransactionStatus '04' báo giao dịch bị đảo. Ngân hàng đã trừ tiền
  -- và VNPay chưa xác nhận thành công. Đặt lần thử thành 'reversed', gắn cờ
  -- tra soát trên đơn và đưa giao dịch vào hàng đợi.
  if p_transaction_status = '04' then
    update public.payments
       set status = 'reversed', response_code = p_response_code,
           transaction_status = p_transaction_status, raw_response = p_raw,
           vnp_transaction_no = coalesce(p_vnp_transaction_no, vnp_transaction_no)
     where id = v_pay.id;
    update public.orders
       set requires_manual_review = true,
           manual_review_reason = 'Giao dịch đảo (04) — ngân hàng đã trừ tiền, cần đối soát rồi hoàn tiền',
           updated_at = now()
     where id = v_order.id;
    perform public.enqueue_reconciliation(p_txn_ref, 'reversed',
                                          p_response_code, p_transaction_status, p_raw);
    return 'reversed_transaction';
  end if;

  -- C-05: chỉ '00'/'00' mới là thành công
  if p_response_code is distinct from '00' or p_transaction_status is distinct from '00' then
    update public.payments
       set status = 'failed', response_code = p_response_code,
           transaction_status = p_transaction_status, raw_response = p_raw
     where id = v_pay.id;
    return 'gateway_declined';
  end if;

  -- Số tiền phải khớp cả đơn hàng lẫn lần thử.
  if p_amount_vnd <> v_order.total_vnd or p_amount_vnd <> v_pay.amount_vnd then
    update public.payments
       set status = 'failed', response_code = p_response_code,
           transaction_status = p_transaction_status, raw_response = p_raw
     where id = v_pay.id;
    return 'amount_mismatch';
  end if;

  -- Ghi nhận khoản thu trước khi quyết định cách xử lý đơn.
  update public.payments
     set status = 'success', paid_at = now(),
         vnp_transaction_no = p_vnp_transaction_no,
         response_code = p_response_code, transaction_status = p_transaction_status,
         bank_code = p_bank_code, raw_response = p_raw
   where id = v_pay.id;

  -- Đơn đã hủy thì không mở lại
  if v_order.status = 'cancelled' then
    update public.orders
       set payment_status = 'paid', requires_manual_review = true,
           manual_review_reason = 'Thu được tiền sau khi đơn đã hủy — cần hoàn tiền',
           updated_at = now()
     where id = v_order.id;
    return 'paid_order_cancelled';
  end if;

  -- Kho chỉ cấp một lần cho mỗi đơn, bất kể bao nhiêu lần thử
  if v_order.stock_allocated or v_order.payment_status = 'paid' then
    update public.orders
       set payment_status = 'paid', requires_manual_review = true,
           manual_review_reason = 'Thu tiền lần thứ hai cho cùng đơn — cần hoàn tiền',
           updated_at = now()
     where id = v_order.id;
    return 'duplicate_payment_for_order';
  end if;

  -- IPN thành công sau khi lượt giữ hết hạn vẫn ghi khoản thu,
  -- nhưng hủy đơn và đánh dấu cần hoàn tiền để khỏi lấy lượt của đơn khác.
  if not public.redeem_order_coupon(v_order) then
    perform public.release_coupon_hold(v_order.id);
    update public.orders
       set status = 'cancelled', payment_status = 'paid', requires_manual_review = true,
           manual_review_reason = 'Đã thu tiền khi lượt coupon không còn hiệu lực — cần hoàn tiền',
           expires_at = null, updated_at = now()
     where id = v_order.id;
    insert into public.order_status_history (order_id, from_status, to_status, note)
      values (v_order.id, v_order.status, 'cancelled', 'Hủy đơn đã thu tiền vì lượt coupon không còn hiệu lực');
    return 'paid_coupon_unavailable';
  end if;

  -- Đơn đã thu tiền có trạng thái riêng khi chưa thể cấp hàng.
  if not public.adjust_order_stock(v_order.id, false) then
    update public.orders
       set status = 'paid_out_of_stock', payment_status = 'paid', requires_manual_review = true,
           manual_review_reason = 'Đã thu tiền nhưng hết hàng — cần cấp hàng hoặc hoàn tiền',
           expires_at = null, updated_at = now()
     where id = v_order.id;
    insert into public.order_status_history (order_id, from_status, to_status, note)
      values (v_order.id, v_order.status, 'paid_out_of_stock', 'Đã thu tiền, chờ cấp hàng hoặc hoàn tiền');
    return 'paid_out_of_stock';
  end if;

  update public.orders
     set payment_status = 'paid', status = 'confirmed',
         stock_allocated = true, expires_at = null, updated_at = now()
   where id = v_order.id;

  insert into public.order_status_history (order_id, from_status, to_status, note)
    values (v_order.id, v_order.status, 'confirmed', 'IPN VNPay xác nhận thành công');

  return 'ok';
end $$;

-- ---------------------------------------------------------------------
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

  -- Khóa đơn trước lần thử. Tái dùng lần thử pending khi đơn còn hạn.
  if v_o.status <> 'pending_payment' or v_o.expires_at is null
       or v_o.expires_at <= clock_timestamp() then
    raise exception 'PAYMENT_WINDOW_CLOSED';
  end if;
  -- Chặn cấp URL khi đơn còn việc đối soát đang mở, kể cả khi dùng lại txn_ref.
  if exists (select 1 from public.payment_reconciliations r
               join public.payments p2 on p2.txn_ref = r.txn_ref
              where p2.order_id = p_order_id and r.resolved_at is null) then
    raise exception 'PAYMENT_UNDER_RECONCILIATION';
  end if;
  -- Giao dịch bị đảo tiếp tục chặn cấp URL dù việc đối soát đã đóng.
  if exists (select 1 from public.payments p3
              where p3.order_id = p_order_id and p3.status = 'reversed') then
    raise exception 'PAYMENT_UNDER_RECONCILIATION';
  end if;
  -- Xếp đối soát cho lần thử 'pending' khi chưa có querydr_not_found_at.
  -- Mã 91 cho phép ký lại URL một lần. Khi cấp URL, hàm xóa dấu mở khóa.
  select p.txn_ref, p.created_at, p.querydr_not_found_at
    into v_ref, v_created, v_not_found
    from public.payments p
   where p.order_id = p_order_id and p.status = 'pending' for update;
  if found then
    if v_not_found is null then
      perform public.enqueue_reconciliation(v_ref, 'retry_requested');
      raise exception 'PAYMENT_UNDER_RECONCILIATION';
    end if;
    update public.payments set querydr_not_found_at = null where txn_ref = v_ref;
    return query select v_ref, v_o.total_vnd, v_created;
    return;
  end if;

  v_ref := 'VP' || nextval('public.payment_txn_ref_seq')::text;
  -- Trả payments.created_at để vnp_CreateDate khi ký URL và
  -- vnp_TransactionDate khi gọi QUERYDR dùng cùng một mốc.
  insert into public.payments (order_id, gateway, txn_ref, amount_vnd, status)
    values (p_order_id, 'vnpay', v_ref, v_o.total_vnd, 'pending')
    returning payments.created_at into v_created;

  -- Hạn giữ gốc không được gia hạn khi thử thanh toán lại.
  update public.orders
     set expires_at = coalesce(v_o.coupon_hold_until, clock_timestamp() + interval '30 minutes'),
         updated_at = now()
   where id = p_order_id;

  return query select v_ref, v_o.total_vnd, v_created;
end $$;

-- ---------------------------------------------------------------------
-- Cấp quyền gọi các hàm đối soát cho service_role.
-- ---------------------------------------------------------------------
revoke execute on function public.enqueue_reconciliation(text, text, text, text, jsonb) from public, anon, authenticated, service_role;
revoke execute on function public.resolve_reconciliation(text, text) from public, anon, authenticated, service_role;
revoke execute on function public.claim_reconciliations(integer) from public, anon, authenticated, service_role;
revoke execute on function public.mark_querydr_not_found(text) from public, anon, authenticated, service_role;
revoke execute on function public.sweep_stale_payments(interval, integer) from public, anon, authenticated, service_role;
revoke execute on function public.flag_exhausted_reconciliations(integer) from public, anon, authenticated, service_role;
revoke execute on function public.create_payment_attempt(bigint) from public, anon, authenticated, service_role;

grant execute on function public.enqueue_reconciliation(text, text, text, text, jsonb) to service_role;
grant execute on function public.resolve_reconciliation(text, text) to service_role;
grant execute on function public.claim_reconciliations(integer) to service_role;
grant execute on function public.mark_querydr_not_found(text) to service_role;
grant execute on function public.sweep_stale_payments(interval, integer) to service_role;
grant execute on function public.flag_exhausted_reconciliations(integer) to service_role;
grant execute on function public.create_payment_attempt(bigint) to service_role;
