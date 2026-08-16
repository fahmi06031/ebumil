begin;

create extension if not exists pgtap with schema extensions;
set local search_path = public, extensions, pg_temp;

select plan(67);

-- UUID fixture sengaja tetap agar setiap assertion benar-benar menguji pola
-- request `.eq('id', uuidTarget)` / REST `/table?id=eq.uuidTarget`.
insert into auth.users (id, email, raw_user_meta_data)
values
  ('f1000000-0000-4000-8000-000000000001', 'mother-a@rls.test', '{"name":"Ibu RLS A"}'),
  ('f1000000-0000-4000-8000-000000000002', 'mother-b@rls.test', '{"name":"Ibu RLS B"}'),
  ('f2000000-0000-4000-8000-000000000001', 'midwife-a@rls.test', '{"name":"Bidan RLS A"}'),
  ('f2000000-0000-4000-8000-000000000002', 'midwife-b@rls.test', '{"name":"Bidan RLS B"}'),
  ('f3000000-0000-4000-8000-000000000001', 'admin@rls.test', '{"name":"Admin RLS"}'),
  ('f1000000-0000-4000-8000-000000000003', 'inactive@rls.test', '{"name":"Ibu Nonaktif"}');

update public.profiles
set role = case id
  when 'f2000000-0000-4000-8000-000000000001' then 'BIDAN'
  when 'f2000000-0000-4000-8000-000000000002' then 'BIDAN'
  when 'f3000000-0000-4000-8000-000000000001' then 'ADMIN'
  else 'IBU_HAMIL'
end
where id in (
  'f1000000-0000-4000-8000-000000000001',
  'f1000000-0000-4000-8000-000000000002',
  'f1000000-0000-4000-8000-000000000003',
  'f2000000-0000-4000-8000-000000000001',
  'f2000000-0000-4000-8000-000000000002',
  'f3000000-0000-4000-8000-000000000001'
);

insert into public.pregnancy_profiles (
  id, mother_id, due_date, gestational_weeks, risk_level, created_by
)
values
  ('f4000000-0000-4000-8000-000000000001', 'f1000000-0000-4000-8000-000000000001', '2026-12-01', 24, 'RENDAH', 'f3000000-0000-4000-8000-000000000001'),
  ('f4000000-0000-4000-8000-000000000002', 'f1000000-0000-4000-8000-000000000002', '2026-12-15', 22, 'SEDANG', 'f3000000-0000-4000-8000-000000000001'),
  ('f4000000-0000-4000-8000-000000000003', 'f1000000-0000-4000-8000-000000000003', '2027-01-10', 18, 'RENDAH', 'f3000000-0000-4000-8000-000000000001');

insert into public.pregnancy_assignments (
  id, pregnancy_id, midwife_id, status, created_by
)
values
  ('f5000000-0000-4000-8000-000000000001', 'f4000000-0000-4000-8000-000000000001', 'f2000000-0000-4000-8000-000000000001', 'AKTIF', 'f3000000-0000-4000-8000-000000000001'),
  ('f5000000-0000-4000-8000-000000000002', 'f4000000-0000-4000-8000-000000000002', 'f2000000-0000-4000-8000-000000000002', 'AKTIF', 'f3000000-0000-4000-8000-000000000001');

insert into public.checkups (
  id, pregnancy_id, mother_id, midwife_id, checked_at,
  gestational_weeks, notes, created_by
)
values
  ('f6000000-0000-4000-8000-000000000001', 'f4000000-0000-4000-8000-000000000001', 'f1000000-0000-4000-8000-000000000001', 'f2000000-0000-4000-8000-000000000001', '2026-08-01 01:00:00+00', 24, 'Fixture pemeriksaan A', 'f2000000-0000-4000-8000-000000000001'),
  ('f6000000-0000-4000-8000-000000000002', 'f4000000-0000-4000-8000-000000000002', 'f1000000-0000-4000-8000-000000000002', 'f2000000-0000-4000-8000-000000000002', '2026-08-01 02:00:00+00', 22, 'Fixture pemeriksaan B', 'f2000000-0000-4000-8000-000000000002');

