create table public.wishlists (
  user_id uuid not null references auth.users(id) on delete cascade,
  product_id bigint not null references public.products(id) on delete cascade,
  created_at timestamptz not null default now(),
  primary key (user_id, product_id)
);

alter table public.wishlists enable row level security;

create policy wishlists_select_own on public.wishlists for select to authenticated
  using ((select auth.uid()) = user_id);

create policy wishlists_insert_own on public.wishlists for insert to authenticated
  with check ((select auth.uid()) = user_id);

create policy wishlists_delete_own on public.wishlists for delete to authenticated
  using ((select auth.uid()) = user_id);

revoke all on public.wishlists from public, anon, authenticated;
grant select, insert, delete on public.wishlists to authenticated;
