begin;

-- Supabase installs pg_cron into pg_catalog and exposes its API in schema cron.
-- https://supabase.com/docs/guides/cron/install
-- If the host blocks CREATE EXTENSION, enable pg_cron manually first in
-- Dashboard > Integrations > Cron. Without that, this migration can fail;
-- do not swallow the error and pretend the expiration job was installed.
create extension if not exists pg_cron with schema pg_catalog;

-- Replay safely: replace any jobs with this name, never accumulate duplicates.
do $$
declare v_job bigint;
begin
  for v_job in select jobid from cron.job where jobname = 'huy_don_het_han'
  loop
    perform cron.unschedule(v_job);
  end loop;
  -- One minute keeps normal cancellation delay below about 60 seconds, with
  -- modest DB load. Delays/outages can take longer; the RPC is idempotent and
  -- uses FOR UPDATE SKIP LOCKED. Runs as the migration's DB role (postgres).
  perform cron.schedule('huy_don_het_han', '* * * * *',
    'select public.cancel_expired_orders();');
end $$;

-- Cancellation is NOT proof that money was never taken. Open reconciliations
-- must remain open until a verified gateway outcome resolves them.
commit;
