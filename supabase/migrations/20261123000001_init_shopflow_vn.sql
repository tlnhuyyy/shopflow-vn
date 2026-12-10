-- Lược đồ khởi tạo ShopFlow VN gồm bảng, kiểu dữ liệu, RPC, RLS và phân quyền.
-- DDL khởi tạo cho dự án Supabase mới, chạy bằng cùng role sở hữu bảng và hàm.
-- Nạp danh mục vùng cùng biểu phí trước khi mở checkout và lập lịch hủy đơn.
--
-- Việc đối soát và hoàn tiền thật thuộc backend. Backend phải xác minh chữ ký
-- VNPay trước khi gọi confirm_payment và xác minh chủ đơn trước khi tạo lần thử.
-- Mã vùng xác định phí theo vùng khai báo. Cần đối chiếu số nhà/đường khi giao.
-- Tác vụ ghi trực tiếp của backend phải tuân thủ cùng thứ tự khóa với RPC.
-- =====================================================================

-- DDL và quyền EXECUTE phải được cập nhật trong cùng một giao dịch.
-- `supabase db push` tự bọc mỗi migration trong một giao dịch. Nếu file gọi
-- `commit;` sớm, DDL có thể được lưu trước khi CLI ghi lịch sử migration.
-- Khi chạy tay trong SQL Editor, hãy tự bọc `begin; ... commit;` bên ngoài.
set local search_path = pg_catalog, public, pg_temp;

-- Extension phải nằm ở schema xác định
create schema if not exists extensions;
create extension if not exists pg_trgm  with schema extensions;
create extension if not exists unaccent with schema extensions;

-- unaccent() là STABLE. Dùng cột thường và trigger để có thể cập nhật
-- lại toàn bảng khi đổi quy tắc bỏ dấu.
create or replace function public.vn_normalize(txt text)
returns text language sql stable parallel safe as $$
  select lower(extensions.unaccent('extensions.unaccent'::regdictionary, coalesce(txt, '')))
$$;

-- ---------------------------------------------------------------------
-- 1. người dùng & địa chỉ
-- ---------------------------------------------------------------------
create type public.user_role as enum ('customer', 'admin');

create table public.profiles (
  id          uuid primary key references auth.users(id) on delete cascade,
  full_name   text,
  phone       text,
  avatar_url  text,
  role        user_role not null default 'customer',
  created_at  timestamptz not null default now()
);

-- Lớp bảo vệ bổ sung cho ACL. SQL Editor và RPC SECURITY DEFINER chạy
-- bằng role sở hữu bảng; vai trò API chỉ được đổi role qua RPC backend.
create or replace function public.trg_guard_profile_role()
returns trigger language plpgsql set search_path = pg_catalog, public, pg_temp as $$
begin
  if current_user in ('anon', 'authenticated', 'service_role') then
    if tg_op = 'INSERT' then
      if new.role is distinct from 'customer'::public.user_role then
        raise exception 'PROFILE_ROLE_CHANGE_FORBIDDEN';
      end if;
    elsif new.role is distinct from old.role then
      raise exception 'PROFILE_ROLE_CHANGE_FORBIDDEN';
    end if;
  end if;
  return new;
end $$;

create trigger trg_guard_profile_role
  before insert or update of role on public.profiles
  for each row execute function public.trg_guard_profile_role();


-- Quyền đổi vai trò nằm ở ACL của RPC dành riêng cho backend.
create or replace function public.set_profile_role(p_user_id uuid, p_role public.user_role)
returns void language plpgsql security definer set search_path = pg_catalog, public, pg_temp as $$
begin
  if p_role is null then raise exception 'ROLE_REQUIRED'; end if;
  update public.profiles set role = p_role where id = p_user_id;
  if not found then raise exception 'PROFILE_NOT_FOUND'; end if;
end $$;

-- ánh xạ mã phường/xã duy nhất tới mã và tên vùng do máy chủ quản lý.
-- Với danh mục hành chính hai cấp, nạp mã và tên huyện rỗng nhất quán.
create table public.shipping_areas (
  ward_code     text primary key,
  ward_name     text not null,
  district_code text not null,
  district_name text not null,
  province_code text not null,
  province_name text not null
);

create table public.addresses (
  id            bigserial primary key,
  user_id       uuid not null references public.profiles(id) on delete cascade,
  receiver_name text not null,
  phone         text not null,
  province_code text not null,
  province_name text not null,
  district_code text not null,
  district_name text not null,
  ward_code     text not null,
  ward_name     text not null,
  street        text not null,
  is_default    boolean not null default false,
  created_at    timestamptz not null default now()
);
create index on public.addresses (user_id);
create unique index addresses_one_default_per_user
  on public.addresses (user_id) where is_default;