insert into public.appointments (
  id, mother_id, midwife_id, requested_at, end_at, purpose, status, created_by
)
values
  ('f7000000-0000-4000-8000-000000000001', 'f1000000-0000-4000-8000-000000000001', 'f2000000-0000-4000-8000-000000000001', '2026-09-01 01:00:00+00', '2026-09-01 01:30:00+00', 'Kontrol fixture A', 'PENDING', 'f1000000-0000-4000-8000-000000000001'),
  ('f7000000-0000-4000-8000-000000000002', 'f1000000-0000-4000-8000-000000000002', 'f2000000-0000-4000-8000-000000000002', '2026-09-01 02:00:00+00', '2026-09-01 02:30:00+00', 'Kontrol fixture B', 'PENDING', 'f1000000-0000-4000-8000-000000000002');

insert into public.notifications (id, user_id, type, title, message, created_by)
values
  ('f8000000-0000-4000-8000-000000000001', 'f1000000-0000-4000-8000-000000000001', 'SYSTEM', 'Fixture A', 'Notifikasi milik ibu A', 'f3000000-0000-4000-8000-000000000001'),
  ('f8000000-0000-4000-8000-000000000002', 'f1000000-0000-4000-8000-000000000002', 'SYSTEM', 'Fixture B', 'Notifikasi milik ibu B', 'f3000000-0000-4000-8000-000000000001');

insert into public.chat_threads (id, mother_id, midwife_id, created_by)
values
  ('f9000000-0000-4000-8000-000000000001', 'f1000000-0000-4000-8000-000000000001', 'f2000000-0000-4000-8000-000000000001', 'f1000000-0000-4000-8000-000000000001'),
  ('f9000000-0000-4000-8000-000000000002', 'f1000000-0000-4000-8000-000000000002', 'f2000000-0000-4000-8000-000000000002', 'f1000000-0000-4000-8000-000000000002');

insert into public.chat_messages (
  id, thread_id, sender_id, receiver_id, body, status, created_by
)
values
  ('fa000000-0000-4000-8000-000000000001', 'f9000000-0000-4000-8000-000000000001', 'f1000000-0000-4000-8000-000000000001', 'f2000000-0000-4000-8000-000000000001', 'Pesan rahasia fixture A', 'SENT', 'f1000000-0000-4000-8000-000000000001'),
  ('fa000000-0000-4000-8000-000000000002', 'f9000000-0000-4000-8000-000000000002', 'f1000000-0000-4000-8000-000000000002', 'f2000000-0000-4000-8000-000000000002', 'Pesan rahasia fixture B', 'SENT', 'f1000000-0000-4000-8000-000000000002');

insert into public.anc_schedules (
  id, pregnancy_id, mother_id, midwife_id, scheduled_at, label, created_by
)
values
  ('fb000000-0000-4000-8000-000000000001', 'f4000000-0000-4000-8000-000000000001', 'f1000000-0000-4000-8000-000000000001', 'f2000000-0000-4000-8000-000000000001', '2026-09-10 01:00:00+00', 'ANC A', 'f2000000-0000-4000-8000-000000000001'),
  ('fb000000-0000-4000-8000-000000000002', 'f4000000-0000-4000-8000-000000000002', 'f1000000-0000-4000-8000-000000000002', 'f2000000-0000-4000-8000-000000000002', '2026-09-10 02:00:00+00', 'ANC B', 'f2000000-0000-4000-8000-000000000002');

