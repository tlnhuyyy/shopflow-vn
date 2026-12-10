-- =====================================================================
-- Thêm mã miễn phí vận chuyển cho đơn hàng.
--
-- 1. Ràng buộc coupons: thêm nhánh type = freeship (không có percent_off,
--    không có amount_off_vnd; trần tuỳ chọn ở max_discount_vnd).
-- 2. prepare_checkout giảm đúng phí vận chuyển v_ship cho mã freeship,
--    trong giới hạn max_discount_vnd nếu có. Tổng tiền bằng tạm tính khi
--    mã bù đủ phí vận chuyển.
-- 3. Bốn mã mẫu có hiệu lực từ 01/12/2026 đến 01/04/2027 (giờ Việt Nam),
--    không có giá trị đơn tối thiểu. ON CONFLICT DO NOTHING giữ mã đã có.
-- =====================================================================
begin;

alter table public.coupons drop constraint if exists coupons_check1;
alter table public.coupons add constraint coupons_check1 check (
  (type = 'percent' and percent_off is not null and percent_off between 1 and 100 and amount_off_vnd is null)
  or
  (type = 'fixed' and amount_off_vnd is not null and amount_off_vnd > 0 and percent_off is null)
  or
  (type = 'freeship' and percent_off is null and amount_off_vnd is null)
);