-- Đổi địa chỉ mặc định phải bỏ cờ cũ trước, trong cùng giao dịch,
-- nếu không sẽ vi phạm partial unique index ở trên.
create or replace function public.set_default_address(p_address_id bigint)
returns void language plpgsql security definer set search_path = pg_catalog, public, pg_temp as $$
declare v_uid uuid := auth.uid();
begin
  if v_uid is null then raise exception 'UNAUTHENTICATED'; end if;
  perform pg_advisory_xact_lock(hashtextextended(v_uid::text, 0));
  -- khóa địa chỉ đích trước khi bỏ mặc định hiện tại.
  perform 1 from public.addresses
   where id = p_address_id and user_id = v_uid for update;
  if not found then raise exception 'ADDRESS_NOT_FOUND'; end if;
  update public.addresses set is_default = false
   where user_id = v_uid and is_default and id <> p_address_id;
  update public.addresses set is_default = true
   where id = p_address_id and user_id = v_uid;
end $$;

-- ---------------------------------------------------------------------
-- 2. danh mục sản phẩm (+ tìm kiếm tiếng việt)
-- ---------------------------------------------------------------------
create table public.brands (
  id bigserial primary key,
  name text not null unique,
  logo_url text
);

create table public.categories (
  id bigserial primary key,
  name text not null,
  parent_id bigint references public.categories(id) on delete set null,
  image_url text
);

create table public.products (
  id             bigserial primary key,
  sku            text unique,
  title          text not null,
  description    text,
  brand_id       bigint references public.brands(id) on delete set null,
  category_id    bigint references public.categories(id) on delete set null,
  price_vnd      bigint not null check (price_vnd >= 0),
  sale_price_vnd bigint check (sale_price_vnd >= 0),
  stock          integer not null default 0 check (stock >= 0),
  thumbnail_url  text,
  images         jsonb not null default '[]'::jsonb,
  -- không xóa sản phẩm, vô hiệu hóa. Xóa làm IPN bỏ qua dòng hàng.
  is_active      boolean not null default true,
  -- sản phẩm này chỉ bán theo biến thể khi bật cờ.
  requires_variation boolean not null default false,
  created_at     timestamptz not null default now(),
  -- cột thường, do trigger cập nhật
  search_text    text not null default ''
);

create or replace function public.trg_products_search()
returns trigger language plpgsql set search_path = pg_catalog, public, pg_temp as $$
begin
  new.search_text := public.vn_normalize(coalesce(new.title,'') || ' ' || coalesce(new.description,''));
  return new;
end $$;

create trigger trg_products_search_bi
  before insert or update of title, description on public.products
  for each row execute function public.trg_products_search();

create index products_search_trgm on public.products using gin (search_text extensions.gin_trgm_ops);
create index on public.products (category_id);
create index on public.products (brand_id);

create table public.product_variations (
  id          bigserial primary key,
  product_id  bigint not null references public.products(id) on delete cascade,
  label       text not null,
  attributes  jsonb not null default '{}'::jsonb,
  price_vnd   bigint not null check (price_vnd >= 0),
  stock       integer not null default 0 check (stock >= 0),
  -- cho phép khóa ngoại tổ hợp (id, product_id) ở nơi khác,
  -- Để không lấy được biến thể của sản phẩm khác.
  constraint uq_variation_product unique (id, product_id)
);
create index on public.product_variations (product_id);

-- ---------------------------------------------------------------------
-- 3. giỏ hàng trên server
-- ---------------------------------------------------------------------
create table public.cart_items (
  id           bigserial primary key,
  user_id      uuid not null references public.profiles(id) on delete cascade,
  product_id   bigint not null references public.products(id) on delete cascade,
  variation_id bigint,
  quantity     integer not null check (quantity > 0 and quantity <= 999),
  added_at     timestamptz not null default now(),
  -- Biến thể bắt buộc thuộc đúng sản phẩm của dòng giỏ này
  constraint fk_cart_variation
    foreign key (variation_id, product_id)
    references public.product_variations (id, product_id) on delete cascade
);
create unique index cart_items_unique_line
  on public.cart_items (user_id, product_id, coalesce(variation_id, -1));

-- ---------------------------------------------------------------------
-- 4. khuyến mãi & phí vận chuyển
-- ---------------------------------------------------------------------
create type public.discount_type as enum ('percent', 'fixed');

create table public.coupons (
  code              text primary key,
  type              discount_type not null,
  -- tiền là bigint, và chặn mọi miền giá trị vô lý ở tầng DB
  percent_off       integer,
  amount_off_vnd    bigint,
  min_order_vnd     bigint not null default 0 check (min_order_vnd >= 0),
  max_discount_vnd  bigint check (max_discount_vnd > 0),
  starts_at         timestamptz not null default now(),
  ends_at           timestamptz not null,
  usage_limit       bigint check (usage_limit > 0),
  -- Chỉ đếm lượt đã chốt. Lượt giữ có hạn nằm trên đơn.
  used_count        bigint not null default 0 check (used_count >= 0),
  is_active         boolean not null default true,
  check (ends_at > starts_at),
  check (
    (type = 'percent' and percent_off is not null and percent_off between 1 and 100 and amount_off_vnd is null)
    or
    (type = 'fixed'   and amount_off_vnd is not null and amount_off_vnd > 0 and percent_off is null)
  ),
  check (usage_limit is null or used_count <= usage_limit)
);

create table public.shipping_fees (
  province_code text primary key,
  province_name text not null,
  fee_vnd       bigint not null check (fee_vnd >= 0)
);