insert into public.referrals (
  id, mother_id, midwife_id, referred_at, destination_facility,
  reason, priority, status, created_by
)
values
  ('fc000000-0000-4000-8000-000000000001', 'f1000000-0000-4000-8000-000000000001', 'f2000000-0000-4000-8000-000000000001', '2026-08-05 01:00:00+00', 'RS Fixture A', 'Observasi fixture A', 'NORMAL', 'DRAFT', 'f2000000-0000-4000-8000-000000000001'),
  ('fc000000-0000-4000-8000-000000000002', 'f1000000-0000-4000-8000-000000000002', 'f2000000-0000-4000-8000-000000000002', '2026-08-05 02:00:00+00', 'RS Fixture B', 'Observasi fixture B', 'SEGERA', 'DRAFT', 'f2000000-0000-4000-8000-000000000002');

insert into public.postpartum_followups (
  id, pregnancy_id, mother_id, midwife_id, scheduled_at, status, created_by
)
values
  ('fd000000-0000-4000-8000-000000000001', 'f4000000-0000-4000-8000-000000000001', 'f1000000-0000-4000-8000-000000000001', 'f2000000-0000-4000-8000-000000000001', '2027-01-01 01:00:00+00', 'DIJADWALKAN', 'f2000000-0000-4000-8000-000000000001'),
  ('fd000000-0000-4000-8000-000000000002', 'f4000000-0000-4000-8000-000000000002', 'f1000000-0000-4000-8000-000000000002', 'f2000000-0000-4000-8000-000000000002', '2027-01-02 01:00:00+00', 'DIJADWALKAN', 'f2000000-0000-4000-8000-000000000002');

insert into public.user_devices (
  id, user_id, device_identifier, platform, created_by
)
values
  ('fe000000-0000-4000-8000-000000000001', 'f1000000-0000-4000-8000-000000000001', 'rls-device-a', 'WEB', 'f1000000-0000-4000-8000-000000000001'),
  ('fe000000-0000-4000-8000-000000000002', 'f1000000-0000-4000-8000-000000000002', 'rls-device-b', 'WEB', 'f1000000-0000-4000-8000-000000000002');

insert into public.sync_operations (
  id, user_id, device_id, entity_type, entity_id, operation, payload, created_by
)
values
  ('ff000000-0000-4000-8000-000000000001', 'f1000000-0000-4000-8000-000000000001', 'fe000000-0000-4000-8000-000000000001', 'PROFILE', 'f1000000-0000-4000-8000-000000000001', 'UPSERT', '{"fixture":"A"}', 'f1000000-0000-4000-8000-000000000001'),
  ('ff000000-0000-4000-8000-000000000002', 'f1000000-0000-4000-8000-000000000002', 'fe000000-0000-4000-8000-000000000002', 'PROFILE', 'f1000000-0000-4000-8000-000000000002', 'UPSERT', '{"fixture":"B"}', 'f1000000-0000-4000-8000-000000000002');

insert into public.app_settings (id, key, value, value_type, created_by)
values ('ef000000-0000-4000-8000-000000000001', 'rls_isolation_fixture', 'true', 'BOOLEAN', 'f3000000-0000-4000-8000-000000000001');

-- Helper hanya menganggap SQLSTATE 42501 sebagai penolakan RLS/privilege yang sah.
create function pg_temp.rls_denies(p_sql text)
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

-- IBU A: mengganti UUID menjadi milik IBU B tidak boleh membuka atau mengubah data.
select set_config('request.jwt.claim.sub', 'f1000000-0000-4000-8000-000000000001', true);
select set_config('request.jwt.claims', '{"sub":"f1000000-0000-4000-8000-000000000001","role":"authenticated"}', true);
set local role authenticated;

