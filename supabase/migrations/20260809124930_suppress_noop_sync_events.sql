-- Remote rows written into Drift must never create an endless update/version
-- echo if a client accidentally sends the same domain values back. Preserve
-- metadata on a semantic no-op so downstream triggers can also skip it.
create or replace function private.touch_updated_row()
returns trigger
language plpgsql
set search_path = public, pg_temp
as $$
begin
  if (to_jsonb(new) - array['updated_at', 'updated_by', 'version'])
      is not distinct from
     (to_jsonb(old) - array['updated_at', 'updated_by', 'version']) then
    new.updated_at := old.updated_at;
    new.updated_by := old.updated_by;
    new.version := old.version;
    return new;
  end if;

  new.updated_at := timezone('utc', now());
  new.version := old.version + 1;
  if new.updated_by is null then new.updated_by := auth.uid(); end if;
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

  if tg_op = 'UPDATE' then
    select coalesce(array_agg(n.key order by n.key), '{}') into v_changed
    from jsonb_each(v_row) n
    left join jsonb_each(v_old) o using (key)
    where n.value is distinct from o.value
      and n.key not in ('updated_at', 'updated_by', 'version');
    if cardinality(v_changed) = 0 then return new; end if;
  end if;

  v_entity_id := (v_row ->> 'id')::uuid;
  v_actor := coalesce(
    auth.uid(),
    nullif(v_row ->> 'updated_by', '')::uuid,
    nullif(v_row ->> 'created_by', '')::uuid
  );
  if v_actor is not null then
    select name, role into v_actor_name, v_actor_role
    from public.profiles where id = v_actor;
  end if;

  insert into public.audit_logs (
    actor_id, actor_name, actor_role, category, action, entity_type,
    entity_id, description, changed_columns, created_by
  ) values (
    v_actor, coalesce(v_actor_name, 'Sistem'), coalesce(v_actor_role, 'SISTEM'),
    'DATA', tg_op, tg_table_name, v_entity_id,
    format('%s pada %s.', tg_op, tg_table_name), v_changed, v_actor
  );
  return case when tg_op = 'DELETE' then old else new end;
end;
$$;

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
  if tg_op = 'UPDATE'
     and (to_jsonb(new) - array['updated_at', 'updated_by', 'version'])
         is not distinct from
         (to_jsonb(old) - array['updated_at', 'updated_by', 'version']) then
    return new;
  end if;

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
    else null
  end;
  if v_type is null then
    return case when tg_op = 'DELETE' then old else new end;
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
  insert into public.sync_change_log(
    entity_type, entity_id, operation, row_data, actor_id
  ) values (
    v_type, (v_row ->> 'id')::uuid, v_operation, v_row, v_actor
  );
  return case when tg_op = 'DELETE' then old else new end;
end;
$$;

-- last_seen_at is connectivity telemetry, not a user/admin business action.
-- Login and sync outcomes remain visible through explicit application audits.
drop trigger if exists trg_user_devices_audit on public.user_devices;

comment on function private.touch_updated_row() is
  'Increments version only when domain fields actually change.';
comment on function private.capture_sync_change() is
  'Appends sync cursor rows only for semantic domain changes.';
