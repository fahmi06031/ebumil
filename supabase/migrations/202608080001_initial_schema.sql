begin;

create schema if not exists extensions;
create extension if not exists pgcrypto with schema extensions;
create extension if not exists citext with schema extensions;
create schema if not exists private;
revoke all on schema private from public, anon, authenticated;

create table public.profiles (
  id uuid primary key references auth.users(id) on delete cascade,
  name text not null check (length(btrim(name)) between 2 and 120),
  email extensions.citext not null unique,
  role text not null default 'IBU_HAMIL' check (role in ('IBU_HAMIL', 'BIDAN', 'ADMIN')),
  village text not null default 'Desa Wabula',
  is_active boolean not null default true,
  consent_accepted_at timestamptz,
  created_at timestamptz not null default timezone('utc', now()),
  updated_at timestamptz not null default timezone('utc', now()),
  deleted_at timestamptz,
  created_by uuid references auth.users(id) on delete set null,
  updated_by uuid references auth.users(id) on delete set null,
  version bigint not null default 1 check (version > 0)
);

create table public.pregnancy_profiles (
  id uuid primary key default gen_random_uuid(),
  mother_id uuid not null references public.profiles(id) on delete restrict,
  due_date date not null,
  gestational_weeks integer not null check (gestational_weeks between 0 and 45),
  risk_level text not null default 'BELUM_DINILAI' check (risk_level in ('BELUM_DINILAI', 'RENDAH', 'SEDANG', 'TINGGI')),
  status text not null default 'AKTIF' check (status in ('AKTIF', 'SELESAI', 'ARSIP')),
  completed_at timestamptz,
  delivery_outcome text,
  postpartum_status text,
  is_active boolean not null default true,
  created_at timestamptz not null default timezone('utc', now()),
  updated_at timestamptz not null default timezone('utc', now()),
  deleted_at timestamptz,
  created_by uuid references auth.users(id) on delete set null,
  updated_by uuid references auth.users(id) on delete set null,
  version bigint not null default 1 check (version > 0),
  check (completed_at is null or status in ('SELESAI', 'ARSIP'))
);

create table public.pregnancy_assignments (
  id uuid primary key default gen_random_uuid(),
  pregnancy_id uuid not null references public.pregnancy_profiles(id) on delete restrict,
  midwife_id uuid not null references public.profiles(id) on delete restrict,
  assigned_at timestamptz not null default timezone('utc', now()),
  ended_at timestamptz,
  status text not null default 'AKTIF' check (status in ('AKTIF', 'SELESAI', 'DIBATALKAN')),
  created_at timestamptz not null default timezone('utc', now()),
  updated_at timestamptz not null default timezone('utc', now()),
  deleted_at timestamptz,
  created_by uuid references auth.users(id) on delete set null,
  updated_by uuid references auth.users(id) on delete set null,
  version bigint not null default 1 check (version > 0),
  check (ended_at is null or ended_at >= assigned_at)
);

create table public.checkups (
  id uuid primary key default gen_random_uuid(),
  pregnancy_id uuid references public.pregnancy_profiles(id) on delete restrict,
  mother_id uuid not null references public.profiles(id) on delete restrict,
  midwife_id uuid not null references public.profiles(id) on delete restrict,
  checked_at timestamptz not null,
  gestational_weeks integer not null check (gestational_weeks between 0 and 45),
  status text not null default 'TERCATAT' check (status in ('TERCATAT', 'DIKOREKSI', 'DIBATALKAN')),
  notes text,
  correction_reason text,
  is_active boolean not null default true,
  created_at timestamptz not null default timezone('utc', now()),
  updated_at timestamptz not null default timezone('utc', now()),
  deleted_at timestamptz,
  created_by uuid references auth.users(id) on delete set null,
  updated_by uuid references auth.users(id) on delete set null,
  version bigint not null default 1 check (version > 0),
  check (status <> 'DIKOREKSI' or length(btrim(coalesce(correction_reason, ''))) >= 3)
);

