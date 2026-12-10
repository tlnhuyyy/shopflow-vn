-- Xóa bảng payment_credentials của PayHere.
-- Khóa VNPay được cấu hình qua biến môi trường của Edge Functions.
drop table if exists public.payment_credentials cascade;
