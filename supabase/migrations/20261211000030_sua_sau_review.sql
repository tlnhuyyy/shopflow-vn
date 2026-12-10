-- Gắn cờ hoàn tiền khi cùng txn_ref có thêm một giao dịch VNPay thành công.
-- Khóa các dòng mã theo thứ tự code và kiểm lại hạn sau khi khóa.
-- Giới hạn mở khóa khi QUERYDR không phản hồi ở ba lần cho mỗi txn_ref.

CREATE OR REPLACE FUNCTION public.confirm_payment(p_txn_ref text, p_amount_vnd bigint, p_vnp_transaction_no text, p_response_code text, p_transaction_status text, p_bank_code text, p_raw jsonb)
 RETURNS text
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog', 'public', 'pg_temp'
AS $$
declare
  v_pay   public.payments;
  v_order public.orders;
  v_order_id bigint;
begin
  if p_amount_vnd is null or p_amount_vnd <= 0 then return 'invalid_amount'; end if;

  -- tra khóa ngoại trước, khóa đơn rồi đọc lại và khóa lần thử.
  select p.order_id into v_order_id from public.payments p where p.txn_ref = p_txn_ref;
  if not found then return 'unknown_txn_ref'; end if;
  select * into v_order from public.orders where id = v_order_id for update;
  if not found then return 'unknown_txn_ref'; end if;
  select * into v_pay from public.payments
   where txn_ref = p_txn_ref and order_id = v_order_id for update;
  if not found then return 'unknown_txn_ref'; end if;
  if v_pay.status = 'success' then
    -- Cùng txn_ref với vnp_TransactionNo khác là một khoản thu riêng.
    -- Gắn cờ tra soát và lưu mã giao dịch để xử lý hoàn tiền.
    if p_response_code = '00' and p_transaction_status = '00'
       and p_vnp_transaction_no is not null and v_pay.vnp_transaction_no is not null
       and p_vnp_transaction_no <> v_pay.vnp_transaction_no then
      update public.orders
         set requires_manual_review = true,
             manual_review_reason = 'Thu tiền lần thứ hai cùng mã ' || p_txn_ref
               || ' (mã VNPay ' || p_vnp_transaction_no || ', ' || p_amount_vnd || ' đ) — cần hoàn tiền',
             updated_at = now()
       where id = v_order.id;
      return 'duplicate_payment_for_order';
    end if;
    return 'already_processed';
  end if;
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

  -- chỉ '00'/'00' mới là thành công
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

  -- đơn đã thu tiền có trạng thái riêng khi chưa thể cấp hàng.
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

create or replace function public.redeem_order_coupon(p_order orders)
 returns boolean
 language plpgsql
 set search_path to 'pg_catalog', 'public', 'pg_temp'
as $$
declare v_codes text[];
begin
  select array_agg(c order by c) into v_codes
    from unnest(array[p_order.coupon_code, p_order.ship_coupon_code]) as c
   where c is not null;
  if v_codes is null then return true; end if;
  if p_order.coupon_released then return false; end if;
  if p_order.coupon_redeemed then return true; end if;

  perform 1 from public.coupons where code = any(v_codes) order by code for no key update;
  -- Kiểm hạn sau khi đã giữ khoá: có thể phải chờ khoá vượt qua hạn giữ.
  if p_order.coupon_hold_until <= clock_timestamp() then return false; end if;
  if (select count(*) from public.coupons
       where code = any(v_codes)
         and used_count < coalesce(usage_limit, 9223372036854775807::bigint)) <> cardinality(v_codes) then
    return false;
  end if;

  update public.coupons set used_count = used_count + 1 where code = any(v_codes);
  update public.orders set coupon_redeemed = true where id = p_order.id;
  return true;
end $$;

revoke all on function public.redeem_order_coupon(orders) from public, anon, authenticated;

create or replace function public.release_coupon_hold(p_order_id bigint)
 returns void
 language plpgsql
 security definer
 set search_path to 'pg_catalog', 'public', 'pg_temp'
