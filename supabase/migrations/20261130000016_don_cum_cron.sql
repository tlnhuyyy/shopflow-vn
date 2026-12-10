-- =============================================================================
-- Chuẩn hóa lịch pg_cron cho hủy đơn và đối soát VNPay.
-- Bỏ lịch hủy đơn bị trùng, quản lý lịch đối soát qua migration và đọc
-- RECONCILE_SECRET từ Vault khi chạy job.
-- Trước khi áp dụng migration, cấu hình secret trong Vault qua SQL Editor.
--
--   select vault.create_secret('<DAN_RECONCILE_SECRET_VAO_DAY>', 'reconcile_secret');
--
-- Nếu tên đã tồn tại thì cập nhật thay vì tạo mới:
--
--   select vault.update_secret(
--     (select id from vault.secrets where name = 'reconcile_secret'),
--     '<DAN_RECONCILE_SECRET_VAO_DAY>'
--   );
--
-- Giá trị trong Vault phải khớp RECONCILE_SECRET của Edge Functions.
-- Worker trả 403 nếu hai giá trị khác nhau.
--
-- Sau khi đẩy migration, kiểm bằng:
--   select jobid, jobname, schedule, command like '%decrypted_secrets%' as doc_tu_vault
--   from cron.job order by jobid;
-- =============================================================================

create extension if not exists pg_net with schema extensions;

do $$
declare
  v_ref text;
  v_co_vault boolean;
begin
  -- Lấy project ref từ lịch đối soát hiện có. Với dự án chưa có lịch,
  -- bỏ qua bước này và báo cần cấu hình lịch.
  select substring(command from 'https://([a-z0-9]+)\.supabase\.co')
    into v_ref
    from cron.job
   where jobname = 'shopflow-vnpay-reconcile'
   limit 1;

  select exists (select 1 from vault.secrets where name = 'reconcile_secret')
    into v_co_vault;

  -- ---------------------------------------------------------------------------
  -- Bước 1: bỏ job hủy đơn trùng.
  --
  -- Hai job gọi cùng một hàm. Giữ 'shopflow-cancel-expired-orders'
  -- để tên nhất quán với lịch đối soát, xóa 'huy_don_het_han'.
  -- ---------------------------------------------------------------------------
  if exists (select 1 from cron.job where jobname = 'huy_don_het_han') then
    perform cron.unschedule('huy_don_het_han');
    raise notice '0016: da bo job trung huy_don_het_han';
  else
    raise notice '0016: khong co job huy_don_het_han, bo qua';
  end if;

  -- Tạo lịch hủy đơn nếu dự án chưa có.
  if not exists (select 1 from cron.job where jobname = 'shopflow-cancel-expired-orders') then
    perform cron.schedule(
      'shopflow-cancel-expired-orders',
      '* * * * *',
      'select public.cancel_expired_orders();'
    );
    raise notice '0016: da tao job huy don het han';
  end if;

  -- ---------------------------------------------------------------------------
  -- Bước 2: đặt lại lịch đối soát. Lệnh lưu trong cron.job đọc secret
  -- từ Vault khi chạy, nên bảng cron.job chỉ lưu truy vấn.
  --
  -- Job chạy bằng quyền của role đã đặt lịch. Migration chạy bằng role sở hữu
  -- cơ sở dữ liệu nên đọc được vault.decrypted_secrets.
  -- ---------------------------------------------------------------------------
  if v_ref is null then
    raise notice '0016: chua co lich doi soat nao de doc project ref — BO QUA buoc 2. '
                 'Du an dung moi phai tu dat lich mot lan, xem supabase/README.md.';
  elsif not v_co_vault then
    -- Giữ lịch hiện tại nếu chưa lấy được project ref để đặt lịch thay thế.
    raise notice '0016: chua co secret ten reconcile_secret trong Vault — GIU NGUYEN lich cu. '
                 'Chay vault.create_secret roi ap lai migration nay.';
  else
    perform cron.unschedule('shopflow-vnpay-reconcile');
    perform cron.schedule(
      'shopflow-vnpay-reconcile',
      '*/5 * * * *',
      format($job$
        select net.http_post(
          url     := %L,
          headers := jsonb_build_object(
            'x-reconcile-secret',
            (select decrypted_secret from vault.decrypted_secrets where name = 'reconcile_secret')
          )
        );
      $job$, 'https://' || v_ref || '.supabase.co/functions/v1/vnpay-reconcile')
    );
    raise notice '0016: da dung lai lich doi soat, secret doc tu Vault';
  end if;
end $$;