-- ---------------------------------------------------------------------
-- 5. đơn hàng
-- ---------------------------------------------------------------------
create type public.order_status as enum (
  'pending_payment', 'confirmed', 'packing', 'shipping',
  'delivered', 'completed', 'cancelled', 'paid_out_of_stock'
);
create type public.payment_status_t as enum ('unpaid', 'paid', 'failed', 'refunded');
create type public.payment_method  as enum ('cod', 'vnpay');

create sequence public.order_code_seq;

create table public.orders (
  id               bigserial primary key,
  order_code       text not null unique,
  user_id          uuid not null references public.profiles(id) on delete restrict,
  status           order_status     not null default 'pending_payment',
  payment_status   payment_status_t not null default 'unpaid',
  method           payment_method   not null,
  subtotal_vnd     bigint not null check (subtotal_vnd >= 0),
  shipping_fee_vnd bigint not null default 0 check (shipping_fee_vnd >= 0),
  discount_vnd     bigint not null default 0 check (discount_vnd >= 0),
  total_vnd        bigint not null check (total_vnd >= 0),
  coupon_code      text references public.coupons(code) on delete restrict,
  -- hạn giữ bất biến, giữ tối đa một lượt cho mỗi khách.
  coupon_hold_until timestamptz,
  coupon_redeemed  boolean not null default false,
  -- cờ giải phóng bảo vệ cả lượt đang giữ lẫn lượt đã chốt.
  coupon_released  boolean not null default false,
  shipping_address jsonb not null,
  note             text,
  -- cờ đối soát tiền cho đơn thiếu hàng hoặc khoản thu cần hoàn
  requires_manual_review boolean not null default false,
  manual_review_reason   text,
  -- Kho chỉ được cấp đúng một lần cho mỗi đơn
  stock_allocated  boolean not null default false,
  expires_at       timestamptz,
  created_at       timestamptz not null default now(),
  updated_at       timestamptz not null default now(),
  constraint orders_total_consistent
    check (total_vnd = subtotal_vnd::numeric + shipping_fee_vnd - discount_vnd),
  constraint orders_coupon_hold_consistent
    check ((coupon_code is null) = (coupon_hold_until is null)
           and (not coupon_redeemed or coupon_code is not null)),
  -- Ràng buộc yêu cầu tổng tiền dương cho đơn VNPay.
  constraint orders_vnpay_needs_amount
    check (method <> 'vnpay' or total_vnd > 0)
);
create index on public.orders (user_id, created_at desc);
create index on public.orders (status) where status = 'pending_payment';
create index on public.orders (requires_manual_review) where requires_manual_review;
create index orders_coupon_hold_by_code on public.orders (coupon_code, coupon_hold_until)
  where not coupon_redeemed and not coupon_released;
create index orders_coupon_hold_by_customer on public.orders (user_id, coupon_hold_until)
  where coupon_code is not null and not coupon_redeemed and not coupon_released;

create table public.order_items (
  id              bigserial primary key,
  order_id        bigint not null references public.orders(id) on delete cascade,
  -- Lưu khóa tồn kho cả sau khi ngừng bán.
  product_id      bigint not null references public.products(id) on delete restrict,
  variation_id    bigint,
  product_name    text not null,
  variation_label text,
  unit_price_vnd  bigint not null check (unit_price_vnd >= 0),
  quantity        integer not null check (quantity > 0),
  line_total_vnd  bigint not null check (line_total_vnd >= 0),
  constraint order_items_line_total
    check (line_total_vnd = unit_price_vnd::numeric * quantity),
  check (variation_id is null or product_id is not null),
  constraint fk_item_variation
    foreign key (variation_id, product_id)
    references public.product_variations (id, product_id) on delete restrict
);
create index on public.order_items (order_id);
create index on public.order_items (product_id);

-- ---------------------------------------------------------------------
-- 6. thanh toán
-- ---------------------------------------------------------------------
create type public.payment_attempt_status as enum ('pending', 'success', 'failed', 'cancelled');

-- mã lần thử duy nhất, không phụ thuộc đồng hồ.
create sequence public.payment_txn_ref_seq;

create table public.payments (
  id                 bigserial primary key,
  order_id           bigint not null references public.orders(id) on delete cascade,
  gateway            payment_method not null,
  txn_ref            text not null unique,
  amount_vnd         bigint not null check (amount_vnd > 0),
  status             payment_attempt_status not null default 'pending',
  vnp_transaction_no text,
  response_code      text,
  transaction_status text,
  bank_code          text,
  paid_at            timestamptz,
  raw_response       jsonb,
  created_at         timestamptz not null default now()
);
create index on public.payments (order_id, created_at desc);
-- Mỗi đơn chỉ có tối đa một lần thử đang chờ
create unique index payments_one_pending_per_order
  on public.payments (order_id) where status = 'pending';

-- ---------------------------------------------------------------------
-- 7. Lịch sử trạng thái và người thực hiện
-- ---------------------------------------------------------------------
create table public.order_status_history (
  id          bigserial primary key,
  order_id    bigint not null references public.orders(id) on delete cascade,
  from_status order_status,
  to_status   order_status not null,
  changed_by  uuid references public.profiles(id) on delete set null,
  note        text,
  created_at  timestamptz not null default now()
);
create index on public.order_status_history (order_id, created_at);

