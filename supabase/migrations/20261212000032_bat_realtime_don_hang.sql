-- Bật Realtime cho hai bảng app đang lắng nghe: orders (trạng thái đơn) và
-- order_status_history (dòng thời gian của đơn). Realtime vẫn đi qua RLS nên
-- khách chỉ nhận thay đổi của đơn mình. Viết dạng kiểm tra trước để chạy lại không lỗi.

do $$
begin
  if not exists (
    select 1 from pg_publication_tables
    where pubname = 'supabase_realtime' and schemaname = 'public' and tablename = 'orders'
  ) then
    alter publication supabase_realtime add table public.orders;
  end if;

  if not exists (
    select 1 from pg_publication_tables
    where pubname = 'supabase_realtime' and schemaname = 'public' and tablename = 'order_status_history'
  ) then
    alter publication supabase_realtime add table public.order_status_history;
  end if;
end
$$;
