begin;

alter table public.checkups
  add column if not exists revision_of_id uuid references public.checkups(id) on delete restrict,
  add column if not exists revision_number integer not null default 1 check (revision_number > 0),
  add column if not exists superseded_at timestamptz;

alter table public.chat_messages
  add column if not exists client_message_id uuid,
  add column if not exists delivered_at timestamptz;

alter table public.postpartum_followups
  add column if not exists is_active boolean not null default true;

create unique index if not exists uq_chat_message_client_id
  on public.chat_messages(sender_id, client_message_id)
  where client_message_id is not null and deleted_at is null;
create unique index if not exists uq_checkup_revision
  on public.checkups(revision_of_id, revision_number)
  where revision_of_id is not null and deleted_at is null;

create or replace function private.protect_checkup_clinical_history()
returns trigger language plpgsql set search_path = public, pg_temp as $$
begin
  if new.mother_id is distinct from old.mother_id
    or new.midwife_id is distinct from old.midwife_id
    or new.pregnancy_id is distinct from old.pregnancy_id
    or new.checked_at is distinct from old.checked_at
    or new.gestational_weeks is distinct from old.gestational_weeks
    or new.status is distinct from old.status
    or new.notes is distinct from old.notes
    or new.correction_reason is distinct from old.correction_reason
    or new.revision_of_id is distinct from old.revision_of_id
    or new.revision_number is distinct from old.revision_number then
    raise exception 'Hasil pemeriksaan bersifat append-only; buat revisi baru.' using errcode = '23514';
  end if;
  return new;
end;
$$;

drop trigger if exists trg_checkups_immutable_clinical on public.checkups;
create trigger trg_checkups_immutable_clinical
before update on public.checkups for each row
execute function private.protect_checkup_clinical_history();

create or replace function private.can_access_chat_thread(p_thread_id uuid)
returns boolean language sql stable security definer
set search_path = public, pg_temp as $$
  select exists (
    select 1 from public.chat_threads thread
    where thread.id = p_thread_id and thread.deleted_at is null
      and (
        thread.mother_id = (select auth.uid())
        or (thread.midwife_id = (select auth.uid())
          and private.is_active_chat_pair(thread.mother_id, thread.midwife_id))
      )
  );
$$;

alter table public.sync_change_log
  drop constraint if exists sync_change_log_entity_type_check;
alter table public.sync_change_log
  add constraint sync_change_log_entity_type_check check (entity_type in (
    'PROFILE','PREGNANCY','ASSIGNMENT','CHECKUP','APPOINTMENT','ARTICLE',
    'NOTIFICATION','CHAT_THREAD','CHAT_MESSAGE','ANC','REFERRAL','POSTPARTUM',
    'SETTING','AUDIT'
  ));

create or replace function private.capture_sync_change()
returns trigger language plpgsql security definer
set search_path = public, pg_temp as $$
declare v_row jsonb; v_type text; v_operation text; v_actor uuid;
begin
  v_row := case when tg_op = 'DELETE' then to_jsonb(old) else to_jsonb(new) end;
  v_type := case tg_table_name
    when 'profiles' then 'PROFILE'
    when 'pregnancy_profiles' then 'PREGNANCY'
    when 'pregnancy_assignments' then 'ASSIGNMENT'
    when 'checkups' then 'CHECKUP'
    when 'appointments' then 'APPOINTMENT'
    when 'education_articles' then 'ARTICLE'
    when 'notifications' then 'NOTIFICATION'
    when 'chat_threads' then 'CHAT_THREAD'
    when 'chat_messages' then 'CHAT_MESSAGE'
    when 'anc_schedules' then 'ANC'
    when 'referrals' then 'REFERRAL'
    when 'postpartum_followups' then 'POSTPARTUM'
    when 'app_settings' then 'SETTING'
    when 'audit_logs' then 'AUDIT'
    else null end;
  if v_type is null then return case when tg_op = 'DELETE' then old else new end; end if;
  v_operation := case when tg_op = 'DELETE' or nullif(v_row ->> 'deleted_at', '') is not null then 'DELETE' else 'UPSERT' end;
  v_actor := coalesce(auth.uid(), nullif(v_row ->> 'updated_by', '')::uuid,
    nullif(v_row ->> 'created_by', '')::uuid, nullif(v_row ->> 'actor_id', '')::uuid);
  insert into public.sync_change_log(entity_type, entity_id, operation, row_data, actor_id)
    values(v_type, (v_row ->> 'id')::uuid, v_operation, v_row, v_actor);
  return case when tg_op = 'DELETE' then old else new end;