-- =====================================================================
-- Hàm nghiệp vụ
-- =====================================================================

-- ---------------------------------------------------------------------
-- place_order
-- Không nhận user_id. Lấy từ auth.uid().
-- Khóa theo người dùng + snapshot giỏ một lần, chỉ xóa đúng các dòng
--       đã đưa vào đơn.
-- giữ lượt coupon và ghi cờ để trả lại được khi đơn bị hủy.
-- order_code dùng sequence RIÊNG, không tiêu sequence của id, và
--       không cắt số khi vượt 5 chữ số.
-- tính tiền trung gian bằng numeric rồi mới ép bigint.
-- Không trừ kho ở đây.
-- ---------------------------------------------------------------------
create or replace function public.place_order(
  p_address_id  bigint,
  p_method      payment_method,
  p_coupon_code text default null,
  p_note        text default null
) returns table (order_id bigint, order_code text, total_vnd bigint)
language plpgsql security definer set search_path = pg_catalog, public, pg_temp as $$
declare
  v_uid      uuid := auth.uid();
  v_addr     public.addresses;
  v_area     record;
  v_snapshot jsonb;
  v_shipping_address jsonb;
  v_missing_variation boolean;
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
           p.requires_variation
      from public.cart_items c
      join public.products p on p.id = c.product_id
      left join public.product_variations v on v.id = c.variation_id
     where c.user_id = v_uid and p.is_active
     order by c.id for update of c
  )
  select jsonb_agg(to_jsonb(s) order by s.cart_id),
         sum(s.unit_price_vnd::numeric * s.quantity),
         bool_or(s.requires_variation and s.variation_id is null)
    into v_snapshot, v_calc, v_missing_variation
    from snapshot s;

  if v_snapshot is null then raise exception 'CART_EMPTY'; end if;
  -- từ chối cả checkout nếu có dòng thiếu biến thể bắt buộc.
  if v_missing_variation then raise exception 'VARIATION_REQUIRED'; end if;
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
    update public.profiles set full_name = full_name where id = v_uid;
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
    update public.coupons set used_count = used_count where code = v_coupon.code;
  end if;

  -- kiểm miền kết quả trước khi ép về bigint, kể cả phí rất lớn.
  v_calc := v_subtotal::numeric + v_ship - v_discount;
  if v_calc < 0 or v_calc > 9223372036854775807::numeric then
    raise exception 'ORDER_TOTAL_TOO_LARGE';
  end if;
  v_total := v_calc::bigint;
  if p_method = 'vnpay' and v_total <= 0 then raise exception 'VNPAY_ZERO_AMOUNT'; end if;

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

  return query select v_order_id, v_code, v_total;
end $$;

-- ---------------------------------------------------------------------
-- create_payment_attempt
-- Tạo bản ghi trong payments để đối chiếu theo txn_ref khi nhận IPN.
-- Hàm này do Edge Function create-payment gọi bằng service_role.
-- ---------------------------------------------------------------------
create or replace function public.create_payment_attempt(p_order_id bigint)
returns table (txn_ref text, amount_vnd bigint)
language plpgsql security definer set search_path = pg_catalog, public, pg_temp as $$
declare v_o public.orders; v_ref text;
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
  select p.txn_ref into v_ref from public.payments p
   where p.order_id = p_order_id and p.status = 'pending' for update;
  if found then
    return query select v_ref, v_o.total_vnd;
    return;
  end if;

  v_ref := 'VP' || nextval('public.payment_txn_ref_seq')::text;
  insert into public.payments (order_id, gateway, txn_ref, amount_vnd, status)
    values (p_order_id, 'vnpay', v_ref, v_o.total_vnd, 'pending');

  -- hạn giữ gốc không được gia hạn khi thử thanh toán lại.
  update public.orders
     set expires_at = coalesce(v_o.coupon_hold_until, clock_timestamp() + interval '30 minutes'),
         updated_at = now()
   where id = p_order_id;

  return query select v_ref, v_o.total_vnd;
end $$;

-- Cấp và hoàn kho dùng cùng một hàm, không dùng bảng tạm.
-- Thứ tự khóa: đơn, lần thử thanh toán (nếu có), coupon (nếu cần ghi),
-- rồi biến thể theo id tăng dần, cuối cùng sản phẩm gốc theo id tăng dần.
-- Chỉ gọi khi đã khóa đơn. Dùng NO KEY UPDATE để tương thích khóa kiểm tra FK.
create or replace function public.adjust_order_stock(p_order_id bigint, p_restore boolean)
returns boolean language plpgsql set search_path = pg_catalog, public, pg_temp as $$
declare
  r record;
  v_stock integer;
  v_direction integer := case when p_restore then 1 else -1 end;
  v_has_items boolean := false;
