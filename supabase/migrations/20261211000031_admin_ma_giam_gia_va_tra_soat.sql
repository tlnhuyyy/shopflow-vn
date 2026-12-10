-- Quản lý mã giảm giá và xử lý đơn cần tra soát.
-- Các hàm tự kiểm quyền admin trước khi đọc hoặc ghi dữ liệu.

-- ---------------------------------------------------------------------------
-- Mã giảm giá
-- ---------------------------------------------------------------------------

-- Danh sách mã kèm số lượt đang giữ chỗ (đơn chưa thanh toán còn hạn giữ).
create or replace function public.admin_list_coupons()
 returns table(code text, type text, percent_off integer, amount_off_vnd bigint,
               max_discount_vnd bigint, min_order_vnd bigint, starts_at timestamptz,
               ends_at timestamptz, usage_limit bigint, used_count bigint,
               is_active boolean, holds bigint)
 language plpgsql stable security definer
 set search_path to 'pg_catalog', 'public', 'pg_temp'
as $$
begin
  if not public.is_admin() then raise exception 'FORBIDDEN'; end if;
  return query
  select c.code, c.type::text, c.percent_off, c.amount_off_vnd, c.max_discount_vnd,
         c.min_order_vnd, c.starts_at, c.ends_at, c.usage_limit, c.used_count, c.is_active,
         (select count(*) from public.orders o
           where (o.coupon_code = c.code or o.ship_coupon_code = c.code)
             and not o.coupon_redeemed and not o.coupon_released
             and o.coupon_hold_until > now())
    from public.coupons c
   order by c.is_active desc, c.ends_at desc, c.code;
end $$;

-- Tạo mới hoặc sửa một mã. Không cho đổi loại của mã đã có người dùng, vì đơn
-- cũ đã lưu mã ở cột theo loại (coupon_code / ship_coupon_code).
create or replace function public.admin_upsert_coupon(
  p_code text, p_type text, p_percent_off integer, p_amount_off_vnd bigint,
  p_max_discount_vnd bigint, p_min_order_vnd bigint, p_starts_at timestamptz,
  p_ends_at timestamptz, p_usage_limit bigint, p_is_active boolean
) returns void
 language plpgsql security definer
 set search_path to 'pg_catalog', 'public', 'pg_temp'
as $$
declare v_code text := upper(btrim(p_code)); v_old public.coupons;
begin
  if not public.is_admin() then raise exception 'FORBIDDEN'; end if;
  if v_code is null or v_code !~ '^[A-Z0-9]{3,20}$' then raise exception 'COUPON_CODE_INVALID'; end if;
  if p_type not in ('percent', 'fixed', 'freeship') then raise exception 'COUPON_DATA_INVALID'; end if;

  select * into v_old from public.coupons where code = v_code for update;
  if found and v_old.type::text <> p_type and v_old.used_count > 0 then
    raise exception 'COUPON_TYPE_LOCKED';
  end if;
  if found and p_usage_limit is not null and p_usage_limit < v_old.used_count then
    raise exception 'COUPON_LIMIT_BELOW_USED';
  end if;

  begin
    insert into public.coupons as c (code, type, percent_off, amount_off_vnd, max_discount_vnd,
                                     min_order_vnd, starts_at, ends_at, usage_limit, is_active)
    values (v_code, p_type::discount_type,
            case when p_type = 'percent' then p_percent_off end,
            case when p_type = 'fixed' then p_amount_off_vnd end,
            p_max_discount_vnd, coalesce(p_min_order_vnd, 0), p_starts_at, p_ends_at,
            p_usage_limit, coalesce(p_is_active, true))
    on conflict (code) do update set
      type = excluded.type, percent_off = excluded.percent_off,
      amount_off_vnd = excluded.amount_off_vnd, max_discount_vnd = excluded.max_discount_vnd,
      min_order_vnd = excluded.min_order_vnd, starts_at = excluded.starts_at,
      ends_at = excluded.ends_at, usage_limit = excluded.usage_limit,
      is_active = excluded.is_active;
  exception when check_violation then
    raise exception 'COUPON_DATA_INVALID';
  end;
end $$;

create or replace function public.admin_set_coupon_active(p_code text, p_active boolean)
 returns void
 language plpgsql security definer
 set search_path to 'pg_catalog', 'public', 'pg_temp'
as $$
begin
  if not public.is_admin() then raise exception 'FORBIDDEN'; end if;
  update public.coupons set is_active = p_active where code = p_code;
  if not found then raise exception 'COUPON_NOT_FOUND'; end if;