create table public.appointments (
  id uuid primary key default gen_random_uuid(),
  mother_id uuid not null references public.profiles(id) on delete restrict,
  midwife_id uuid not null references public.profiles(id) on delete restrict,
  requested_at timestamptz not null,
  end_at timestamptz,
  purpose text not null check (length(btrim(purpose)) >= 3),
  status text not null default 'PENDING' check (status in ('PENDING', 'APPROVED', 'RESCHEDULED', 'COMPLETED', 'CANCELLED', 'REJECTED')),
  cancellation_reason text,
  rescheduled_from_id uuid references public.appointments(id) on delete set null,
  is_active boolean not null default true,
  created_at timestamptz not null default timezone('utc', now()),
  updated_at timestamptz not null default timezone('utc', now()),
  deleted_at timestamptz,
  created_by uuid references auth.users(id) on delete set null,
  updated_by uuid references auth.users(id) on delete set null,
  version bigint not null default 1 check (version > 0),
  check (end_at is null or end_at > requested_at),
  check (status not in ('CANCELLED', 'REJECTED') or length(btrim(coalesce(cancellation_reason, ''))) >= 3)
);

create table public.education_articles (
  id uuid primary key default gen_random_uuid(),
  title text not null check (length(btrim(title)) between 3 and 200),
  summary text not null check (length(btrim(summary)) >= 10),
  content text not null check (length(btrim(content)) >= 20),
  trimester text not null check (trimester in ('SEMUA', 'TRIMESTER_1', 'TRIMESTER_2', 'TRIMESTER_3', 'NIFAS')),
  author text not null,
  published_at timestamptz not null,
  is_active boolean not null default true,
  created_at timestamptz not null default timezone('utc', now()),
  updated_at timestamptz not null default timezone('utc', now()),
  deleted_at timestamptz,
  created_by uuid references auth.users(id) on delete set null,
  updated_by uuid references auth.users(id) on delete set null,
  version bigint not null default 1 check (version > 0)
);

create table public.notifications (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references public.profiles(id) on delete cascade,
  type text not null default 'SYSTEM' check (type in ('SYSTEM', 'APPOINTMENT', 'CHECKUP', 'CHAT', 'REFERRAL', 'ARTICLE', 'ANC')),
  title text not null check (length(btrim(title)) >= 2),
  message text not null check (length(btrim(message)) >= 2),
  is_read boolean not null default false,
  read_at timestamptz,
  created_at timestamptz not null default timezone('utc', now()),
  updated_at timestamptz not null default timezone('utc', now()),
  deleted_at timestamptz,
  created_by uuid references auth.users(id) on delete set null,
  updated_by uuid references auth.users(id) on delete set null,
  version bigint not null default 1 check (version > 0),
  check ((is_read and read_at is not null) or (not is_read and read_at is null))
);

create table public.chat_threads (
  id uuid primary key default gen_random_uuid(),
  mother_id uuid not null references public.profiles(id) on delete restrict,
  midwife_id uuid not null references public.profiles(id) on delete restrict,
  is_active boolean not null default true,
  created_at timestamptz not null default timezone('utc', now()),
  updated_at timestamptz not null default timezone('utc', now()),
  deleted_at timestamptz,
  created_by uuid references auth.users(id) on delete set null,
  updated_by uuid references auth.users(id) on delete set null,
  version bigint not null default 1 check (version > 0),
  check (mother_id <> midwife_id)
);

