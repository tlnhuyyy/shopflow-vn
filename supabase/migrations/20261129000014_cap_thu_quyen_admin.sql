-- Ai duoc goi: role so huu ham (SQL Editor cua chu du an) va backend
-- service_role. Ke ca admin trong ung dung (role authenticated) KHONG duoc goi.
-- An toan: giong set_profile_role o migration 0001, quyen nam o EXECUTE ACL;
-- thu hoi ca PUBLIC/anon/authenticated, chi cap lai cho service_role.
-- Khong chi dung is_admin(): can cap duoc admin dau tien khi chua co admin.
-- SECURITY DEFINER + search_path co dinh; delegate viec doi role cho ham cu.
-- Email la tham so luc chay, khong luu danh tinh ca nhan trong migration.
-- Chi tao ham, KHONG tu cap/thu quyen cho bat ky tai khoan nao khi db push.
--
-- Sau khi db push, chu du an chay trong Supabase SQL Editor (role postgres).
-- Thay <DIEN_EMAIL_DA_DANG_KY> bang email tai khoan da co auth.users/profiles:
-- select public.set_profile_role_by_email('<DIEN_EMAIL_DA_DANG_KY>', 'admin');
-- Thu quyen: doi doi so thu hai thanh 'customer'.
-- Khong dua service_role key vao Flutter hay GitHub.
-- CLI tu boc migration trong transaction; chay tay thi tu boc begin/commit.

create or replace function public.set_profile_role_by_email(
  p_email text,
  p_role public.user_role
) returns uuid
language plpgsql security definer
set search_path = pg_catalog, public, pg_temp
as $$
declare
  v_user_id uuid;
begin
  if p_email is null or btrim(p_email) = '' then
    raise exception 'EMAIL_REQUIRED';
  end if;
  if p_role is null then
    raise exception 'ROLE_REQUIRED';
  end if;

  -- STRICT tu choi ca khong tim thay lan email trung khi bo qua hoa/thuong.
  -- Khong tu tao profile; set_profile_role se bao PROFILE_NOT_FOUND neu thieu.
  begin
    select u.id into strict v_user_id
      from auth.users u
     where lower(u.email) = lower(btrim(p_email));
  exception
    when no_data_found then raise exception 'USER_NOT_FOUND';
    when too_many_rows then raise exception 'EMAIL_AMBIGUOUS';
  end;

  perform public.set_profile_role(v_user_id, p_role);
  return v_user_id;
end;
$$;

revoke execute on function public.set_profile_role_by_email(text, public.user_role)
  from public, anon, authenticated, service_role;
grant execute on function public.set_profile_role_by_email(text, public.user_role)
  to service_role;