begin
  for r in
    select oi.variation_id,
           case when oi.variation_id is null then oi.product_id end as product_id,
           sum(oi.quantity) as qty
      from public.order_items oi where oi.order_id = p_order_id
     group by 1, 2
     order by (oi.variation_id is null), oi.variation_id, 2
  loop
    v_has_items := true;
    if r.variation_id is not null then
      select stock into v_stock from public.product_variations
       where id = r.variation_id for no key update;
    else
      select stock into v_stock from public.products
       where id = r.product_id for no key update;
    end if;
    if not found then raise exception 'STOCK_KEY_MISSING'; end if;
    if not p_restore and r.qty > v_stock then return false; end if;
    if p_restore and r.qty > 2147483647::bigint - v_stock then
      raise exception 'STOCK_LIMIT_EXCEEDED';
    end if;
  end loop;
  if not v_has_items then
    if p_restore then raise exception 'ORDER_ITEMS_MISSING'; end if;
    return false;
  end if;

  -- mỗi UPDATE nhận đúng một tổng cho mỗi dòng tồn kho đã khóa.
  update public.product_variations v set stock = v.stock + v_direction * n.qty
    from (
      select oi.variation_id, sum(oi.quantity) as qty
        from public.order_items oi
       where oi.order_id = p_order_id and oi.variation_id is not null
       group by oi.variation_id
    ) n where v.id = n.variation_id;
  update public.products p set stock = p.stock + v_direction * n.qty
    from (
      select oi.product_id, sum(oi.quantity) as qty
        from public.order_items oi
       where oi.order_id = p_order_id and oi.variation_id is null
       group by oi.product_id
    ) n where p.id = n.product_id;
  return true;
end $$;

-- Chuyển lượt giữ còn hạn thành lượt đã dùng.
-- Đơn đã khóa trước khi gọi. Khóa coupon trước khi kiểm lại hạn bằng đồng hồ thực.
create or replace function public.redeem_order_coupon(p_order public.orders)
returns boolean language plpgsql set search_path = pg_catalog, public, pg_temp as $$
begin
  if p_order.coupon_code is null then return true; end if;
  if p_order.coupon_released then return false; end if;
  if p_order.coupon_redeemed then return true; end if;

  perform 1 from public.coupons where code = p_order.coupon_code for no key update;
  if not found or p_order.coupon_hold_until <= clock_timestamp() then return false; end if;

  update public.coupons
     set used_count = used_count + 1
   where code = p_order.coupon_code
     and used_count < coalesce(usage_limit, 9223372036854775807::bigint);
  if not found then return false; end if;

  update public.orders set coupon_redeemed = true where id = p_order.id;
  return true;
end $$;

-- ---------------------------------------------------------------------
-- Ghi nhận mỗi khoản thanh toán một lần và chỉ cấp hàng một lần cho mỗi đơn.
-- kiểm cả response_code và transaction_status phải '00', amount NOT NULL
-- orders.stock_allocated ngăn trừ kho hai lần khi đơn có hai txn_ref.
-- Cộng dồn quantity theo sản phẩm/biến thể trước khi kiểm và trừ
-- khóa dòng tồn kho theo thứ tự cố định rồi mới kiểm, trong cùng khóa
-- IPN đến muộn không mở lại đơn đã hủy
-- ghi nhận khoản thu và chuyển sang paid_out_of_stock nếu hết hàng.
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

  -- tra khóa ngoại trước, khóa đơn rồi đọc lại và khóa lần thử.
  select p.order_id into v_order_id from public.payments p where p.txn_ref = p_txn_ref;
  if not found then return 'unknown_txn_ref'; end if;
  select * into v_order from public.orders where id = v_order_id for update;
  if not found then return 'unknown_txn_ref'; end if;
  select * into v_pay from public.payments
   where txn_ref = p_txn_ref and order_id = v_order_id for update;
  if not found then return 'unknown_txn_ref'; end if;
  if v_pay.status = 'success' then return 'already_processed'; end if;

  -- chỉ '00'/'00' mới là thành công
  if p_response_code is distinct from '00' or p_transaction_status is distinct from '00' then
    update public.payments
       set status = 'failed', response_code = p_response_code,
           transaction_status = p_transaction_status, raw_response = p_raw
     where id = v_pay.id;
    return 'gateway_declined';
  end if;

  -- Số tiền phải khớp cả đơn cả lần thử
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

-- ---------------------------------------------------------------------
-- Trả lượt dùng mã một lần khi đơn bị hủy.
-- ---------------------------------------------------------------------
create or replace function public.release_coupon_hold(p_order_id bigint)
returns void language plpgsql security definer set search_path = pg_catalog, public, pg_temp as $$
declare v_code text;
begin
  update public.orders set coupon_released = true
   where id = p_order_id and coupon_code is not null and not coupon_released
   returning case when coupon_redeemed then coupon_code end into v_code;
  -- Không khớp dòng hoặc chỉ giữ chỗ thì không giảm lượt đã dùng.
  if v_code is not null then
    update public.coupons
       set used_count = used_count - 1
     where code = v_code and used_count > 0;
    if not found then raise exception 'COUPON_COUNTER_INCONSISTENT'; end if;
  end if;
end $$;