create table public.chat_messages (
  id uuid primary key default gen_random_uuid(),
  thread_id uuid not null references public.chat_threads(id) on delete cascade,
  sender_id uuid not null references public.profiles(id) on delete restrict,
  receiver_id uuid not null references public.profiles(id) on delete restrict,
  body text not null check (length(btrim(body)) between 1 and 4000),
  message_type text not null default 'TEXT' check (message_type in ('TEXT', 'SYSTEM')),
  status text not null default 'SENT' check (status in ('QUEUED', 'SENT', 'DELIVERED', 'READ', 'FAILED')),
  sent_at timestamptz not null default timezone('utc', now()),
  read_at timestamptz,
  created_at timestamptz not null default timezone('utc', now()),
  updated_at timestamptz not null default timezone('utc', now()),
  deleted_at timestamptz,
  created_by uuid references auth.users(id) on delete set null,
  updated_by uuid references auth.users(id) on delete set null,
  version bigint not null default 1 check (version > 0),
  check (sender_id <> receiver_id),
  check (status <> 'READ' or read_at is not null)
);

create table public.anc_schedules (
  id uuid primary key default gen_random_uuid(),
  pregnancy_id uuid not null references public.pregnancy_profiles(id) on delete restrict,
  mother_id uuid not null references public.profiles(id) on delete restrict,
  midwife_id uuid not null references public.profiles(id) on delete restrict,
  scheduled_at timestamptz not null,
  label text not null check (length(btrim(label)) >= 2),
  status text not null default 'DIJADWALKAN' check (status in ('DIJADWALKAN', 'HADIR', 'TERLEWAT', 'DIJADWALKAN_ULANG', 'SELESAI')),
  notes text,
  completed_at timestamptz,
  is_active boolean not null default true,
  created_at timestamptz not null default timezone('utc', now()),
  updated_at timestamptz not null default timezone('utc', now()),
  deleted_at timestamptz,
  created_by uuid references auth.users(id) on delete set null,
  updated_by uuid references auth.users(id) on delete set null,
  version bigint not null default 1 check (version > 0),
  check (status not in ('HADIR', 'SELESAI') or completed_at is not null)
);

create table public.referrals (
  id uuid primary key default gen_random_uuid(),
  mother_id uuid not null references public.profiles(id) on delete restrict,
  midwife_id uuid not null references public.profiles(id) on delete restrict,
  referred_at timestamptz not null,
  destination_facility text not null check (length(btrim(destination_facility)) >= 3),
  reason text not null check (length(btrim(reason)) >= 3),
  priority text not null check (priority in ('NORMAL', 'SEGERA', 'DARURAT')),
  notes text,
  status text not null default 'DRAFT' check (status in ('DRAFT', 'DIKIRIM', 'DITERIMA', 'DIPROSES', 'SELESAI', 'DIBATALKAN')),
  completed_at timestamptz,
  is_active boolean not null default true,
  created_at timestamptz not null default timezone('utc', now()),
  updated_at timestamptz not null default timezone('utc', now()),
  deleted_at timestamptz,
  created_by uuid references auth.users(id) on delete set null,
  updated_by uuid references auth.users(id) on delete set null,
  version bigint not null default 1 check (version > 0),
  check (status <> 'SELESAI' or completed_at is not null)
);

create table public.postpartum_followups (
  id uuid primary key default gen_random_uuid(),
  pregnancy_id uuid not null references public.pregnancy_profiles(id) on delete restrict,
  mother_id uuid not null references public.profiles(id) on delete restrict,
  midwife_id uuid not null references public.profiles(id) on delete restrict,
  scheduled_at timestamptz not null,
  completed_at timestamptz,
  mother_status text,
  notes text,
  status text not null default 'DIJADWALKAN' check (status in ('DIJADWALKAN', 'SELESAI', 'TERLEWAT', 'DIBATALKAN')),
  created_at timestamptz not null default timezone('utc', now()),
  updated_at timestamptz not null default timezone('utc', now()),
  deleted_at timestamptz,
  created_by uuid references auth.users(id) on delete set null,
  updated_by uuid references auth.users(id) on delete set null,
  version bigint not null default 1 check (version > 0),
  check (status <> 'SELESAI' or completed_at is not null)
);