select is(auth.uid(), 'f1000000-0000-4000-8000-000000000001'::uuid, 'JWT fixture aktif sebagai Ibu A');
select is((select count(*)::integer from profiles where id = 'f1000000-0000-4000-8000-000000000001'), 1, 'Ibu dapat membaca profil sendiri lewat UUID');
select is((select count(*)::integer from profiles where id = 'f1000000-0000-4000-8000-000000000002'), 0, 'Ganti UUID profil ke Ibu B tetap tertutup');
select is((select count(*)::integer from pregnancy_profiles where id = 'f4000000-0000-4000-8000-000000000001'), 1, 'Ibu membaca kehamilan sendiri');
select is((select count(*)::integer from pregnancy_profiles where id = 'f4000000-0000-4000-8000-000000000002'), 0, 'Ganti UUID kehamilan Ibu B tetap tertutup');
select is((select count(*)::integer from pregnancy_assignments where id = 'f5000000-0000-4000-8000-000000000001'), 1, 'Ibu membaca assignment sendiri');
select is((select count(*)::integer from pregnancy_assignments where id = 'f5000000-0000-4000-8000-000000000002'), 0, 'Ganti UUID assignment Ibu B tetap tertutup');
select is((select count(*)::integer from checkups where id = 'f6000000-0000-4000-8000-000000000001'), 1, 'Ibu membaca pemeriksaan sendiri');
select is((select count(*)::integer from checkups where id = 'f6000000-0000-4000-8000-000000000002'), 0, 'Ganti UUID pemeriksaan Ibu B tetap tertutup');
select is((select count(*)::integer from appointments where id = 'f7000000-0000-4000-8000-000000000001'), 1, 'Ibu membaca janji sendiri');
select is((select count(*)::integer from appointments where id = 'f7000000-0000-4000-8000-000000000002'), 0, 'Ganti UUID janji Ibu B tetap tertutup');
select is((select count(*)::integer from notifications where id = 'f8000000-0000-4000-8000-000000000001'), 1, 'Ibu membaca notifikasi sendiri');
select is((select count(*)::integer from notifications where id = 'f8000000-0000-4000-8000-000000000002'), 0, 'Ganti UUID notifikasi Ibu B tetap tertutup');
select is((select count(*)::integer from chat_threads where id = 'f9000000-0000-4000-8000-000000000001'), 1, 'Ibu membaca thread chat sendiri');
select is((select count(*)::integer from chat_threads where id = 'f9000000-0000-4000-8000-000000000002'), 0, 'Ganti UUID thread chat Ibu B tetap tertutup');
select is((select count(*)::integer from chat_messages where id = 'fa000000-0000-4000-8000-000000000001'), 1, 'Ibu membaca pesan di thread sendiri');
select is((select count(*)::integer from chat_messages where id = 'fa000000-0000-4000-8000-000000000002'), 0, 'Ganti UUID pesan Ibu B tetap tertutup');
select is((select count(*)::integer from anc_schedules where id = 'fb000000-0000-4000-8000-000000000001'), 1, 'Ibu membaca ANC sendiri');
select is((select count(*)::integer from anc_schedules where id = 'fb000000-0000-4000-8000-000000000002'), 0, 'Ganti UUID ANC Ibu B tetap tertutup');
select is((select count(*)::integer from referrals where id = 'fc000000-0000-4000-8000-000000000001'), 1, 'Ibu membaca rujukan sendiri');
select is((select count(*)::integer from referrals where id = 'fc000000-0000-4000-8000-000000000002'), 0, 'Ganti UUID rujukan Ibu B tetap tertutup');
select is((select count(*)::integer from postpartum_followups where id = 'fd000000-0000-4000-8000-000000000001'), 1, 'Ibu membaca tindak lanjut nifas sendiri');
select is((select count(*)::integer from postpartum_followups where id = 'fd000000-0000-4000-8000-000000000002'), 0, 'Ganti UUID nifas Ibu B tetap tertutup');
select is((select count(*)::integer from user_devices where id = 'fe000000-0000-4000-8000-000000000001'), 1, 'Ibu membaca perangkat sendiri');
select is((select count(*)::integer from user_devices where id = 'fe000000-0000-4000-8000-000000000002'), 0, 'Ganti UUID perangkat Ibu B tetap tertutup');
select is((select count(*)::integer from sync_operations where id = 'ff000000-0000-4000-8000-000000000001'), 1, 'Ibu membaca operasi sinkronisasi sendiri');
select is((select count(*)::integer from sync_operations where id = 'ff000000-0000-4000-8000-000000000002'), 0, 'Ganti UUID sinkronisasi Ibu B tetap tertutup');
with changed as (update profiles set name = 'UUID tampered' where id = 'f1000000-0000-4000-8000-000000000002' returning 1)
select is((select count(*)::integer from changed), 0, 'UPDATE profil dengan UUID Ibu B tidak menyentuh row');
with changed as (update profiles set name = 'Ibu RLS A diperbarui', phone = '081234567890' where id = 'f1000000-0000-4000-8000-000000000001' returning 1)
select is((select count(*)::integer from changed), 1, 'UPDATE nama dan telepon sendiri tetap diizinkan');
with changed as (update checkups set notes = 'Tidak boleh oleh ibu' where id = 'f6000000-0000-4000-8000-000000000001' returning 1)
select is((select count(*)::integer from changed), 0, 'Ibu tidak dapat memutasi hasil medis sendiri');
with changed as (update appointments set purpose = 'UUID tampered appointment' where id = 'f7000000-0000-4000-8000-000000000002' returning 1)
select is((select count(*)::integer from changed), 0, 'UPDATE janji memakai UUID Ibu B tidak menyentuh row');
with removed as (delete from user_devices where id = 'fe000000-0000-4000-8000-000000000002' returning 1)
select is((select count(*)::integer from removed), 0, 'DELETE perangkat memakai UUID Ibu B tidak menyentuh row');
select ok(pg_temp.rls_denies($sql$insert into appointments (id, mother_id, midwife_id, requested_at, purpose, status, created_by) values ('f7000000-0000-4000-8000-000000000099', 'f1000000-0000-4000-8000-000000000002', 'f2000000-0000-4000-8000-000000000002', '2026-10-01 01:00:00+00', 'Janji palsu UUID B', 'PENDING', 'f1000000-0000-4000-8000-000000000001')$sql$), 'INSERT janji dengan mother UUID Ibu B ditolak RLS');
select ok(pg_temp.rls_denies($sql$insert into chat_threads (id, mother_id, midwife_id, created_by) values ('f9000000-0000-4000-8000-000000000099', 'f1000000-0000-4000-8000-000000000002', 'f2000000-0000-4000-8000-000000000002', 'f1000000-0000-4000-8000-000000000001')$sql$), 'INSERT thread dengan UUID peserta lain ditolak RLS');
select ok(pg_temp.rls_denies($sql$insert into chat_messages (id, thread_id, sender_id, receiver_id, body, status, created_by) values ('fa000000-0000-4000-8000-000000000099', 'f9000000-0000-4000-8000-000000000002', 'f1000000-0000-4000-8000-000000000001', 'f2000000-0000-4000-8000-000000000002', 'Pesan palsu lintas thread', 'SENT', 'f1000000-0000-4000-8000-000000000001')$sql$), 'INSERT pesan ke UUID thread orang lain ditolak RLS');