-- ---------------------------------------------------------------------
-- ROW_COUNT có kiểu bigint.
-- ---------------------------------------------------------------------
create or replace function public.cancel_expired_orders() returns bigint
language plpgsql security definer set search_path = pg_catalog, public, pg_temp as $$
declare v_n bigint; r record;
begin
  v_n := 0;
  for r in
    select id from public.orders
     where status = 'pending_payment' and payment_status = 'unpaid'
       and expires_at <= clock_timestamp()
     order by id for update skip locked
  loop
    update public.orders set status = 'cancelled', updated_at = now() where id = r.id;
    insert into public.order_status_history (order_id, from_status, to_status, note)
      values (r.id, 'pending_payment', 'cancelled', 'Tự hủy do quá hạn thanh toán');
    perform public.release_coupon_hold(r.id);
    v_n := v_n + 1;
  end loop;
  return v_n;
end $$;

-- ---------------------------------------------------------------------
-- Xác nhận đơn thanh toán khi nhận hàng.
-- Admin xác nhận đơn COD: kiểm + trừ kho, nhưng payment_status vẫn unpaid
-- (tiền chỉ thu khi giao hàng).
-- ---------------------------------------------------------------------
create or replace function public.confirm_cod_order(p_order_id bigint)
returns text language plpgsql security definer set search_path = pg_catalog, public, pg_temp as $$
declare v_o public.orders;
begin
  if not exists (select 1 from public.profiles where id = auth.uid() and role = 'admin') then
    raise exception 'FORBIDDEN_ADMIN_ONLY';
  end if;

  select * into v_o from public.orders where id = p_order_id for update;
  if not found then raise exception 'ORDER_NOT_FOUND'; end if;
  if v_o.method <> 'cod'               then raise exception 'NOT_A_COD_ORDER'; end if;
  if v_o.status <> 'pending_payment'   then raise exception 'INVALID_STATE'; end if;
  if v_o.stock_allocated               then return 'already_allocated'; end if;

  if v_o.expires_at <= clock_timestamp() then raise exception 'ORDER_EXPIRED'; end if;
  if not public.redeem_order_coupon(v_o) then raise exception 'COUPON_INVALID'; end if;
  -- Thiếu kho rollback cả việc chốt lượt coupon, nếu có.
  if not public.adjust_order_stock(p_order_id, false) then raise exception 'OUT_OF_STOCK'; end if;

  update public.orders
     set status = 'confirmed', stock_allocated = true,
         expires_at = null, updated_at = now()
   where id = p_order_id;

  insert into public.order_status_history (order_id, from_status, to_status, changed_by, note)
    values (p_order_id, 'pending_payment', 'confirmed', auth.uid(), 'Admin xác nhận đơn COD');
  return 'ok';
end $$;

-- admin có thể cấp lại khi có hàng hoặc đóng đơn để chờ hoàn tiền.
-- Chỉ đánh dấu nghiệp vụ. Giữ trạng thái paid cho tới khi backend xác nhận
-- giao dịch hoàn tiền thật và đối soát cả khoản thu trùng, nếu có.
create or replace function public.resolve_paid_out_of_stock(p_order_id bigint, p_action text)
returns text language plpgsql security definer set search_path = pg_catalog, public, pg_temp as $$
declare
  v_o public.orders;
  v_next public.order_status;
  v_note text;
  v_duplicate_charge boolean;
begin
  if not exists (select 1 from public.profiles where id = auth.uid() and role = 'admin') then
    raise exception 'FORBIDDEN_ADMIN_ONLY';
  end if;
  if p_action is null or p_action not in ('retry_stock', 'request_refund') then
    raise exception 'INVALID_RESOLUTION';
  end if;

  select * into v_o from public.orders where id = p_order_id for update;
  if not found then raise exception 'ORDER_NOT_FOUND'; end if;
  if v_o.status <> 'paid_out_of_stock' or v_o.payment_status <> 'paid' or v_o.stock_allocated then
    raise exception 'INVALID_STATE';
  end if;

  if p_action = 'retry_stock' then
    if not public.adjust_order_stock(p_order_id, false) then return 'out_of_stock'; end if;
    select count(*) > 1 into v_duplicate_charge from public.payments
     where order_id = p_order_id and status = 'success';
    v_next := 'confirmed';
    v_note := 'Admin đã cấp hàng cho đơn đã thu tiền';
    update public.orders
       set status = v_next, stock_allocated = true, updated_at = now(),
           requires_manual_review = v_duplicate_charge,
           manual_review_reason = case when v_duplicate_charge
             then 'Thu tiền nhiều lần cho cùng đơn — cần đối soát và hoàn khoản thu trùng' end
     where id = p_order_id;
  else
    perform public.release_coupon_hold(p_order_id);
    v_next := 'cancelled';
    v_note := 'Admin đánh dấu cần hoàn tiền do thiếu hàng';
    update public.orders
       set status = v_next, requires_manual_review = true,
           manual_review_reason = v_note, updated_at = now()
     where id = p_order_id;
  end if;

  insert into public.order_status_history (order_id, from_status, to_status, changed_by, note)
    values (p_order_id, v_o.status, v_next, auth.uid(), v_note);
  if v_next = 'cancelled' then return 'refund_pending'; end if;
  return 'ok';
end $$;