create table public.audit_logs (
  id uuid primary key default gen_random_uuid(),
  actor_id uuid references auth.users(id) on delete set null,
  actor_name text not null default 'Sistem',
  actor_role text not null default 'SISTEM' check (actor_role in ('IBU_HAMIL', 'BIDAN', 'ADMIN', 'SISTEM')),
  category text not null,
  action text not null,
  entity_type text,
  entity_id uuid,
  description text not null,
  changed_columns text[] not null default '{}',
  request_id uuid,
  occurred_at timestamptz not null default timezone('utc', now()),
  created_at timestamptz not null default timezone('utc', now()),
  updated_at timestamptz not null default timezone('utc', now()),
  deleted_at timestamptz,
  created_by uuid references auth.users(id) on delete set null,
  updated_by uuid references auth.users(id) on delete set null,
  version bigint not null default 1 check (version > 0)
);

create table public.user_devices (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references public.profiles(id) on delete cascade,
  device_identifier text not null check (length(device_identifier) between 8 and 200),
  platform text not null check (platform in ('ANDROID', 'WEB', 'IOS', 'WINDOWS', 'OTHER')),
  push_token text,
  last_seen_at timestamptz not null default timezone('utc', now()),
  is_active boolean not null default true,
  created_at timestamptz not null default timezone('utc', now()),
  updated_at timestamptz not null default timezone('utc', now()),
  deleted_at timestamptz,
  created_by uuid references auth.users(id) on delete set null,
  updated_by uuid references auth.users(id) on delete set null,
  version bigint not null default 1 check (version > 0),
  unique (user_id, device_identifier)
);

create table public.sync_operations (
  id uuid primary key,
  user_id uuid not null references public.profiles(id) on delete cascade,
  device_id uuid references public.user_devices(id) on delete set null,
  entity_type text not null check (entity_type in ('PROFILE', 'PREGNANCY', 'ASSIGNMENT', 'CHECKUP', 'APPOINTMENT', 'ARTICLE', 'NOTIFICATION', 'CHAT_THREAD', 'CHAT_MESSAGE', 'ANC', 'REFERRAL', 'POSTPARTUM', 'SETTING', 'AUDIT')),
  entity_id uuid not null,
  operation text not null check (operation in ('UPSERT', 'DELETE')),
  payload jsonb not null default '{}',
  base_version bigint not null default 0 check (base_version >= 0),
  server_version bigint check (server_version is null or server_version > 0),
  status text not null default 'PENDING' check (status in ('PENDING', 'PROCESSING', 'APPLIED', 'CONFLICT', 'FAILED')),
  error_code text,
  error_message text,
  processed_at timestamptz,
  created_at timestamptz not null default timezone('utc', now()),
  updated_at timestamptz not null default timezone('utc', now()),
  deleted_at timestamptz,
  created_by uuid references auth.users(id) on delete set null,
  updated_by uuid references auth.users(id) on delete set null,
  version bigint not null default 1 check (version > 0),
  check (status not in ('APPLIED', 'CONFLICT', 'FAILED') or processed_at is not null)
);

create table public.app_settings (
  id uuid primary key default gen_random_uuid(),
  key text not null unique check (key ~ '^[a-z][a-z0-9_]{1,99}$'),
  value text not null,
  value_type text not null default 'STRING' check (value_type in ('STRING', 'INTEGER', 'BOOLEAN', 'JSON')),
  created_at timestamptz not null default timezone('utc', now()),
  updated_at timestamptz not null default timezone('utc', now()),
  deleted_at timestamptz,
  created_by uuid references auth.users(id) on delete set null,
  updated_by uuid references auth.users(id) on delete set null,
  version bigint not null default 1 check (version > 0)
);