-- BIDAN A: hanya data Ibu A yang terhubung assignment aktif.
reset role;
select set_config('request.jwt.claim.sub', 'f2000000-0000-4000-8000-000000000001', true);
select set_config('request.jwt.claims', '{"sub":"f2000000-0000-4000-8000-000000000001","role":"authenticated"}', true);
set local role authenticated;

select is((select count(*)::integer from profiles where id = 'f1000000-0000-4000-8000-000000000001'), 1, 'Bidan membaca profil ibu dampingannya');
select is((select count(*)::integer from profiles where id = 'f1000000-0000-4000-8000-000000000002'), 0, 'Bidan tidak membaca profil ibu milik Bidan lain');
select is((select count(*)::integer from pregnancy_profiles where id = 'f4000000-0000-4000-8000-000000000001'), 1, 'Bidan membaca kehamilan ibu dampingannya');
select is((select count(*)::integer from pregnancy_profiles where id = 'f4000000-0000-4000-8000-000000000002'), 0, 'Ganti UUID kehamilan ibu non-assignment tetap tertutup');
select is((select count(*)::integer from checkups where id = 'f6000000-0000-4000-8000-000000000001'), 1, 'Bidan membaca pemeriksaan ibu dampingannya');
select is((select count(*)::integer from checkups where id = 'f6000000-0000-4000-8000-000000000002'), 0, 'Ganti UUID pemeriksaan ibu non-assignment tetap tertutup');
select is((select count(*)::integer from appointments where id = 'f7000000-0000-4000-8000-000000000001'), 1, 'Bidan membaca janji yang ditujukan kepadanya');
select is((select count(*)::integer from appointments where id = 'f7000000-0000-4000-8000-000000000002'), 0, 'Ganti UUID janji Bidan lain tetap tertutup');
select is((select count(*)::integer from chat_threads where id = 'f9000000-0000-4000-8000-000000000001'), 1, 'Bidan membaca thread ibu dampingannya');
select is((select count(*)::integer from chat_threads where id = 'f9000000-0000-4000-8000-000000000002'), 0, 'Ganti UUID thread Bidan lain tetap tertutup');
select is((select count(*)::integer from chat_messages where id = 'fa000000-0000-4000-8000-000000000001'), 1, 'Bidan membaca pesan ibu dampingannya');
select is((select count(*)::integer from chat_messages where id = 'fa000000-0000-4000-8000-000000000002'), 0, 'Ganti UUID pesan Bidan lain tetap tertutup');
select is((select count(*)::integer from anc_schedules where id = 'fb000000-0000-4000-8000-000000000001'), 1, 'Bidan membaca ANC ibu dampingannya');
select is((select count(*)::integer from anc_schedules where id = 'fb000000-0000-4000-8000-000000000002'), 0, 'Ganti UUID ANC ibu non-assignment tetap tertutup');
select is((select count(*)::integer from referrals where id = 'fc000000-0000-4000-8000-000000000001'), 1, 'Bidan membaca rujukan ibu dampingannya');
select is((select count(*)::integer from referrals where id = 'fc000000-0000-4000-8000-000000000002'), 0, 'Ganti UUID rujukan ibu non-assignment tetap tertutup');
with changed as (update checkups set notes = 'UUID tampered by wrong midwife' where id = 'f6000000-0000-4000-8000-000000000002' returning 1)
select is((select count(*)::integer from changed), 0, 'UPDATE pemeriksaan UUID ibu non-assignment tidak menyentuh row');
with removed as (delete from referrals where id = 'fc000000-0000-4000-8000-000000000002' returning 1)
select is((select count(*)::integer from removed), 0, 'DELETE rujukan UUID ibu non-assignment tidak menyentuh row');
select ok(pg_temp.rls_denies($sql$insert into checkups (id, pregnancy_id, mother_id, midwife_id, checked_at, gestational_weeks, notes, created_by) values ('f6000000-0000-4000-8000-000000000099', 'f4000000-0000-4000-8000-000000000002', 'f1000000-0000-4000-8000-000000000002', 'f2000000-0000-4000-8000-000000000001', now(), 22, 'Pemeriksaan palsu', 'f2000000-0000-4000-8000-000000000001')$sql$), 'INSERT pemeriksaan dengan UUID ibu non-assignment ditolak RLS');
select ok(pg_temp.rls_denies($sql$insert into anc_schedules (id, pregnancy_id, mother_id, midwife_id, scheduled_at, label, created_by) values ('fb000000-0000-4000-8000-000000000099', 'f4000000-0000-4000-8000-000000000002', 'f1000000-0000-4000-8000-000000000002', 'f2000000-0000-4000-8000-000000000001', now(), 'ANC palsu', 'f2000000-0000-4000-8000-000000000001')$sql$), 'INSERT ANC dengan UUID ibu non-assignment ditolak RLS');
select ok(pg_temp.rls_denies($sql$insert into referrals (id, mother_id, midwife_id, referred_at, destination_facility, reason, priority, status, created_by) values ('fc000000-0000-4000-8000-000000000099', 'f1000000-0000-4000-8000-000000000002', 'f2000000-0000-4000-8000-000000000001', now(), 'RS Palsu', 'UUID ibu diganti', 'NORMAL', 'DRAFT', 'f2000000-0000-4000-8000-000000000001')$sql$), 'INSERT rujukan dengan UUID ibu non-assignment ditolak RLS');

