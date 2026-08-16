begin;

create or replace function private.protect_admin_assignment()
returns trigger
language plpgsql
set search_path = public, pg_temp
as $$
begin
  if not exists (
    select 1
    from public.pregnancy_profiles pregnancy
    join public.profiles mother on mother.id = pregnancy.mother_id
    where pregnancy.id = new.pregnancy_id
      and pregnancy.is_active
      and pregnancy.deleted_at is null
      and mother.role = 'IBU_HAMIL'
      and mother.is_active
      and mother.deleted_at is null
  ) then
    raise exception 'Assignment membutuhkan profil kehamilan aktif.' using errcode = '23514';
  end if;

  if not exists (
    select 1 from public.profiles midwife
    where midwife.id = new.midwife_id
      and midwife.role = 'BIDAN'
      and midwife.is_active
      and midwife.deleted_at is null
  ) then
    raise exception 'Assignment membutuhkan akun Bidan aktif.' using errcode = '23514';
  end if;

  if tg_op = 'INSERT' then
    if new.status <> 'AKTIF' or new.ended_at is not null or new.deleted_at is not null then
      raise exception 'Assignment baru wajib aktif.' using errcode = '23514';
    end if;
    if auth.uid() is not null and new.created_by is distinct from auth.uid() then
      raise exception 'Pembuat assignment tidak valid.' using errcode = '42501';
    end if;
  else
    if new.id is distinct from old.id
      or new.pregnancy_id is distinct from old.pregnancy_id
      or new.midwife_id is distinct from old.midwife_id
      or new.assigned_at is distinct from old.assigned_at
      or new.created_at is distinct from old.created_at
      or new.created_by is distinct from old.created_by then
      raise exception 'Identitas dan pembuat assignment tidak dapat diubah.' using errcode = '42501';
    end if;
    if old.status <> 'AKTIF' and new.status is distinct from old.status then
      raise exception 'Assignment yang telah berakhir tidak dapat diaktifkan kembali.' using errcode = '23514';
    end if;
    if old.deleted_at is not null and new.deleted_at is distinct from old.deleted_at then
      raise exception 'Assignment terarsip tidak dapat dipulihkan dari klien.' using errcode = '42501';
    end if;
  end if;

  if new.status = 'AKTIF' then
    new.ended_at := null;
    if new.deleted_at is not null then
      raise exception 'Assignment aktif tidak dapat diarsipkan.' using errcode = '23514';
    end if;
  else
    new.ended_at := coalesce(new.ended_at, timezone('utc', now()));
  end if;
  return new;
end;
$$;

drop trigger if exists trg_assignment_admin_guard on public.pregnancy_assignments;
create trigger trg_assignment_admin_guard
before insert or update on public.pregnancy_assignments
for each row execute function private.protect_admin_assignment();

create or replace function private.protect_master_setting()
returns trigger
language plpgsql
set search_path = public, pg_temp
as $$
begin
  if new.key !~ '^[a-z][a-z0-9_]{1,99}$' then
    raise exception 'Key data master tidak valid.' using errcode = '23514';
  end if;
  if new.value_type = 'INTEGER' and new.value !~ '^-?[0-9]+$' then
    raise exception 'Nilai INTEGER tidak valid.' using errcode = '23514';
  elsif new.value_type = 'BOOLEAN' and lower(new.value) not in ('true', 'false') then
    raise exception 'Nilai BOOLEAN tidak valid.' using errcode = '23514';
  elsif new.value_type = 'JSON' then
    perform new.value::jsonb;
  end if;

  if tg_op = 'INSERT' then
    if new.deleted_at is not null then
      raise exception 'Data master baru tidak boleh terarsip.' using errcode = '23514';
    end if;
    if auth.uid() is not null and new.created_by is distinct from auth.uid() then
      raise exception 'Pembuat data master tidak valid.' using errcode = '42501';
    end if;
  elsif new.id is distinct from old.id
    or new.key is distinct from old.key
    or new.created_at is distinct from old.created_at
    or new.created_by is distinct from old.created_by
    or (old.deleted_at is not null and new.deleted_at is distinct from old.deleted_at) then
    raise exception 'Identitas atau histori data master tidak dapat diubah.' using errcode = '42501';
  end if;
  return new;
exception
  when invalid_text_representation then
    raise exception 'Nilai JSON tidak valid.' using errcode = '23514';
end;
$$;

drop trigger if exists trg_app_settings_admin_guard on public.app_settings;
create trigger trg_app_settings_admin_guard
before insert or update on public.app_settings
for each row execute function private.protect_master_setting();

-- Profil istimewa dikelola melalui Edge Function ber-service-role, bukan policy
-- mutasi langsung yang dapat dipanggil Flutter.
drop policy if exists admin_manage on public.profiles;

drop policy if exists admin_manage on public.pregnancy_assignments;
create policy admin_insert_assignments on public.pregnancy_assignments
for insert to authenticated
with check (private.current_app_role() = 'ADMIN');
create policy admin_update_assignments on public.pregnancy_assignments
for update to authenticated
using (private.current_app_role() = 'ADMIN')
with check (private.current_app_role() = 'ADMIN');

drop policy if exists admin_manage on public.education_articles;
create policy admin_insert_articles on public.education_articles
for insert to authenticated
with check (private.current_app_role() = 'ADMIN');
create policy admin_update_articles on public.education_articles
for update to authenticated
using (private.current_app_role() = 'ADMIN')
with check (private.current_app_role() = 'ADMIN');

drop policy if exists admin_manage on public.app_settings;
create policy admin_insert_app_settings on public.app_settings
for insert to authenticated
with check (private.current_app_role() = 'ADMIN');
create policy admin_update_app_settings on public.app_settings
for update to authenticated
using (private.current_app_role() = 'ADMIN')
with check (private.current_app_role() = 'ADMIN');

comment on function private.protect_admin_assignment() is
  'Memvalidasi relasi dan histori assignment yang dikelola Admin.';
comment on function private.protect_master_setting() is
  'Memvalidasi tipe nilai dan soft delete data master aplikasi.';

commit;
