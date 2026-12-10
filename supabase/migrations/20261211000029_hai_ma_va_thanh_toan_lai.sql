-- Mỗi đơn dùng tối đa một mã giảm giá và một mã miễn phí vận chuyển.
-- Hai mã dùng chung hạn giữ và được trừ hoặc trả lượt cùng lúc. prepare_checkout
-- phân loại theo discount_type, kể cả khi gửi mã miễn phí vận chuyển qua p_coupon_code.
--
-- Nếu QUERYDR không phản hồi, chỉ mở khóa lần thử chưa có tín hiệu VNPay và
-- có việc đối soát tạo từ retry_requested. URL cấp lại dùng txn_ref cũ.

-- ---------------------------------------------------------------------------
-- Cột và ràng buộc
-- ---------------------------------------------------------------------------
alter table public.orders
  add column if not exists ship_coupon_code text
    references public.coupons(code) on delete restrict;

alter table public.orders drop constraint if exists orders_coupon_hold_consistent;
alter table public.orders add constraint orders_coupon_hold_consistent check (
  ((coupon_code is null and ship_coupon_code is null) = (coupon_hold_until is null))
  and ((not coupon_redeemed) or coupon_code is not null or ship_coupon_code is not null)
);

create index if not exists orders_ship_coupon_hold_idx
  on public.orders (ship_coupon_code)
  where ship_coupon_code is not null and not coupon_redeemed and not coupon_released;

-- ---------------------------------------------------------------------------
-- prepare_checkout: thêm p_ship_coupon_code (đổi chữ ký nên phải drop)
-- ---------------------------------------------------------------------------
drop function if exists public.place_order(bigint, payment_method, text, text);
drop function if exists public.quote_checkout(bigint, text);
drop function if exists public.prepare_checkout(bigint, payment_method, text, text, boolean);

create function public.prepare_checkout(
  p_address_id bigint, p_method payment_method, p_coupon_code text default null,
  p_note text default null, p_quote boolean default false,
  p_ship_coupon_code text default null
)
 returns table(order_id bigint, order_code text, total_vnd bigint, subtotal_vnd bigint,
               shipping_fee_vnd bigint, discount_vnd bigint, vnpay_available boolean)
 language plpgsql
 security definer
 set search_path to 'pg_catalog', 'public', 'pg_temp'
as $$
declare
  v_uid      uuid := auth.uid();
  v_addr     public.addresses;
  v_area     record;
  v_snapshot jsonb;
  v_shipping_address jsonb;
  v_missing_variation boolean;
  v_unavailable boolean;
  v_vnpay_available boolean;
  v_subtotal bigint;
  v_ship     bigint;
  v_now      timestamptz;
  v_expires  timestamptz;
  v_holds    bigint;
  v_discount bigint := 0;
  v_prod_disc numeric := 0;
  v_ship_disc numeric := 0;
  v_disc_code text;
  v_ship_code text;
  v_codes    text[];
  v_one      text;
  v_total    bigint;
  v_order_id bigint;
  v_code     text;
  v_coupon   public.coupons;
  v_calc     numeric;
