// Dựng nền Supabase tối thiểu để chạy migration và test hàm trên PGlite.

import { PGlite } from "@electric-sql/pglite";
import { pg_trgm } from "@electric-sql/pglite/contrib/pg_trgm";
import { readFileSync, readdirSync } from "node:fs";
import { join } from "node:path";

export const NEN = `
  create role anon            nologin noinherit;
  create role authenticated   nologin noinherit;
  create role service_role    nologin noinherit bypassrls;
  create role authenticator   noinherit;
  grant anon, authenticated, service_role to authenticator;

  create schema if not exists extensions;
  create schema if not exists auth;
  create schema if not exists storage;

  create table if not exists auth.users (
    id                 uuid primary key default gen_random_uuid(),
    aud                text,
    role               text,
    email              text unique,
    phone              text,
    raw_user_meta_data jsonb default '{}'::jsonb,
    raw_app_meta_data  jsonb default '{}'::jsonb,
    email_confirmed_at timestamptz,
    last_sign_in_at    timestamptz,
    created_at         timestamptz not null default now(),
    updated_at         timestamptz not null default now()
  );

  -- Bản thật đọc 'sub' từ CẢ HAI biến phiên. Bản trước đây của tệp này chỉ đọc một,
  -- nên policy có thể cho kết quả khác thật
  create or replace function auth.uid() returns uuid
    language sql stable
  as $fn$
    select coalesce(
      nullif(current_setting('request.jwt.claim.sub', true), ''),
      nullif(current_setting('request.jwt.claims', true), '')::jsonb ->> 'sub'
    )::uuid;
  $fn$;

  create table if not exists storage.buckets (
    id         text primary key,
    name       text not null,
    owner      uuid,
    public     boolean not null default false,
    created_at timestamptz not null default now(),
    updated_at timestamptz not null default now()
  );
  -- Bản thật CÓ unique index trên name. Thiếu nó thì cổng bỏ qua được lỗi 23505
  -- khi dự án đích đã có bucket trùng tên khác id
  create unique index if not exists bname on storage.buckets (name);

  create table if not exists storage.objects (
    id          uuid primary key default gen_random_uuid(),
    bucket_id   text references storage.buckets(id),
    name        text,
    owner       uuid,
    metadata    jsonb,
    created_at  timestamptz not null default now(),
    updated_at  timestamptz not null default now()
  );
  alter table storage.objects enable row level security;

  -- Bản thật BỎ thành phần cuối (tên tệp), chỉ trả phần thư mục. Bản trước đây giữ cả
  -- tên tệp, nên foldername('<uid>')[1] trả '<uid>' thay vì rỗng — đổi hẳn kết quả của
  -- bốn policy avatar.
  create or replace function storage.foldername(name text) returns text[]
    language plpgsql immutable
  as $fn$
  declare phan text[];
  begin
    phan := string_to_array(name, '/');
    return phan[1 : array_length(phan, 1) - 1];
  end
  $fn$;

  grant usage on schema auth, extensions, storage to anon, authenticated, service_role;
`;

export const UNACCENT = `
  create text search dictionary extensions.unaccent (template = pg_catalog.simple);

  create or replace function extensions.unaccent(text) returns text
    language sql stable strict parallel safe
  as $fn$ select translate($1,
    'àáảãạăằắẳẵặâầấẩẫậèéẻẽẹêềếểễệìíỉĩịòóỏõọôồốổỗộơờớởỡợùúủũụưừứửữựỳýỷỹỵđ',
    'aaaaaaaaaaaaaaaaaaeeeeeeeeeeeiiiiiooooooooooooooooooouuuuuuuuuuuyyyyyd') $fn$;

  create or replace function extensions.unaccent(regdictionary, text) returns text
    language sql stable strict parallel safe
  as $fn$ select extensions.unaccent($2) $fn$;
`;

export const CAU_UNACCENT = "create extension if not exists unaccent with schema extensions;";

export function thayThe(sql, ten) {
  // PGlite không chạy pg_cron. Bảng mẫu chỉ dùng để kiểm việc thay lịch.
  const cronDdl = 'create extension if not exists pg_cron with schema pg_catalog;';
  if (sql.includes(cronDdl)) {
    if (sql.split(cronDdl).length !== 2) throw new Error('Duplicate pg_cron DDL');
    console.warn('[TEST STUB] pg_cron catalog only; scheduler NOT tested:', ten);
    sql = sql.replace(cronDdl, `
      create schema if not exists cron;
      create table if not exists cron.job(jobid bigserial primary key, jobname text, schedule text, command text);
      create or replace function cron.unschedule(bigint) returns boolean language sql as $stub$
        with d as (delete from cron.job where jobid=$1 returning *) select exists(select from d) $stub$;
      create or replace function cron.schedule(text,text,text) returns bigint language sql as $stub$
        insert into cron.job(jobname,schedule,command) values($1,$2,$3) returning jobid $stub$;
    `);
  }
  const n = sql.split(CAU_UNACCENT).length - 1;
  if (n === 0) return { sql, soThay: 0 };
  if (n > 1) {
    console.error(`DỪNG: câu unaccent xuất hiện ${n} lần trong ${ten}, chỉ cho phép 1.`);
    process.exit(2);
  }
  return {
    sql: sql.split(CAU_UNACCENT).join("select 1; -- [THAY THẾ] PGlite không có extension unaccent"),
    soThay: 1,
  };
}

// Dựng cơ sở dữ liệu đã áp migration cho smoke.mjs.
// Nếu lỗi, chạy run_migrations.mjs để lấy SQLSTATE và vị trí câu lệnh.

export async function dungDbDaMigrate(repo) {
  const db = await PGlite.create({ extensions: { pg_trgm } });
  await db.exec(NEN);
  await db.exec(UNACCENT);

  const thuMuc = join(repo, "supabase", "migrations");
  const files = readdirSync(thuMuc).filter((f) => f.endsWith(".sql")).sort();
  if (files.length === 0) throw new Error("khong co migration nao trong " + thuMuc);

  for (const f of files) {
    const { sql } = thayThe(readFileSync(join(thuMuc, f), "utf8"), f);
    try {
      await db.exec(`begin;
${sql}
commit;`);
    } catch (e) {
      throw new Error(`migration ${f} VĂNG: ${e.message} (SQLSTATE ${e.code ?? "?"})`);
    }
  }
  return { db, soMigration: files.length };
}
