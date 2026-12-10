-- =====================================================================
-- Cho khách hủy đơn của mình.
--
-- Chủ đơn được hủy đơn 'pending_payment' và 'unpaid', hoặc đơn COD
-- 'confirmed' còn 'unpaid'. Đơn VNPay đã thu tiền do admin xử lý hoàn tiền.
--
-- Nếu tiền về sau khi khách hủy đơn, confirm_payment gắn cờ hoàn tiền.
--
-- Hoàn trả giống hệt nhánh huỷ của advance_order_status: trả lượt coupon,
-- trả kho nếu đã cấp, rồi ghi lịch sử.
-- =====================================================================
begin;

create or replace function public.customer_cancel_order(p_order_id bigint, p_reason text default null)
returns void
language plpgsql
security definer
set search_path = pg_catalog, public, pg_temp
as $$
declare
  v_uid uuid := auth.uid();
  v_o public.orders;
  v_note text;
begin
  if v_uid is null then raise exception 'UNAUTHENTICATED' using errcode = '42501'; end if;

  select * into v_o from public.orders where id = p_order_id for update;
  -- Đơn của người khác trả cùng lỗi với đơn không tồn tại: không để lộ là có.
  if not found or v_o.user_id is distinct from v_uid then
    raise exception 'ORDER_NOT_FOUND';
  end if;

  if not (
       (v_o.status = 'pending_payment' and v_o.payment_status = 'unpaid')
    or (v_o.status = 'confirmed' and v_o.method = 'cod' and v_o.payment_status = 'unpaid')
  ) then
    raise exception 'CANCEL_NOT_ALLOWED';
  end if;

  -- Chặn hủy nếu VNPay đang cần đối soát hoặc lần thử bị đảo, kể cả khi
  -- đơn còn 'unpaid'. So sánh bằng text để chạy được khi enum chưa có 'reversed'.
  if v_o.method = 'vnpay' and (
       v_o.requires_manual_review
    or exists (select 1 from public.payments p
                where p.order_id = v_o.id and p.status::text in ('success', 'reversed'))
    or exists (select 1 from public.payment_reconciliations r
                 join public.payments p on p.txn_ref = r.txn_ref
                where p.order_id = v_o.id and r.resolved_at is null)
  ) then
    raise exception 'PAYMENT_UNDER_REVIEW';
  end if;

  perform public.release_coupon_hold(p_order_id);
  if v_o.stock_allocated then
    perform public.adjust_order_stock(p_order_id, true);
  end if;

  update public.orders
     set status = 'cancelled', stock_allocated = false, updated_at = now()
   where id = p_order_id;

  v_note := 'Khách tự huỷ đơn';
  if nullif(btrim(p_reason), '') is not null then
    v_note := v_note || ': ' || left(btrim(p_reason), 200);
  end if;

  insert into public.order_status_history (order_id, from_status, to_status, changed_by, note)
  values (p_order_id, v_o.status, 'cancelled', v_uid, v_note);
end;
$$;

revoke all on function public.customer_cancel_order(bigint, text) from public, anon, authenticated;
grant execute on function public.customer_cancel_order(bigint, text) to authenticated;

commit;
