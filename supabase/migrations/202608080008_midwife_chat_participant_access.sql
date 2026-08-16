begin;

create or replace function private.is_active_chat_pair(
  p_mother_id uuid,
  p_midwife_id uuid
)
returns boolean
language sql
stable
security definer
set search_path = public, pg_temp
as $$
  select private.is_assigned_midwife(p_mother_id, p_midwife_id)
    and exists (
      select 1
      from public.profiles mother
      join public.profiles midwife on midwife.id = p_midwife_id
      where mother.id = p_mother_id
        and mother.role = 'IBU_HAMIL'
        and mother.is_active
        and mother.deleted_at is null
        and midwife.role = 'BIDAN'
        and midwife.is_active
        and midwife.deleted_at is null
    );
$$;

create or replace function private.can_access_chat_thread(p_thread_id uuid)
returns boolean
language sql
stable
security definer
set search_path = public, pg_temp
as $$
  select exists (
    select 1
    from public.chat_threads thread
    where thread.id = p_thread_id
      and thread.deleted_at is null
      and (
        private.current_app_role() = 'ADMIN'
        or thread.mother_id = (select auth.uid())
        or (
          private.current_app_role() = 'BIDAN'
          and thread.midwife_id = (select auth.uid())
          and private.is_active_chat_pair(thread.mother_id, thread.midwife_id)
        )
      )
  );
$$;

create or replace function private.protect_chat_thread_identity()
returns trigger
language plpgsql
set search_path = public, pg_temp
as $$
begin
  if auth.uid() is not null and coalesce(private.current_app_role(), '') <> 'ADMIN' then
    if new.id is distinct from old.id
      or new.mother_id is distinct from old.mother_id
      or new.midwife_id is distinct from old.midwife_id
      or new.is_active is distinct from old.is_active
      or new.created_at is distinct from old.created_at
      or new.created_by is distinct from old.created_by
      or new.deleted_at is distinct from old.deleted_at then
      raise exception 'Peserta dan histori thread chat tidak dapat diubah.'
        using errcode = '42501';
    end if;
  end if;
  return new;
end;
$$;

drop trigger if exists trg_chat_threads_protect_identity on public.chat_threads;
create trigger trg_chat_threads_protect_identity
before update on public.chat_threads
for each row execute function private.protect_chat_thread_identity();

drop policy if exists threads_participant on public.chat_threads;
create policy threads_participant on public.chat_threads for select to authenticated
using (private.can_access_chat_thread(id));

drop policy if exists threads_insert_participant on public.chat_threads;
create policy threads_insert_participant on public.chat_threads for insert to authenticated
with check (
  deleted_at is null
  and is_active
  and created_by = (select auth.uid())
  and private.is_active_chat_pair(mother_id, midwife_id)
  and (
    mother_id = (select auth.uid())
    or midwife_id = (select auth.uid())
  )
);

drop policy if exists threads_update_participant on public.chat_threads;
drop policy if exists threads_update_assigned_midwife on public.chat_threads;
create policy threads_touch_active_participant on public.chat_threads for update to authenticated
using (
  is_active
  and deleted_at is null
  and private.is_active_chat_pair(mother_id, midwife_id)
  and (mother_id = (select auth.uid()) or midwife_id = (select auth.uid()))
)
with check (
  is_active
  and deleted_at is null
  and private.is_active_chat_pair(mother_id, midwife_id)
  and (mother_id = (select auth.uid()) or midwife_id = (select auth.uid()))
);

drop policy if exists messages_participant on public.chat_messages;
create policy messages_participant on public.chat_messages for select to authenticated
using (deleted_at is null and private.can_access_chat_thread(thread_id));

drop policy if exists messages_send on public.chat_messages;
create policy messages_send on public.chat_messages for insert to authenticated
with check (
  sender_id = (select auth.uid())
  and created_by = (select auth.uid())
  and deleted_at is null
  and read_at is null
  and message_type = 'TEXT'
  and status in ('QUEUED', 'SENT')
  and exists (
    select 1
    from public.chat_threads thread
    where thread.id = thread_id
      and thread.is_active
      and thread.deleted_at is null
      and private.is_active_chat_pair(thread.mother_id, thread.midwife_id)
      and (
        (thread.mother_id = sender_id and thread.midwife_id = receiver_id)
        or (thread.midwife_id = sender_id and thread.mother_id = receiver_id)
      )
  )
);

drop policy if exists messages_mark_read on public.chat_messages;
create policy messages_mark_read on public.chat_messages for update to authenticated
using (
  receiver_id = (select auth.uid())
  and deleted_at is null
  and private.can_access_chat_thread(thread_id)
)
with check (
  receiver_id = (select auth.uid())
  and deleted_at is null
  and private.can_access_chat_thread(thread_id)
);

grant execute on function private.is_active_chat_pair(uuid, uuid) to authenticated;
grant execute on function private.can_access_chat_thread(uuid) to authenticated;

commit;