begin
  if v_uid is null then raise exception 'UNAUTHENTICATED'; end if;

  -- tuần tự hóa checkout theo từng người dùng
  perform pg_advisory_xact_lock(hashtextextended(v_uid::text, 0));

  select * into v_addr from public.addresses
   where id = p_address_id and user_id = v_uid;
  if not found then raise exception 'ADDRESS_NOT_FOUND'; end if;

  -- Chụp giá và khóa đúng các dòng giỏ một lần, cục bộ mỗi lần gọi.
  with snapshot as materialized (
    select c.id as cart_id, c.product_id, c.variation_id, c.quantity,
           p.title as product_name, v.label as variation_label,
           coalesce(v.price_vnd, p.sale_price_vnd, p.price_vnd) as unit_price_vnd,
           p.requires_variation, p.is_active,
           case when c.variation_id is null then p.stock else v.stock end as available_stock
      from public.cart_items c
      join public.products p on p.id = c.product_id
      left join public.product_variations v on v.id = c.variation_id
     where c.user_id = v_uid and c.selected
     order by c.id for update of c
  )
  select jsonb_agg(to_jsonb(s) order by s.cart_id),
         sum(s.unit_price_vnd::numeric * s.quantity),
         bool_or(s.requires_variation and s.variation_id is null), bool_or(not s.is_active)
    into v_snapshot, v_calc, v_missing_variation, v_unavailable
    from snapshot s;

  if v_snapshot is null then raise exception 'CART_EMPTY'; end if;
  if v_unavailable then raise exception 'CART_ITEMS_UNAVAILABLE'; end if;
  if v_missing_variation then raise exception 'VARIATION_REQUIRED'; end if;
  if exists (
    select 1 from jsonb_to_recordset(v_snapshot) as s(
      product_id bigint, variation_id bigint, quantity integer, available_stock integer
    )
    group by s.product_id, s.variation_id
    having min(s.available_stock) is null or sum(s.quantity) > min(s.available_stock)
  ) then raise exception 'CART_STOCK_UNAVAILABLE'; end if;
  if v_calc > 9e17 then raise exception 'ORDER_TOTAL_TOO_LARGE'; end if;
  v_subtotal := v_calc::bigint;

  select a.*, f.fee_vnd into v_area
    from public.shipping_areas a
    left join public.shipping_fees f on f.province_code = a.province_code
   where a.ward_code = v_addr.ward_code;
  if not found or v_addr.province_code is distinct from v_area.province_code
               or v_addr.district_code is distinct from v_area.district_code then
    raise exception 'SHIPPING_ADDRESS_INVALID';
  end if;
  if v_area.fee_vnd is null then raise exception 'SHIPPING_FEE_UNAVAILABLE'; end if;
  v_ship := v_area.fee_vnd;
  v_shipping_address := to_jsonb(v_addr) || jsonb_build_object(
    'province_code', v_area.province_code, 'province_name', v_area.province_name,
    'district_code', v_area.district_code, 'district_name', v_area.district_name,
    'ward_code', v_area.ward_code, 'ward_name', v_area.ward_name
  );

  v_now := clock_timestamp();
  v_expires := v_now + case when p_method = 'vnpay' then interval '30 minutes'
                           else interval '24 hours' end;

  -- Gom tối đa 2 mã, bỏ ô trống, xếp theo tên để khoá theo một thứ tự cố định.
  select array_agg(distinct c order by c) into v_codes
    from unnest(array[nullif(btrim(p_coupon_code), ''),
                      nullif(btrim(p_ship_coupon_code), '')]) as c
   where c is not null;
  if v_codes is not null
     and cardinality(v_codes) < (case when nullif(btrim(p_coupon_code), '') is not null then 1 else 0 end
                                 + case when nullif(btrim(p_ship_coupon_code), '') is not null then 1 else 0 end) then
    -- Cùng một mã nhập vào cả hai ô.
    raise exception 'COUPON_SAME_TYPE';
  end if;

  if v_codes is not null then
    -- Tuần tự hóa theo khách rồi theo mã.
    if not p_quote then update public.profiles set full_name = full_name where id = v_uid; end if;

    -- Một khách chỉ giữ mã cho một đơn chưa thanh toán tại một thời điểm.
    if exists (
      select 1 from public.orders o
       where o.user_id = v_uid
         and (o.coupon_code is not null or o.ship_coupon_code is not null)
         and not o.coupon_redeemed and not o.coupon_released
         and o.coupon_hold_until > clock_timestamp()
    ) then raise exception 'COUPON_INVALID'; end if;

    foreach v_one in array v_codes loop
      select * into v_coupon from public.coupons
       where code = v_one for no key update;
      v_now := clock_timestamp();

      if not found or not v_coupon.is_active or v_now < v_coupon.starts_at
                   or v_now >= v_coupon.ends_at or v_subtotal < v_coupon.min_order_vnd then
        raise exception 'COUPON_INVALID';
      end if;

      select count(*) into v_holds from public.orders o
       where (o.coupon_code = v_coupon.code or o.ship_coupon_code = v_coupon.code)
         and not o.coupon_redeemed and not o.coupon_released and o.coupon_hold_until > v_now;
      if v_coupon.used_count::numeric + v_holds >=
         coalesce(v_coupon.usage_limit, 9223372036854775807::bigint) then
        raise exception 'COUPON_INVALID';
      end if;

      if v_coupon.type = 'freeship' then
        if v_ship_code is not null then raise exception 'COUPON_SAME_TYPE'; end if;
        v_ship_code := v_coupon.code;
        v_calc := v_ship;
        if v_coupon.max_discount_vnd is not null then
          v_calc := least(v_calc, v_coupon.max_discount_vnd::numeric);
        end if;
        if v_calc is null or v_calc <= 0 then raise exception 'COUPON_INVALID'; end if;
        v_ship_disc := least(v_calc, v_ship::numeric);
      else
        if v_disc_code is not null then raise exception 'COUPON_SAME_TYPE'; end if;
        v_disc_code := v_coupon.code;
        if v_coupon.type = 'percent' then
          v_calc := floor(v_subtotal::numeric * v_coupon.percent_off / 100);
          if v_calc is not null and v_coupon.max_discount_vnd is not null then
            v_calc := least(v_calc, v_coupon.max_discount_vnd::numeric);
          end if;
        else
          v_calc := v_coupon.amount_off_vnd;
        end if;
        if v_calc is null or v_calc <= 0 then raise exception 'COUPON_INVALID'; end if;
        v_prod_disc := least(v_calc, v_subtotal::numeric);
        if v_prod_disc <= 0 then raise exception 'COUPON_INVALID'; end if;
      end if;

      v_expires := least(v_expires, v_coupon.ends_at);
      if v_expires <= v_now then raise exception 'COUPON_INVALID'; end if;
      if not p_quote then update public.coupons set used_count = used_count where code = v_coupon.code; end if;
    end loop;

    v_discount := (v_prod_disc + v_ship_disc)::bigint;
  end if;

  v_calc := v_subtotal::numeric + v_ship - v_discount;
  if v_calc < 0 or v_calc > 9223372036854775807::numeric then
    raise exception 'ORDER_TOTAL_TOO_LARGE';
  end if;
  v_total := v_calc::bigint;
  v_vnpay_available := v_total between 5000 and 9999999999;
  if p_quote then
    return query select null::bigint, null::text, v_total, v_subtotal, v_ship, v_discount, v_vnpay_available;
    return;
  end if;
  if p_method = 'vnpay' and not v_vnpay_available then
    raise exception 'VNPAY_AMOUNT_OUT_OF_RANGE';
  end if;

  v_code := nextval('public.order_code_seq')::text;
  v_code := 'DH' || to_char(now(), 'YYMMDD') || lpad(v_code, greatest(5, length(v_code)), '0');

  insert into public.orders (
    order_code, user_id, status, payment_status, method,
    subtotal_vnd, shipping_fee_vnd, discount_vnd, total_vnd,
    coupon_code, ship_coupon_code, coupon_hold_until, shipping_address, note, expires_at
  ) values (
    v_code, v_uid, 'pending_payment', 'unpaid', p_method,
    v_subtotal, v_ship, v_discount, v_total,
    v_disc_code, v_ship_code,
    case when v_disc_code is not null or v_ship_code is not null then v_expires end,
    v_shipping_address, p_note, v_expires
  ) returning id into v_order_id;

  insert into public.order_items (
    order_id, product_id, variation_id, product_name, variation_label,
    unit_price_vnd, quantity, line_total_vnd
  )
  select v_order_id, s.product_id, s.variation_id, s.product_name, s.variation_label,
         s.unit_price_vnd, s.quantity, s.unit_price_vnd * s.quantity
    from jsonb_to_recordset(v_snapshot) as s(
      product_id bigint, variation_id bigint, product_name text,
      variation_label text, unit_price_vnd bigint, quantity integer
    );

  insert into public.order_status_history (order_id, to_status, changed_by, note)
    values (v_order_id, 'pending_payment', v_uid, 'Khách đặt đơn');

  delete from public.cart_items c
   using jsonb_to_recordset(v_snapshot) as s(cart_id bigint)
   where c.id = s.cart_id and c.user_id = v_uid;

  return query select v_order_id, v_code, v_total, v_subtotal, v_ship, v_discount, v_vnpay_available;