end $$;

-- ---------------------------------------------------------------------------
-- Đơn cần tra soát / hoàn tiền
-- ---------------------------------------------------------------------------

create or replace function public.admin_review_queue()
 returns table(order_id bigint, order_code text, customer text, status text,
               payment_status text, method text, total_vnd bigint, reason text,
               updated_at timestamptz, payments jsonb, open_reconciliations jsonb)
 language plpgsql stable security definer
 set search_path to 'pg_catalog', 'public', 'pg_temp'
as $$
begin
  if not public.is_admin() then raise exception 'FORBIDDEN'; end if;
  return query
  select o.id, o.order_code,
         coalesce(nullif(p.full_name, ''), o.shipping_address->>'full_name', '—'),
         o.status::text, o.payment_status::text, o.method::text, o.total_vnd,
         o.manual_review_reason, o.updated_at,
         coalesce((select jsonb_agg(jsonb_build_object(
                     'txn_ref', y.txn_ref, 'status', y.status, 'amount_vnd', y.amount_vnd,
                     'vnp_transaction_no', y.vnp_transaction_no, 'response_code', y.response_code,
                     'paid_at', y.paid_at) order by y.id)
                     from public.payments y where y.order_id = o.id), '[]'::jsonb),
         coalesce((select jsonb_agg(jsonb_build_object(
                     'txn_ref', r.txn_ref, 'reason', r.reason, 'attempts', r.query_attempts,
                     'created_at', r.created_at) order by r.id)
                     from public.payment_reconciliations r
                     join public.payments y on y.txn_ref = r.txn_ref
                    where y.order_id = o.id and r.resolved_at is null), '[]'::jsonb)
    from public.orders o
    left join public.profiles p on p.id = o.user_id
   where o.requires_manual_review
      or exists (select 1 from public.payment_reconciliations r
                   join public.payments y on y.txn_ref = r.txn_ref
                  where y.order_id = o.id and r.resolved_at is null)
   order by o.requires_manual_review desc, o.updated_at desc;
end $$;

-- Admin ghi nhận đã xử lý xong (đã hoàn tiền tay, đã gọi khách...). Ghi vào lịch
-- sử đơn để còn dấu vết ai xử lý và xử lý thế nào. Đóng luôn các việc đối soát
-- còn mở của đơn để chúng không quay lại hàng đợi.
create or replace function public.admin_resolve_review(p_order_id bigint, p_note text)
 returns void
 language plpgsql security definer
 set search_path to 'pg_catalog', 'public', 'pg_temp'
as $$
declare v_order public.orders; v_note text := btrim(p_note);
begin
  if not public.is_admin() then raise exception 'FORBIDDEN'; end if;
  if v_note is null or length(v_note) < 5 then raise exception 'REVIEW_NOTE_REQUIRED'; end if;

  select * into v_order from public.orders where id = p_order_id for update;
  if not found then raise exception 'ORDER_NOT_FOUND'; end if;

  update public.payment_reconciliations r
     set resolved_at = now(), resolution = 'admin_xu_ly'
    from public.payments y
   where y.txn_ref = r.txn_ref and y.order_id = p_order_id and r.resolved_at is null;

  update public.orders
     set requires_manual_review = false, updated_at = now()
   where id = p_order_id;

  insert into public.order_status_history (order_id, from_status, to_status, changed_by, note)
  values (p_order_id, v_order.status, v_order.status, auth.uid(),
          'Đã xử lý tra soát: ' || v_note
          || coalesce(' (lý do gắn cờ: ' || v_order.manual_review_reason || ')', ''));
end $$;

revoke all on function public.admin_list_coupons() from public, anon;
revoke all on function public.admin_upsert_coupon(text, text, integer, bigint, bigint, bigint, timestamptz, timestamptz, bigint, boolean) from public, anon;
revoke all on function public.admin_set_coupon_active(text, boolean) from public, anon;
revoke all on function public.admin_review_queue() from public, anon;
revoke all on function public.admin_resolve_review(bigint, text) from public, anon;
grant execute on function public.admin_list_coupons() to authenticated;
grant execute on function public.admin_upsert_coupon(text, text, integer, bigint, bigint, bigint, timestamptz, timestamptz, bigint, boolean) to authenticated;
grant execute on function public.admin_set_coupon_active(text, boolean) to authenticated;
grant execute on function public.admin_review_queue() to authenticated;
grant execute on function public.admin_resolve_review(bigint, text) to authenticated;