create unique index uq_active_pregnancy_per_mother on public.pregnancy_profiles(mother_id) where status = 'AKTIF' and deleted_at is null;
create unique index uq_active_assignment on public.pregnancy_assignments(pregnancy_id, midwife_id) where status = 'AKTIF' and deleted_at is null;
create unique index uq_active_chat_thread on public.chat_threads(mother_id, midwife_id) where deleted_at is null;
create unique index uq_push_token on public.user_devices(push_token) where push_token is not null and deleted_at is null;
create index idx_profiles_role_active on public.profiles(role, is_active) where deleted_at is null;
create index idx_pregnancy_mother_status on public.pregnancy_profiles(mother_id, status) where deleted_at is null;
create index idx_assignment_midwife_status on public.pregnancy_assignments(midwife_id, status) where deleted_at is null;
create index idx_checkups_mother_time on public.checkups(mother_id, checked_at desc) where deleted_at is null;
create index idx_checkups_midwife_time on public.checkups(midwife_id, checked_at desc) where deleted_at is null;
create index idx_appointments_mother_time on public.appointments(mother_id, requested_at desc) where deleted_at is null;
create index idx_appointments_midwife_status_time on public.appointments(midwife_id, status, requested_at) where deleted_at is null;
create index idx_articles_active_published on public.education_articles(is_active, published_at desc) where deleted_at is null;
create index idx_notifications_user_unread on public.notifications(user_id, is_read, created_at desc) where deleted_at is null;
create index idx_chat_messages_thread_time on public.chat_messages(thread_id, sent_at desc) where deleted_at is null;
create index idx_chat_messages_receiver_status on public.chat_messages(receiver_id, status, sent_at desc) where deleted_at is null;
create index idx_anc_midwife_status_time on public.anc_schedules(midwife_id, status, scheduled_at) where deleted_at is null;
create index idx_anc_mother_time on public.anc_schedules(mother_id, scheduled_at desc) where deleted_at is null;
create index idx_referrals_mother_time on public.referrals(mother_id, referred_at desc) where deleted_at is null;
create index idx_referrals_midwife_status on public.referrals(midwife_id, status, referred_at desc) where deleted_at is null;
create index idx_postpartum_midwife_status_time on public.postpartum_followups(midwife_id, status, scheduled_at) where deleted_at is null;
create index idx_audit_actor_time on public.audit_logs(actor_id, occurred_at desc);
create index idx_audit_entity_time on public.audit_logs(entity_type, entity_id, occurred_at desc);
create index idx_devices_user_active on public.user_devices(user_id, is_active, last_seen_at desc) where deleted_at is null;
create index idx_sync_user_status_time on public.sync_operations(user_id, status, created_at);
create index idx_sync_entity_version on public.sync_operations(entity_type, entity_id, server_version desc);

create or replace function private.touch_updated_row()
returns trigger
language plpgsql
set search_path = public, pg_temp
as $$
begin
  new.updated_at := timezone('utc', now());
  new.version := old.version + 1;
  if new.updated_by is null then new.updated_by := auth.uid(); end if;
  return new;
end;
$$;

create or replace function private.current_app_role()
returns text
language sql
stable
security definer
set search_path = public, pg_temp
as $$
  select role from public.profiles where id = (select auth.uid()) and deleted_at is null and is_active;
$$;

create or replace function private.is_assigned_midwife(p_mother_id uuid, p_midwife_id uuid default auth.uid())
returns boolean
language sql
stable
security definer
set search_path = public, pg_temp
as $$
  select exists (
    select 1
    from public.pregnancy_assignments pa
    join public.pregnancy_profiles pp on pp.id = pa.pregnancy_id
    where pp.mother_id = p_mother_id
      and pa.midwife_id = p_midwife_id
      and pp.deleted_at is null and pp.is_active
      and pa.deleted_at is null and pa.status = 'AKTIF'
  );
$$;

create or replace function private.can_access_mother(p_mother_id uuid)
returns boolean
language sql
stable
security definer
set search_path = public, pg_temp
as $$
  select (select auth.uid()) = p_mother_id
      or private.current_app_role() = 'ADMIN'
      or (private.current_app_role() = 'BIDAN' and private.is_assigned_midwife(p_mother_id));