-- ADMIN dapat membaca lintas pengguna, tetapi tetap read-only pada data klinis.
reset role;
select set_config('request.jwt.claim.sub', 'f3000000-0000-4000-8000-000000000001', true);
select set_config('request.jwt.claims', '{"sub":"f3000000-0000-4000-8000-000000000001","role":"authenticated"}', true);
set local role authenticated;

select is((select count(*)::integer from profiles where id in ('f1000000-0000-4000-8000-000000000001', 'f1000000-0000-4000-8000-000000000002')), 2, 'Admin dapat membaca kedua profil untuk administrasi');
select is((select count(*)::integer from pregnancy_profiles where id in ('f4000000-0000-4000-8000-000000000001', 'f4000000-0000-4000-8000-000000000002')), 2, 'Admin dapat membaca data klinis lintas pengguna');
select is((select count(*)::integer from chat_threads where id = 'f9000000-0000-4000-8000-000000000001'), 0, 'Admin tidak membaca thread konsultasi peserta');
select is((select count(*)::integer from chat_messages where id = 'fa000000-0000-4000-8000-000000000001'), 0, 'Admin tidak membaca isi pesan konsultasi');
with changed as (update checkups set notes = 'Admin tidak boleh mengubah' where id = 'f6000000-0000-4000-8000-000000000002' returning 1)
select is((select count(*)::integer from changed), 0, 'Admin tidak memiliki policy UPDATE hasil medis');
with removed as (delete from checkups where id = 'f6000000-0000-4000-8000-000000000002' returning 1)
select is((select count(*)::integer from removed), 0, 'Admin tidak memiliki policy DELETE hasil medis');
select ok(pg_temp.rls_denies($sql$insert into checkups (id, pregnancy_id, mother_id, midwife_id, checked_at, gestational_weeks, notes, created_by) values ('f6000000-0000-4000-8000-000000000098', 'f4000000-0000-4000-8000-000000000001', 'f1000000-0000-4000-8000-000000000001', 'f2000000-0000-4000-8000-000000000001', now(), 24, 'Admin mencoba mutasi medis', 'f3000000-0000-4000-8000-000000000001')$sql$), 'Trigger/policy menolak INSERT medis oleh Admin');
select ok((select count(*) > 0 from audit_logs), 'Admin dapat membaca audit log terpusat');

-- Akun nonaktif diblokir oleh policy restrictive walau UUID JWT valid.
reset role;
update public.profiles
set is_active = false
where id = 'f1000000-0000-4000-8000-000000000003';
select set_config('request.jwt.claim.sub', 'f1000000-0000-4000-8000-000000000003', true);
select set_config('request.jwt.claims', '{"sub":"f1000000-0000-4000-8000-000000000003","role":"authenticated"}', true);
set local role authenticated;

select is((select count(*)::integer from profiles where id = 'f1000000-0000-4000-8000-000000000003'), 0, 'Akun nonaktif tidak dapat membaca profil sendiri');
select is((select count(*)::integer from pregnancy_profiles where id = 'f4000000-0000-4000-8000-000000000003'), 0, 'Akun nonaktif tidak dapat membaca kehamilan sendiri');
select is((select count(*)::integer from app_settings where id = 'ef000000-0000-4000-8000-000000000001'), 0, 'Akun nonaktif juga diblokir dari data umum terautentikasi');

reset role;
select * from finish();
rollback;