-- ---------------------------------------------------------------------
-- Từ chối trạng thái mới có giá trị NULL.
-- COD: giao hàng xong thì mới coi là đã thu tiền
-- ---------------------------------------------------------------------
create or replace function public.advance_order_status(
  p_order_id bigint, p_to order_status, p_note text default null
) returns void
language plpgsql security definer set search_path = pg_catalog, public, pg_temp as $$
declare v_o public.orders; v_ok boolean;
begin
  if p_to is null then raise exception 'TARGET_STATUS_NULL'; end if;
  if not exists (select 1 from public.profiles where id = auth.uid() and role = 'admin') then
    raise exception 'FORBIDDEN_ADMIN_ONLY';
  end if;

  select * into v_o from public.orders where id = p_order_id for update;
  if not found then raise exception 'ORDER_NOT_FOUND'; end if;

  v_ok := (v_o.status, p_to) in (
    ('confirmed','packing'), ('packing','shipping'), ('shipping','delivered'),
    ('delivered','completed'),
    ('pending_payment','cancelled'), ('confirmed','cancelled'), ('packing','cancelled')
  );
  -- mọi kết quả khác TRUE đều bị từ chối, kể cả NULL
  if v_ok is not true then
    raise exception 'INVALID_TRANSITION_%_TO_%', v_o.status, p_to;
  end if;

  if p_to = 'cancelled' then
    -- Xử lý coupon trước rồi hoàn tồn kho đã cấp qua cùng hàm.
    perform public.release_coupon_hold(p_order_id);
    if v_o.stock_allocated then
      perform public.adjust_order_stock(p_order_id, true);
      update public.orders set stock_allocated = false where id = p_order_id;
    end if;
    if v_o.payment_status = 'paid' then
      update public.orders
         set requires_manual_review = true,
             manual_review_reason = 'Hủy đơn đã thanh toán — cần hoàn tiền'
       where id = p_order_id;
    end if;
  end if;

  update public.orders set status = p_to, updated_at = now() where id = p_order_id;

  -- Ghi nhận đã thu tiền COD khi giao hàng thành công.
  if p_to = 'delivered' and v_o.method = 'cod' then
    update public.orders set payment_status = 'paid' where id = p_order_id;
  end if;

  insert into public.order_status_history (order_id, from_status, to_status, changed_by, note)
    values (p_order_id, v_o.status, p_to, auth.uid(), p_note);
end $$;

-- =====================================================================
-- RLS & quyền thực thi
-- =====================================================================

-- Bật RLS cho bảng danh mục vì backend dùng products để tính giá.
alter table public.profiles             enable row level security;
alter table public.addresses            enable row level security;
alter table public.cart_items           enable row level security;
alter table public.orders               enable row level security;
alter table public.order_items          enable row level security;
alter table public.payments             enable row level security;
alter table public.order_status_history enable row level security;
alter table public.brands               enable row level security;
alter table public.categories           enable row level security;
alter table public.products             enable row level security;
alter table public.product_variations   enable row level security;
alter table public.coupons              enable row level security;
alter table public.shipping_fees        enable row level security;
alter table public.shipping_areas       enable row level security;

create or replace function public.is_admin() returns boolean
language sql stable security definer set search_path = pg_catalog, public, pg_temp as $$
  select exists (select 1 from public.profiles where id = auth.uid() and role = 'admin')
$$;

-- policy công khai không gọi is_admin(). RLS của sản phẩm cha quyết định
-- quyền đọc biến thể, kể cả trường hợp admin xem danh mục đang ẩn.
create policy cat_read on public.categories for select to anon, authenticated using (true);
create policy brand_read on public.brands for select to anon, authenticated using (true);
create policy prod_read on public.products for select to anon, authenticated using (is_active);
create policy prod_admin_read on public.products for select to authenticated using (public.is_admin());
create policy var_read on public.product_variations for select to anon, authenticated using (
  exists (select 1 from public.products p where p.id = product_variations.product_id)
);
create policy ship_read on public.shipping_fees for select to anon, authenticated using (true);
create policy ship_area_read on public.shipping_areas for select to anon, authenticated using (true);
create policy coup_admin on public.coupons for select to authenticated using (public.is_admin());

create policy p_self on public.profiles
  for select to authenticated using (id = auth.uid() or public.is_admin());
create policy p_self_upd on public.profiles
  for update to authenticated using (id = auth.uid()) with check (id = auth.uid());

create policy a_own on public.addresses
  for all to authenticated using (user_id = auth.uid()) with check (user_id = auth.uid());
create policy c_own on public.cart_items
  for all to authenticated using (user_id = auth.uid()) with check (user_id = auth.uid());

-- Đơn, dòng đơn, thanh toán và lịch sử chỉ cấp policy đọc cho client.
create policy o_read on public.orders for select to authenticated using (
  user_id = auth.uid() or public.is_admin());
create policy oi_read on public.order_items for select to authenticated using (exists (
  select 1 from public.orders o where o.id = order_id
    and (o.user_id = auth.uid() or public.is_admin())));
create policy pay_read on public.payments for select to authenticated using (exists (
  select 1 from public.orders o where o.id = order_id
    and (o.user_id = auth.uid() or public.is_admin())));