as $$
declare v_redeemed boolean; v_disc text; v_ship text; v_n int;
begin
  select coupon_code, ship_coupon_code into v_disc, v_ship
    from public.orders where id = p_order_id;
  -- Khoá dòng mã trước, theo thứ tự code, giống prepare_checkout và redeem.
  perform 1 from public.coupons where code in (v_disc, v_ship) order by code for no key update;

  update public.orders set coupon_released = true
   where id = p_order_id and (coupon_code is not null or ship_coupon_code is not null)
     and not coupon_released
   returning coupon_redeemed, coupon_code, ship_coupon_code into v_redeemed, v_disc, v_ship;
  if v_redeemed then
    update public.coupons set used_count = used_count - 1
     where code in (v_disc, v_ship) and used_count > 0;
    get diagnostics v_n = row_count;
    if v_n <> (case when v_disc is not null then 1 else 0 end
               + case when v_ship is not null then 1 else 0 end) then
      raise exception 'COUPON_COUNTER_INCONSISTENT';
    end if;
  end if;
end $$;

revoke all on function public.release_coupon_hold(bigint) from public, anon, authenticated;

create or replace function public.mark_querydr_unreachable(p_order_id bigint)
 returns boolean
 language plpgsql
 security definer
 set search_path to 'pg_catalog', 'public', 'pg_temp'
as $$
declare v_pay public.payments; v_reason text;
begin
  perform 1 from public.orders
   where id = p_order_id and status = 'pending_payment' and payment_status <> 'paid'
     and not requires_manual_review
     and expires_at > clock_timestamp()
   for update;
  if not found then return false; end if;

  select * into v_pay from public.payments
   where order_id = p_order_id and status = 'pending' for update;
  if not found then return false; end if;

  select r.reason into v_reason from public.payment_reconciliations r
   where r.txn_ref = v_pay.txn_ref and r.resolved_at is null for update;
  if not found then return false; end if;

  -- Chỉ mở khóa việc phát sinh khi khách yêu cầu thanh toán lại.
  -- Lần thử phải chưa có mã phản hồi, trạng thái giao dịch, cờ rủi ro
  -- hoặc dấu QUERYDR báo không tìm thấy.
  if v_reason <> 'retry_requested'
     or v_pay.gateway_risk_seen_at is not null
     or v_pay.response_code is not null
     or v_pay.transaction_status is not null
     or v_pay.querydr_not_found_at is not null then
    return false;
  end if;
  -- Tối đa 3 lần mở khoá cho một txn_ref.
  if (select count(*) from public.payment_reconciliations r
       where r.txn_ref = v_pay.txn_ref and r.resolution = 'querydr_khong_phan_hoi') >= 3 then
    return false;
  end if;
  if exists (select 1 from public.payments p
              where p.order_id = p_order_id and p.status in ('success', 'reversed')) then
    return false;
  end if;

  update public.payments set querydr_not_found_at = now() where payments.txn_ref = v_pay.txn_ref;
  update public.payment_reconciliations
     set resolved_at = now(), resolution = 'querydr_khong_phan_hoi'
   where txn_ref = v_pay.txn_ref and resolved_at is null;
  return true;
end $$;

revoke all on function public.mark_querydr_unreachable(bigint) from public, anon, authenticated;
grant execute on function public.mark_querydr_unreachable(bigint) to service_role;

-- Giữ quyền checkout ở các hàm gọi dữ liệu được chỉ định.
revoke execute on function public.prepare_checkout(bigint, payment_method, text, text, boolean, text) from service_role;
revoke execute on function public.quote_checkout(bigint, text, text) from service_role;
revoke execute on function public.place_order(bigint, payment_method, text, text, text) from service_role;

-- Thêm chỉ mục cho truy vấn giữ mã miễn phí vận chuyển theo đơn.
create index if not exists orders_coupon_hold_by_customer_2ma
  on public.orders (user_id, coupon_hold_until)
  where (coupon_code is not null or ship_coupon_code is not null)
    and not coupon_redeemed and not coupon_released;
