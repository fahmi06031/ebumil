begin;

create extension if not exists pgtap with schema extensions;
set local search_path = public, extensions, pg_temp;
select plan(9);

select has_table('public', 'sync_change_log', 'Change log sinkronisasi tersedia');
select has_column('public', 'sync_operations', 'operation_hash', 'Ledger memiliki hash idempotensi');

insert into auth.users (id, email, raw_user_meta_data)
values
  ('e1000000-0000-4000-8000-000000000001', 'sync-owner@rls.test', '{"name":"Pemilik Sync"}'),
  ('e1000000-0000-4000-8000-000000000002', 'sync-other@rls.test', '{"name":"Pengguna Lain"}'),
  ('e3000000-0000-4000-8000-000000000001', 'sync-admin@rls.test', '{"name":"Admin Sync"}');

update public.profiles
set role = 'ADMIN'
where id = 'e3000000-0000-4000-8000-000000000001';

select ok(
  (select count(*) > 0 from public.sync_change_log
   where entity_type = 'PROFILE'
     and entity_id = 'e1000000-0000-4000-8000-000000000001'),
  'Pembuatan profil otomatis masuk change log'
);

insert into public.education_articles (
  id, title, summary, content, trimester, author, published_at, created_by
)
values (
  'e4000000-0000-4000-8000-000000000001',
  'Artikel sinkronisasi',
  'Ringkasan artikel untuk fixture sinkronisasi.',
  'Konten artikel fixture yang cukup panjang untuk melewati validasi.',
  'SEMUA',
  'Admin Sync',
  now(),
  'e3000000-0000-4000-8000-000000000001'
);

select is(
  (select operation from public.sync_change_log
   where entity_type = 'ARTICLE'
     and entity_id = 'e4000000-0000-4000-8000-000000000001'
   order by sequence desc limit 1),
  'UPSERT',
  'INSERT artikel tercatat sebagai UPSERT'
);

update public.education_articles
set title = 'Artikel sinkronisasi diperbarui',
    updated_by = 'e3000000-0000-4000-8000-000000000001'
where id = 'e4000000-0000-4000-8000-000000000001';

select ok(
  (select count(*) >= 2 from public.sync_change_log
   where entity_type = 'ARTICLE'
     and entity_id = 'e4000000-0000-4000-8000-000000000001'
     and operation = 'UPSERT'),
  'UPDATE artikel menambah cursor baru tanpa menimpa histori'
);

update public.education_articles
set is_active = false,
    deleted_at = now(),
    updated_by = 'e3000000-0000-4000-8000-000000000001'
where id = 'e4000000-0000-4000-8000-000000000001';

select is(
  (select operation from public.sync_change_log
   where entity_type = 'ARTICLE'
     and entity_id = 'e4000000-0000-4000-8000-000000000001'
   order by sequence desc limit 1),
  'DELETE',
  'Soft delete artikel tercatat sebagai tombstone DELETE'
);

insert into public.sync_operations (
  id, user_id, entity_type, entity_id, operation, payload, base_version,
  server_version, status, processed_at, created_by, operation_hash, result
)
values
  ('e5000000-0000-4000-8000-000000000001', 'e1000000-0000-4000-8000-000000000001', 'ARTICLE', 'e4000000-0000-4000-8000-000000000001', 'UPSERT', '{}', 0, 1, 'APPLIED', now(), 'e1000000-0000-4000-8000-000000000001', 'hash-owner', '{"status":"APPLIED"}'),
  ('e5000000-0000-4000-8000-000000000002', 'e1000000-0000-4000-8000-000000000002', 'ARTICLE', 'e4000000-0000-4000-8000-000000000001', 'UPSERT', '{}', 0, 1, 'APPLIED', now(), 'e1000000-0000-4000-8000-000000000002', 'hash-other', '{"status":"APPLIED"}');

create function pg_temp.permission_denied(p_sql text)
returns boolean
language plpgsql
as $$
begin
  execute p_sql;
  return false;
exception
  when insufficient_privilege then return true;
end;
$$;

select set_config('request.jwt.claim.sub', 'e1000000-0000-4000-8000-000000000001', true);
select set_config('request.jwt.claims', '{"sub":"e1000000-0000-4000-8000-000000000001","role":"authenticated"}', true);
set local role authenticated;

select is(
  (select count(*)::integer from public.sync_operations
   where id = 'e5000000-0000-4000-8000-000000000001'),
  1,
  'Pengguna membaca ledger operasinya sendiri'
);
select is(
  (select count(*)::integer from public.sync_operations
   where id = 'e5000000-0000-4000-8000-000000000002'),
  0,
  'Pengguna tidak membaca ledger operasi pengguna lain'
);
select ok(
  pg_temp.permission_denied('select * from public.sync_change_log limit 1'),
  'Change log internal tidak dapat dibaca langsung oleh authenticated'
);

reset role;
select * from finish();
rollback;