create policy osh_read on public.order_status_history for select to authenticated using (exists (
  select 1 from public.orders o where o.id = order_id
    and (o.user_id = auth.uid() or public.is_admin())));

-- hàm is_admin và bảng profiles cùng owner khi bootstrap. Giữ quyền
-- bỏ qua RLS của owner để helper đọc profiles mà không gọi lặp policy.
grant select on public.brands, public.categories, public.products, public.product_variations,
  public.shipping_areas, public.shipping_fees to anon, authenticated;
grant select on public.profiles, public.addresses, public.cart_items, public.coupons,
  public.orders, public.order_items, public.payments, public.order_status_history to authenticated;

-- Gỡ grant cấp bảng trước khi cấp lại theo cột.
-- Backend tạo hồ sơ với vai trò mặc định và đổi role qua set_profile_role.
revoke insert, update on public.profiles from public, anon, authenticated, service_role;
grant update (full_name, phone, avatar_url) on public.profiles to authenticated;
grant insert (id, full_name, phone, avatar_url, created_at) on public.profiles to service_role;
grant update (full_name, phone, avatar_url) on public.profiles to service_role;

-- Client không gán id, sửa chủ dòng hoặc đổi cờ mặc định trực tiếp.
revoke insert, update on public.addresses, public.cart_items from public, anon, authenticated;
grant insert (user_id, receiver_name, phone, province_code, province_name, district_code,
  district_name, ward_code, ward_name, street) on public.addresses to authenticated;
grant update (receiver_name, phone, province_code, province_name, district_code,
  district_name, ward_code, ward_name, street) on public.addresses to authenticated;
grant insert (user_id, product_id, variation_id, quantity) on public.cart_items to authenticated;
grant update (product_id, variation_id, quantity) on public.cart_items to authenticated;
grant delete on public.addresses, public.cart_items to authenticated;
grant usage on sequence public.addresses_id_seq, public.cart_items_id_seq to authenticated;

-- Thu hồi EXECUTE mặc định của PUBLIC và các grant Supabase
-- theo chữ ký từng hàm trước khi commit. REVOKE mặc định theo schema
-- không gỡ được grant mặc định toàn cục của PostgreSQL. Dùng REVOKE
-- từng hàm để tránh đổi default ACL hoặc ảnh hưởng hàm ngoài file.
revoke execute on function public.vn_normalize(text) from public, anon, authenticated, service_role;
revoke execute on function public.trg_guard_profile_role() from public, anon, authenticated, service_role;
revoke execute on function public.set_profile_role(uuid, public.user_role) from public, anon, authenticated, service_role;
revoke execute on function public.set_default_address(bigint) from public, anon, authenticated, service_role;
revoke execute on function public.trg_products_search() from public, anon, authenticated, service_role;
revoke execute on function public.place_order(bigint, public.payment_method, text, text) from public, anon, authenticated, service_role;
revoke execute on function public.create_payment_attempt(bigint) from public, anon, authenticated, service_role;
revoke execute on function public.adjust_order_stock(bigint, boolean) from public, anon, authenticated, service_role;
revoke execute on function public.redeem_order_coupon(public.orders) from public, anon, authenticated, service_role;
revoke execute on function public.confirm_payment(text, bigint, text, text, text, text, jsonb) from public, anon, authenticated, service_role;
revoke execute on function public.release_coupon_hold(bigint) from public, anon, authenticated, service_role;
revoke execute on function public.cancel_expired_orders() from public, anon, authenticated, service_role;
revoke execute on function public.confirm_cod_order(bigint) from public, anon, authenticated, service_role;
revoke execute on function public.resolve_paid_out_of_stock(bigint, text) from public, anon, authenticated, service_role;
revoke execute on function public.advance_order_status(bigint, public.order_status, text) from public, anon, authenticated, service_role;
revoke execute on function public.is_admin() from public, anon, authenticated, service_role;

-- Các RPC quản trị cấp cho authenticated vẫn kiểm tra vai trò trong DB.
grant execute on function public.set_default_address(bigint) to authenticated;
grant execute on function public.place_order(bigint, public.payment_method, text, text) to authenticated;
grant execute on function public.confirm_cod_order(bigint) to authenticated;
grant execute on function public.resolve_paid_out_of_stock(bigint, text) to authenticated;
grant execute on function public.advance_order_status(bigint, public.order_status, text) to authenticated;
grant execute on function public.is_admin() to authenticated;

-- Các RPC thanh toán và đổi vai trò chỉ cấp cho backend.
grant execute on function public.vn_normalize(text) to service_role;
grant execute on function public.set_profile_role(uuid, public.user_role) to service_role;
grant execute on function public.create_payment_attempt(bigint) to service_role;
grant execute on function public.confirm_payment(text, bigint, text, text, text, text, jsonb) to service_role;
grant execute on function public.cancel_expired_orders() to service_role;

-- DDL khởi tạo bỏ thao tác DROP payment_credentials. Gỡ bảng PayHere
-- cũ thuộc migration riêng để xử lý phụ thuộc. Giữ bí mật ký ở Edge Function.