$$;

create or replace function private.protect_profile_privileged_fields()
returns trigger
language plpgsql
set search_path = public, pg_temp
as $$
begin
  if auth.uid() is not null and private.current_app_role() <> 'ADMIN' then
    if new.id <> old.id or new.role <> old.role or new.email <> old.email or new.is_active <> old.is_active then
      raise exception 'Kolom identitas, peran, dan status hanya dapat diubah admin.' using errcode = '42501';
    end if;
  end if;
  return new;
end;
$$;

create or replace function private.audit_important_change()
returns trigger
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
  v_row jsonb;
  v_old jsonb;
  v_actor uuid;
  v_actor_name text := 'Sistem';
  v_actor_role text := 'SISTEM';
  v_entity_id uuid;
  v_changed text[] := '{}';
begin
  v_row := case when tg_op = 'DELETE' then to_jsonb(old) else to_jsonb(new) end;
  v_old := case when tg_op = 'INSERT' then '{}'::jsonb else to_jsonb(old) end;
  v_entity_id := (v_row ->> 'id')::uuid;
  v_actor := coalesce(auth.uid(), nullif(v_row ->> 'updated_by', '')::uuid, nullif(v_row ->> 'created_by', '')::uuid);
  if v_actor is not null then
    select name, role into v_actor_name, v_actor_role from public.profiles where id = v_actor;
  end if;
  if tg_op = 'UPDATE' then
    select coalesce(array_agg(n.key order by n.key), '{}') into v_changed
    from jsonb_each(v_row) n
    left join jsonb_each(v_old) o using (key)
    where n.value is distinct from o.value
      and n.key not in ('updated_at', 'updated_by', 'version');
  end if;
  insert into public.audit_logs (
    actor_id, actor_name, actor_role, category, action, entity_type,
    entity_id, description, changed_columns, created_by
  ) values (
    v_actor, coalesce(v_actor_name, 'Sistem'), coalesce(v_actor_role, 'SISTEM'),
    'DATA', tg_op, tg_table_name, v_entity_id,
    format('%s pada %s.', tg_op, tg_table_name), v_changed, v_actor
  );
  if tg_op = 'DELETE' then
    return old;
  end if;
  return new;
end;
$$;

create or replace function private.handle_new_auth_user()
returns trigger
language plpgsql
security definer
set search_path = public, pg_temp
as $$
begin
  insert into public.profiles (id, name, email, role, consent_accepted_at, created_by)
  values (
    new.id,
    coalesce(nullif(btrim(new.raw_user_meta_data ->> 'name'), ''), split_part(new.email, '@', 1)),
    new.email,
    'IBU_HAMIL',
    timezone('utc', now()),
    new.id
  )
  on conflict (id) do nothing;
  return new;
end;
$$;

create trigger on_auth_user_created
after insert on auth.users
for each row execute function private.handle_new_auth_user();

do $$
declare t text;
begin
  foreach t in array array[
    'profiles','pregnancy_profiles','pregnancy_assignments','checkups','appointments',
    'education_articles','notifications','chat_threads','chat_messages','anc_schedules',
    'referrals','postpartum_followups','audit_logs','user_devices','sync_operations','app_settings'
  ] loop
    execute format('create trigger trg_%I_touch before update on public.%I for each row execute function private.touch_updated_row()', t, t);
  end loop;
end $$;

create trigger trg_profiles_protect
before update on public.profiles
for each row execute function private.protect_profile_privileged_fields();

do $$
declare t text;
begin
  foreach t in array array[
    'profiles','pregnancy_profiles','pregnancy_assignments','checkups','appointments',
    'education_articles','chat_threads','chat_messages','anc_schedules','referrals',
    'postpartum_followups','user_devices','app_settings'
  ] loop
    execute format('create trigger trg_%I_audit after insert or update or delete on public.%I for each row execute function private.audit_important_change()', t, t);
  end loop;
