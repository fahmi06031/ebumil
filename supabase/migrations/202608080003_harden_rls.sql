begin;

alter table public.profiles
  add column if not exists phone text
  check (phone is null or length(btrim(phone)) between 6 and 24);

create or replace function private.current_actor_is_active()
returns boolean
language sql
stable
security definer
set search_path = public, pg_temp
as $$
  select exists (
    select 1 from public.profiles
    where id = (select auth.uid())
      and is_active
      and deleted_at is null
  );
$$;

create or replace function private.protect_profile_privileged_fields()
returns trigger
language plpgsql
set search_path = public, pg_temp
as $$
begin
  if auth.uid() is not null and coalesce(private.current_app_role(), '') <> 'ADMIN' then
    if new.id <> auth.uid()
      or (to_jsonb(new) - array['name', 'phone', 'updated_at', 'updated_by', 'version'])
         is distinct from
         (to_jsonb(old) - array['name', 'phone', 'updated_at', 'updated_by', 'version']) then
      raise exception 'Pengguna hanya dapat mengubah nama dan nomor telepon miliknya.'
        using errcode = '42501';
    end if;
  end if;
  return new;
end;
$$;

create or replace function private.protect_chat_message_read_fields()
returns trigger
language plpgsql
set search_path = public, pg_temp
as $$
begin
  if auth.uid() is not null and coalesce(private.current_app_role(), '') <> 'ADMIN' then
    if new.receiver_id <> auth.uid()
      or (to_jsonb(new) - array['status', 'read_at', 'updated_at', 'updated_by', 'version'])
         is distinct from
         (to_jsonb(old) - array['status', 'read_at', 'updated_at', 'updated_by', 'version']) then
      raise exception 'Penerima hanya dapat memperbarui status baca pesan.'
        using errcode = '42501';
    end if;
  end if;
  return new;
end;
$$;

drop trigger if exists trg_chat_messages_protect_read on public.chat_messages;
create trigger trg_chat_messages_protect_read
before update on public.chat_messages
for each row execute function private.protect_chat_message_read_fields();

drop policy if exists profiles_read_related on public.profiles;
create policy profiles_read_related on public.profiles for select to authenticated using (
  id = (select auth.uid())
  or (
    private.current_app_role() = 'BIDAN'
    and role = 'IBU_HAMIL'
    and private.is_assigned_midwife(id)
  )
);

drop policy if exists profiles_update_self on public.profiles;
create policy profiles_update_self on public.profiles for update to authenticated
using (id = (select auth.uid()))
with check (id = (select auth.uid()));

drop policy if exists pregnancies_insert_mother on public.pregnancy_profiles;
drop policy if exists pregnancies_update_assigned on public.pregnancy_profiles;
create policy pregnancies_update_assigned on public.pregnancy_profiles for update to authenticated
using (private.current_app_role() = 'BIDAN' and private.is_assigned_midwife(mother_id))
with check (private.current_app_role() = 'BIDAN' and private.is_assigned_midwife(mother_id));

drop policy if exists appointments_read on public.appointments;
create policy appointments_read on public.appointments for select to authenticated using (
  mother_id = (select auth.uid())
  or (
    midwife_id = (select auth.uid())
    and private.is_assigned_midwife(mother_id)
  )
);

drop policy if exists appointments_insert_participant on public.appointments;
create policy appointments_insert_participant on public.appointments for insert to authenticated with check (
  (
    mother_id = (select auth.uid())
    and status = 'PENDING'
    and private.is_assigned_midwife(mother_id, midwife_id)
  )
  or (
    midwife_id = (select auth.uid())
    and private.is_assigned_midwife(mother_id)
  )
);

drop policy if exists appointments_update_participant on public.appointments;
drop policy if exists appointments_update_mother_pending on public.appointments;
drop policy if exists appointments_update_assigned_midwife on public.appointments;
create policy appointments_update_mother_pending on public.appointments for update to authenticated
using (mother_id = (select auth.uid()) and status = 'PENDING')
with check (
  mother_id = (select auth.uid())
  and status = 'PENDING'
  and private.is_assigned_midwife(mother_id, midwife_id)
);
create policy appointments_update_assigned_midwife on public.appointments for update to authenticated
using (midwife_id = (select auth.uid()) and private.is_assigned_midwife(mother_id))
with check (midwife_id = (select auth.uid()) and private.is_assigned_midwife(mother_id));

drop policy if exists notifications_update_own on public.notifications;

drop policy if exists threads_participant on public.chat_threads;
create policy threads_participant on public.chat_threads for select to authenticated using (
  mother_id = (select auth.uid())
  or (
    midwife_id = (select auth.uid())
    and private.is_assigned_midwife(mother_id)
  )
);

drop policy if exists threads_update_participant on public.chat_threads;
drop policy if exists threads_update_assigned_midwife on public.chat_threads;
create policy threads_update_assigned_midwife on public.chat_threads for update to authenticated
using (midwife_id = (select auth.uid()) and private.is_assigned_midwife(mother_id))
with check (midwife_id = (select auth.uid()) and private.is_assigned_midwife(mother_id));

drop policy if exists messages_participant on public.chat_messages;
create policy messages_participant on public.chat_messages for select to authenticated using (
  exists (
    select 1 from public.chat_threads ct
    where ct.id = thread_id
      and (
        ct.mother_id = (select auth.uid())
        or (
          ct.midwife_id = (select auth.uid())
          and private.is_assigned_midwife(ct.mother_id)
        )
      )
  )
);

drop policy if exists messages_send on public.chat_messages;
create policy messages_send on public.chat_messages for insert to authenticated with check (
  sender_id = (select auth.uid())
  and exists (
    select 1 from public.chat_threads ct
    where ct.id = thread_id
      and (
        (ct.mother_id = sender_id and ct.midwife_id = receiver_id)
        or (
          ct.midwife_id = sender_id
          and ct.mother_id = receiver_id
          and private.is_assigned_midwife(ct.mother_id)
        )
      )
  )
);

drop policy if exists messages_mark_read on public.chat_messages;
create policy messages_mark_read on public.chat_messages for update to authenticated
using (receiver_id = (select auth.uid()))
with check (receiver_id = (select auth.uid()));

do $$
declare t text;
begin
  foreach t in array array[
    'profiles','pregnancy_profiles','pregnancy_assignments','checkups','appointments',
    'education_articles','notifications','chat_threads','chat_messages','anc_schedules',
    'referrals','postpartum_followups','audit_logs','user_devices','sync_operations','app_settings'
  ] loop
    execute format('alter table public.%I enable row level security', t);
    execute format('drop policy if exists active_account_only on public.%I', t);
    execute format(
      'create policy active_account_only on public.%I as restrictive for all to authenticated using (private.current_actor_is_active()) with check (private.current_actor_is_active())',
      t
    );
  end loop;
end $$;

grant execute on function private.current_actor_is_active() to authenticated;

comment on function private.current_actor_is_active() is
  'Restrictive RLS gate: every authenticated query requires an active, non-deleted profile.';
comment on column public.profiles.phone is
  'Nomor telepon yang boleh diperbarui oleh pemilik profil bersama nama.';

commit;