CREATE OR REPLACE FUNCTION public.prepare_checkout(p_address_id bigint, p_method payment_method, p_coupon_code text DEFAULT NULL::text, p_note text DEFAULT NULL::text, p_quote boolean DEFAULT false)
 RETURNS TABLE(order_id bigint, order_code text, total_vnd bigint, subtotal_vnd bigint, shipping_fee_vnd bigint, discount_vnd bigint, vnpay_available boolean)
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog', 'public', 'pg_temp'
AS $function$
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
  -- từ chối cả checkout nếu có dòng thiếu biến thể bắt buộc.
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

  -- dùng vùng chuẩn theo mã phường/xã. Từ chối cặp mã mâu thuẫn
  -- và vùng chưa cấu hình phí. Phí 0 chỉ hợp lệ khi biểu phí ghi rõ 0.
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

  if p_coupon_code is not null then
    -- Tuần tự hóa theo khách rồi theo mã. Cập nhật chính
    -- giá trị cũ để giao dịch dùng snapshot cũ phải retry khi có xung đột.
    if not p_quote then update public.profiles set full_name = full_name where id = v_uid; end if;
    select * into v_coupon from public.coupons
     where code = p_coupon_code for no key update;
    v_now := clock_timestamp();

    -- trả cùng một lỗi cho mọi lý do không áp được mã.
    if not found or not v_coupon.is_active or v_now < v_coupon.starts_at
                 or v_now >= v_coupon.ends_at or v_subtotal < v_coupon.min_order_vnd then
      raise exception 'COUPON_INVALID';
    end if;
    if exists (
      select 1 from public.orders o
       where o.user_id = v_uid and o.coupon_code is not null
         and not o.coupon_redeemed and not o.coupon_released
         and o.coupon_hold_until > v_now
    ) then raise exception 'COUPON_INVALID'; end if;

    select count(*) into v_holds from public.orders o
     where o.coupon_code = v_coupon.code and not o.coupon_redeemed
       and not o.coupon_released and o.coupon_hold_until > v_now;
    if v_coupon.used_count::numeric + v_holds >=
       coalesce(v_coupon.usage_limit, 9223372036854775807::bigint) then
      raise exception 'COUPON_INVALID';
    end if;

    -- giá trị thiếu hoặc chiết khấu bằng 0 không được giữ lượt.
    if v_coupon.type = 'percent' then
      v_calc := floor(v_subtotal::numeric * v_coupon.percent_off / 100);
      if v_calc is not null and v_coupon.max_discount_vnd is not null then
        v_calc := least(v_calc, v_coupon.max_discount_vnd::numeric);
      end if;
    elsif v_coupon.type = 'freeship' then
      -- Miễn phí vận chuyển = giảm đúng phí ship của địa chỉ này,
      -- có trần max_discount_vnd nếu đặt.
      v_calc := v_ship;
      if v_coupon.max_discount_vnd is not null then
        v_calc := least(v_calc, v_coupon.max_discount_vnd::numeric);
      end if;
    else
      v_calc := v_coupon.amount_off_vnd;
    end if;
    if v_calc is null or v_calc <= 0 then raise exception 'COUPON_INVALID'; end if;
    v_discount := least(v_calc, v_subtotal::numeric)::bigint;
    if v_discount = 0 then raise exception 'COUPON_INVALID'; end if;

    -- giữ tối đa 30 phút VNPay, 24 giờ COD, và trước khi mã hết hạn.
    -- Lượt hết hạn tự ngừng tính vào hạn mức kể cả khi lịch hủy chạy trễ.
    v_expires := least(v_expires, v_coupon.ends_at);
    if v_expires <= v_now then raise exception 'COUPON_INVALID'; end if;
    if not p_quote then update public.coupons set used_count = used_count where code = v_coupon.code; end if;
  end if;

  -- kiểm miền kết quả trước khi ép về bigint, kể cả phí rất lớn.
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

  -- lpad giữ tối thiểu 5 ký tự, không cắt mã khi sequence vượt 99999.
  v_code := nextval('public.order_code_seq')::text;
  v_code := 'DH' || to_char(now(), 'YYMMDD') || lpad(v_code, greatest(5, length(v_code)), '0');

  insert into public.orders (
    order_code, user_id, status, payment_status, method,
    subtotal_vnd, shipping_fee_vnd, discount_vnd, total_vnd,
    coupon_code, coupon_hold_until, shipping_address, note, expires_at
  ) values (
    v_code, v_uid, 'pending_payment', 'unpaid', p_method,
    v_subtotal, v_ship, v_discount, v_total,
    p_coupon_code, case when p_coupon_code is not null then v_expires end,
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

  -- chỉ xóa đúng các dòng đã vào đơn
  delete from public.cart_items c
   using jsonb_to_recordset(v_snapshot) as s(cart_id bigint)
   where c.id = s.cart_id and c.user_id = v_uid;

  return query select v_order_id, v_code, v_total, v_subtotal, v_ship, v_discount, v_vnpay_available;
end $function$
;

revoke all on function public.prepare_checkout(bigint, public.payment_method, text, text, boolean)
  from public, anon, authenticated, service_role;

insert into public.coupons (code, type, percent_off, amount_off_vnd, min_order_vnd, max_discount_vnd, starts_at, ends_at, usage_limit)
values
  ('FREESHIP',  'freeship', null, null,  0, null,  '2026-12-01 00:00:00+07', '2027-04-01 00:00:00+07', 500),
  ('GIAM20K',   'fixed',    null, 20000, 0, null,  '2026-12-01 00:00:00+07', '2027-04-01 00:00:00+07', 300),
  ('CHAOBAN5',  'percent',  5,    null,  0, 50000, '2026-12-01 00:00:00+07', '2027-04-01 00:00:00+07', 300),
  ('MYKONOS15', 'percent',  15,   null,  0, 150000,'2026-12-01 00:00:00+07', '2027-04-01 00:00:00+07', 100)
on conflict (code) do nothing;

-- Hậu kiểm: hàm có nhánh freeship và vẫn lọc selected; đủ 4 mã.
do $$
declare v_def text := pg_get_functiondef(
  'public.prepare_checkout(bigint,public.payment_method,text,text,boolean)'::regprocedure);
begin
  if position('c.selected' in v_def) = 0 or position('freeship' in v_def) = 0 then
    raise exception 'PREPARE_CHECKOUT_SAI';
  end if;
  if (select count(*) from public.coupons
       where code in ('FREESHIP','GIAM20K','CHAOBAN5','MYKONOS15')) <> 4 then
    raise exception 'MA_GIAM_GIA_THIEU';
  end if;
end $$;

commit;