end $$;

revoke all on function public.prepare_checkout(bigint, payment_method, text, text, boolean, text) from public, anon, authenticated;

create function public.quote_checkout(
  p_address_id bigint, p_coupon_code text default null, p_ship_coupon_code text default null
)
 returns table(subtotal_vnd text, shipping_fee_vnd text, discount_vnd text, total_vnd text, vnpay_available boolean)
 language sql
 security definer
 set search_path to 'pg_catalog', 'public', 'pg_temp'
as $$
  select q.subtotal_vnd::text, q.shipping_fee_vnd::text, q.discount_vnd::text, q.total_vnd::text, q.vnpay_available
  from public.prepare_checkout(p_address_id, 'cod', p_coupon_code, null, true, p_ship_coupon_code) q
$$;

revoke all on function public.quote_checkout(bigint, text, text) from public, anon;
grant execute on function public.quote_checkout(bigint, text, text) to authenticated;

create function public.place_order(
  p_address_id bigint, p_method payment_method, p_coupon_code text default null,
  p_note text default null, p_ship_coupon_code text default null
)
 returns table(order_id bigint, order_code text, total_vnd bigint)
 language sql
 security definer
 set search_path to 'pg_catalog', 'public', 'pg_temp'
as $$
  select q.order_id, q.order_code, q.total_vnd
  from public.prepare_checkout(p_address_id, p_method, p_coupon_code, p_note, false, p_ship_coupon_code) q
$$;

revoke all on function public.place_order(bigint, payment_method, text, text, text) from public, anon;
grant execute on function public.place_order(bigint, payment_method, text, text, text) to authenticated;

-- ---------------------------------------------------------------------------
-- Trừ lượt / nhả lượt cho cả hai mã
-- ---------------------------------------------------------------------------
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
  if p_order.coupon_hold_until <= clock_timestamp() then return false; end if;

  -- Khoá và kiểm đủ mọi mã trước khi cộng lượt: không được cộng mã này rồi
  -- trả false vì mã kia hết lượt.
  perform 1 from public.coupons where code = any(v_codes) order by code for no key update;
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
  update public.orders set coupon_released = true
   where id = p_order_id and (coupon_code is not null or ship_coupon_code is not null)
     and not coupon_released
   returning coupon_redeemed, coupon_code, ship_coupon_code into v_redeemed, v_disc, v_ship;
  -- Không khớp dòng hoặc chỉ giữ chỗ thì không giảm lượt đã dùng.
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

-- ---------------------------------------------------------------------------
-- Mở khoá thanh toán lại khi QUERYDR không phản hồi
-- ---------------------------------------------------------------------------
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