end;
$$;

do $$ declare t text;
begin
  foreach t in array array[
    'profiles','pregnancy_profiles','pregnancy_assignments','checkups','appointments',
    'education_articles','notifications','chat_threads','chat_messages','anc_schedules',
    'referrals','postpartum_followups','app_settings','audit_logs'
  ] loop
    execute format('drop trigger if exists trg_%I_sync_change on public.%I', t, t);
    execute format('create trigger trg_%I_sync_change after insert or update or delete on public.%I for each row execute function private.capture_sync_change()', t, t);
  end loop;
end $$;

create or replace function private.notify_new_chat_message()
returns trigger language plpgsql security definer
set search_path = public, pg_temp as $$
begin
  insert into public.notifications(user_id, type, title, message, created_by, updated_by)
  values(new.receiver_id, 'CHAT', 'Pesan baru',
    case when new.message_type = 'SYSTEM' then new.body else 'Anda menerima pesan baru.' end,
    new.sender_id, new.sender_id);
  return new;
end;
$$;
drop trigger if exists trg_chat_message_notification on public.chat_messages;
create trigger trg_chat_message_notification after insert on public.chat_messages
for each row execute function private.notify_new_chat_message();

create or replace function private.emit_clinical_system_message()
returns trigger language plpgsql security definer
set search_path = public, pg_temp as $$
declare v_thread uuid; v_body text; v_mother uuid; v_midwife uuid;
begin
  v_mother := new.mother_id; v_midwife := new.midwife_id;
  if tg_table_name = 'checkups' then
    if tg_op <> 'INSERT' then return new; end if;
    v_body := 'Pemeriksaan baru telah tersedia.';
  elsif tg_table_name = 'appointments' then
    if tg_op = 'UPDATE' and new.status is not distinct from old.status then return new; end if;
    v_body := 'Status janji temu: ' || new.status || '.';
  elsif tg_table_name = 'anc_schedules' then
    if tg_op = 'UPDATE' and new.status is not distinct from old.status then return new; end if;
    v_body := 'Status jadwal ANC: ' || new.status || '.';
  elsif tg_table_name = 'referrals' then
    if tg_op = 'UPDATE' and new.status is not distinct from old.status then return new; end if;
    v_body := 'Status rujukan: ' || new.status || '.';
  else return new; end if;
  select id into v_thread from public.chat_threads
    where mother_id = v_mother and midwife_id = v_midwife
      and is_active and deleted_at is null limit 1;
  if v_thread is null then return new; end if;
  insert into public.chat_messages(
    thread_id, sender_id, receiver_id, body, message_type, status, created_by, updated_by
  ) values(v_thread, v_midwife, v_mother, v_body, 'SYSTEM', 'SENT',
    coalesce(new.updated_by, new.created_by, v_midwife),
    coalesce(new.updated_by, new.created_by, v_midwife));
  return new;
end;
$$;

do $$ declare t text;
begin
  foreach t in array array['appointments','checkups','anc_schedules','referrals'] loop
    execute format('drop trigger if exists trg_%I_system_chat on public.%I', t, t);
    execute format('create trigger trg_%I_system_chat after insert or update on public.%I for each row execute function private.emit_clinical_system_message()', t, t);
  end loop;
end $$;

do $$ declare t text;
begin
  foreach t in array array[
    'pregnancy_profiles','pregnancy_assignments','checkups','appointments','education_articles',
    'notifications','chat_threads','chat_messages','anc_schedules','referrals',
    'postpartum_followups','app_settings'
  ] loop
    if not exists (
      select 1 from pg_publication_tables
      where pubname = 'supabase_realtime' and schemaname = 'public' and tablename = t
    ) then execute format('alter publication supabase_realtime add table public.%I', t); end if;
    execute format('alter table public.%I replica identity full', t);
  end loop;
end $$;

drop policy if exists chat_realtime_receive on realtime.messages;
create policy chat_realtime_receive on realtime.messages for select to authenticated
using (
  realtime.topic() like 'chat:%'
  and private.can_access_chat_thread(split_part(realtime.topic(), ':', 2)::uuid)
);
drop policy if exists chat_realtime_send on realtime.messages;
create policy chat_realtime_send on realtime.messages for insert to authenticated
with check (
  realtime.topic() like 'chat:%'
  and private.can_access_chat_thread(split_part(realtime.topic(), ':', 2)::uuid)
);

commit;