end $$;

alter table public.profiles enable row level security;
alter table public.pregnancy_profiles enable row level security;
alter table public.pregnancy_assignments enable row level security;
alter table public.checkups enable row level security;
alter table public.appointments enable row level security;
alter table public.education_articles enable row level security;
alter table public.notifications enable row level security;
alter table public.chat_threads enable row level security;
alter table public.chat_messages enable row level security;
alter table public.anc_schedules enable row level security;
alter table public.referrals enable row level security;
alter table public.postpartum_followups enable row level security;
alter table public.audit_logs enable row level security;
alter table public.user_devices enable row level security;
alter table public.sync_operations enable row level security;
alter table public.app_settings enable row level security;

do $$
declare t text;
begin
  foreach t in array array[
    'profiles','pregnancy_profiles','pregnancy_assignments','checkups','appointments',
    'education_articles','notifications','chat_threads','chat_messages','anc_schedules',
    'referrals','postpartum_followups','audit_logs','user_devices','sync_operations','app_settings'
  ] loop
    execute format('create policy admin_read on public.%I for select to authenticated using (private.current_app_role() = ''ADMIN'')', t);
  end loop;
end $$;

do $$
declare t text;
begin
  foreach t in array array['profiles','pregnancy_assignments','education_articles','notifications','user_devices','app_settings'] loop
    execute format('create policy admin_manage on public.%I for all to authenticated using (private.current_app_role() = ''ADMIN'') with check (private.current_app_role() = ''ADMIN'')', t);
  end loop;
end $$;

create policy profiles_read_related on public.profiles for select to authenticated using (
  id = (select auth.uid())
  or (private.current_app_role() = 'BIDAN' and role = 'IBU_HAMIL')
  or (private.current_app_role() = 'IBU_HAMIL' and role = 'BIDAN' and private.is_assigned_midwife((select auth.uid()), id))
);
create policy profiles_update_self on public.profiles for update to authenticated using (id = (select auth.uid())) with check (id = (select auth.uid()));

create policy pregnancies_read on public.pregnancy_profiles for select to authenticated using (private.can_access_mother(mother_id));
create policy pregnancies_insert_mother on public.pregnancy_profiles for insert to authenticated with check (mother_id = (select auth.uid()));
create policy pregnancies_update_assigned on public.pregnancy_profiles for update to authenticated using (mother_id = (select auth.uid()) or private.is_assigned_midwife(mother_id)) with check (mother_id = (select auth.uid()) or private.is_assigned_midwife(mother_id));

create policy assignments_read on public.pregnancy_assignments for select to authenticated using (
  midwife_id = (select auth.uid()) or exists (
    select 1 from public.pregnancy_profiles pp where pp.id = pregnancy_id and pp.mother_id = (select auth.uid())
  )
);

create policy checkups_read on public.checkups for select to authenticated using (private.can_access_mother(mother_id));
create policy checkups_insert_midwife on public.checkups for insert to authenticated with check (midwife_id = (select auth.uid()) and private.is_assigned_midwife(mother_id));
create policy checkups_update_midwife on public.checkups for update to authenticated using (midwife_id = (select auth.uid()) and private.is_assigned_midwife(mother_id)) with check (midwife_id = (select auth.uid()) and private.is_assigned_midwife(mother_id));

create policy appointments_read on public.appointments for select to authenticated using (mother_id = (select auth.uid()) or midwife_id = (select auth.uid()));
create policy appointments_insert_participant on public.appointments for insert to authenticated with check (
  (mother_id = (select auth.uid()) and private.is_assigned_midwife(mother_id, midwife_id))
  or (midwife_id = (select auth.uid()) and private.is_assigned_midwife(mother_id))
);
create policy appointments_update_participant on public.appointments for update to authenticated using (mother_id = (select auth.uid()) or midwife_id = (select auth.uid())) with check (mother_id = (select auth.uid()) or midwife_id = (select auth.uid()));

