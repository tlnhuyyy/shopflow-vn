-- =====================================================================
-- Cho admin xem danh sách tài khoản đăng ký.
--
-- Hàm SECURITY DEFINER đọc email trong auth.users và kiểm tra is_admin()
-- ngay trong thân hàm. Quyền EXECUTE chỉ cho phép gọi, còn dữ liệu chỉ trả cho admin.
--
-- Chỉ trả các cột cần cho quản lý: email, tên, số điện thoại, vai trò, thời
-- điểm đăng ký, đã xác nhận email chưa, lần đăng nhập gần nhất. Không trả mật
-- khẩu băm, token, metadata thô.
-- =====================================================================
begin;

create or replace function public.admin_list_accounts()
returns table (
  id uuid,
  email text,
  full_name text,
  phone text,
  role public.user_role,
  created_at timestamptz,
  email_confirmed_at timestamptz,
  last_sign_in_at timestamptz
)
language plpgsql
stable
security definer
set search_path = pg_catalog, public, pg_temp
as $$
begin
  if not public.is_admin() then
    raise exception 'ADMIN_ONLY' using errcode = '42501';
  end if;

  return query
  select u.id,
         u.email::text,
         p.full_name,
         p.phone,
         coalesce(p.role, 'customer'::public.user_role),
         u.created_at,
         u.email_confirmed_at,
         u.last_sign_in_at
  from auth.users u
  left join public.profiles p on p.id = u.id
  where u.deleted_at is null
  order by u.created_at desc;
end;
$$;

revoke all on function public.admin_list_accounts() from public, anon, authenticated;
grant execute on function public.admin_list_accounts() to authenticated;

commit;
