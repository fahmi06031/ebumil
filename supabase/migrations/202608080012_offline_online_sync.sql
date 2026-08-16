begin;

alter table public.sync_operations
  add column if not exists operation_hash text,
  add column if not exists result jsonb not null default '{}';

create index if not exists idx_sync_operation_actor_created
  on public.sync_operations(user_id, created_at desc);

create table public.sync_change_log (
  sequence bigint generated always as identity primary key,
  entity_type text not null check (entity_type in (
    'PROFILE', 'APPOINTMENT', 'ARTICLE', 'CHECKUP', 'CHAT_MESSAGE',
    'ANC', 'REFERRAL', 'AUDIT'
  )),
  entity_id uuid not null,
  operation text not null check (operation in ('UPSERT', 'DELETE')),
  row_data jsonb not null,
  actor_id uuid references auth.users(id) on delete set null,
  created_at timestamptz not null default timezone('utc', now())
);

create index idx_sync_change_sequence on public.sync_change_log(sequence);
create index idx_sync_change_entity
  on public.sync_change_log(entity_type, entity_id, sequence desc);

alter table public.sync_change_log enable row level security;
revoke all on public.sync_change_log from public, anon, authenticated;
grant select, insert on public.sync_change_log to service_role;
grant usage, select on sequence public.sync_change_log_sequence_seq to service_role;

create or replace function private.capture_sync_change()
returns trigger
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
  v_row jsonb;
  v_type text;
  v_operation text;
  v_actor uuid;
begin
  v_row := case when tg_op = 'DELETE' then to_jsonb(old) else to_jsonb(new) end;
  v_type := case tg_table_name
    when 'profiles' then 'PROFILE'
    when 'appointments' then 'APPOINTMENT'
    when 'education_articles' then 'ARTICLE'
    when 'checkups' then 'CHECKUP'
    when 'chat_messages' then 'CHAT_MESSAGE'
    when 'anc_schedules' then 'ANC'
    when 'referrals' then 'REFERRAL'
    when 'audit_logs' then 'AUDIT'
    else null
  end;
  if v_type is null then
    if tg_op = 'DELETE' then return old; end if;
    return new;
  end if;

  v_operation := case
    when tg_op = 'DELETE' or nullif(v_row ->> 'deleted_at', '') is not null
      then 'DELETE'
    else 'UPSERT'
  end;
  v_actor := coalesce(
    auth.uid(),
    nullif(v_row ->> 'updated_by', '')::uuid,
    nullif(v_row ->> 'created_by', '')::uuid,
    nullif(v_row ->> 'actor_id', '')::uuid
  );

  insert into public.sync_change_log (
    entity_type, entity_id, operation, row_data, actor_id
  ) values (
    v_type,
    (v_row ->> 'id')::uuid,
    v_operation,
    v_row,
    v_actor
  );
  return case when tg_op = 'DELETE' then old else new end;
end;
$$;

do $$
declare
  t text;
begin
  foreach t in array array[
    'profiles', 'appointments', 'education_articles', 'checkups',
    'chat_messages', 'anc_schedules', 'referrals', 'audit_logs'
  ] loop
    execute format('drop trigger if exists trg_%I_sync_change on public.%I', t, t);
    execute format(
      'create trigger trg_%I_sync_change after insert or update or delete on public.%I for each row execute function private.capture_sync_change()',
      t,
      t
    );
  end loop;
end $$;

comment on table public.sync_change_log is
  'Cursor append-only untuk pull offline-online. Tidak diekspos langsung ke klien; Edge Function memfilter setiap row melalui RLS pengguna.';
comment on column public.sync_operations.operation_hash is
  'Hash payload untuk menolak penggunaan operation UUID yang sama dengan isi berbeda.';

commit;