create policy articles_read on public.education_articles for select to authenticated using (is_active and deleted_at is null);
create policy notifications_read_own on public.notifications for select to authenticated using (user_id = (select auth.uid()));
create policy notifications_update_own on public.notifications for update to authenticated using (user_id = (select auth.uid())) with check (user_id = (select auth.uid()));

create policy threads_participant on public.chat_threads for select to authenticated using (mother_id = (select auth.uid()) or midwife_id = (select auth.uid()));
create policy threads_insert_participant on public.chat_threads for insert to authenticated with check (
  (mother_id = (select auth.uid()) and private.is_assigned_midwife(mother_id, midwife_id))
  or (midwife_id = (select auth.uid()) and private.is_assigned_midwife(mother_id))
);
create policy threads_update_participant on public.chat_threads for update to authenticated using (mother_id = (select auth.uid()) or midwife_id = (select auth.uid())) with check (mother_id = (select auth.uid()) or midwife_id = (select auth.uid()));

create policy messages_participant on public.chat_messages for select to authenticated using (
  exists (select 1 from public.chat_threads ct where ct.id = thread_id and (ct.mother_id = (select auth.uid()) or ct.midwife_id = (select auth.uid())))
);
create policy messages_send on public.chat_messages for insert to authenticated with check (
  sender_id = (select auth.uid()) and exists (
    select 1 from public.chat_threads ct where ct.id = thread_id
      and ((ct.mother_id = sender_id and ct.midwife_id = receiver_id) or (ct.midwife_id = sender_id and ct.mother_id = receiver_id))
  )
);
create policy messages_mark_read on public.chat_messages for update to authenticated using (receiver_id = (select auth.uid())) with check (receiver_id = (select auth.uid()));

create policy anc_read on public.anc_schedules for select to authenticated using (private.can_access_mother(mother_id));
create policy anc_write_midwife on public.anc_schedules for all to authenticated using (midwife_id = (select auth.uid()) and private.is_assigned_midwife(mother_id)) with check (midwife_id = (select auth.uid()) and private.is_assigned_midwife(mother_id));
create policy referrals_read on public.referrals for select to authenticated using (private.can_access_mother(mother_id));
create policy referrals_write_midwife on public.referrals for all to authenticated using (midwife_id = (select auth.uid()) and private.is_assigned_midwife(mother_id)) with check (midwife_id = (select auth.uid()) and private.is_assigned_midwife(mother_id));
create policy postpartum_read on public.postpartum_followups for select to authenticated using (private.can_access_mother(mother_id));
create policy postpartum_write_midwife on public.postpartum_followups for all to authenticated using (midwife_id = (select auth.uid()) and private.is_assigned_midwife(mother_id)) with check (midwife_id = (select auth.uid()) and private.is_assigned_midwife(mother_id));

create policy audit_insert_own on public.audit_logs for insert to authenticated with check (actor_id = (select auth.uid()) and created_by = (select auth.uid()));
create policy devices_own on public.user_devices for all to authenticated using (user_id = (select auth.uid())) with check (user_id = (select auth.uid()));
create policy sync_own on public.sync_operations for all to authenticated using (user_id = (select auth.uid())) with check (user_id = (select auth.uid()));
create policy settings_read on public.app_settings for select to authenticated using (deleted_at is null);

grant usage on schema public to anon, authenticated;
grant usage on schema private to authenticated;
grant select, insert, update, delete on all tables in schema public to authenticated;
grant execute on function private.current_app_role() to authenticated;
grant execute on function private.is_assigned_midwife(uuid, uuid) to authenticated;
grant execute on function private.can_access_mother(uuid) to authenticated;

alter publication supabase_realtime add table public.chat_messages;
alter publication supabase_realtime add table public.notifications;
alter publication supabase_realtime add table public.appointments;

commit;
