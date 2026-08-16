begin;

create or replace function private.is_pregnancy_of_mother(
  p_pregnancy_id uuid,
  p_mother_id uuid
)
returns boolean
language sql
stable
security definer
set search_path = public, pg_temp
as $$
  select exists (
    select 1
    from public.pregnancy_profiles pp
    where pp.id = p_pregnancy_id
      and pp.mother_id = p_mother_id
      and pp.deleted_at is null
  );
$$;

create or replace function private.validate_checkup_scope()
returns trigger
language plpgsql
security definer
set search_path = public, pg_temp
as $$
begin
  if new.pregnancy_id is null then
    select pp.id into new.pregnancy_id
    from public.pregnancy_profiles pp
    where pp.mother_id = new.mother_id
      and pp.is_active
      and pp.deleted_at is null
    order by pp.created_at desc
    limit 1;
  end if;

  if new.pregnancy_id is null
    or not private.is_pregnancy_of_mother(new.pregnancy_id, new.mother_id) then
    raise exception 'Profil kehamilan tidak sesuai dengan ibu yang diperiksa.'
      using errcode = '23514';
  end if;
  return new;
end;
$$;

create or replace function private.protect_checkup_identity()
returns trigger
language plpgsql
set search_path = public, pg_temp
as $$
begin
  if auth.uid() is not null and private.current_app_role() = 'BIDAN' then
    if new.id <> old.id
      or new.pregnancy_id is distinct from old.pregnancy_id
      or new.mother_id <> old.mother_id
      or new.midwife_id <> old.midwife_id
      or new.checked_at <> old.checked_at
      or new.created_at <> old.created_at
      or new.created_by is distinct from old.created_by
      or new.deleted_at is distinct from old.deleted_at
      or new.is_active <> old.is_active then
      raise exception 'Identitas pemeriksaan dan histori tidak boleh dipindahkan atau dihapus.'
        using errcode = '42501';
    end if;

    if (
      new.gestational_weeks is distinct from old.gestational_weeks
      or new.notes is distinct from old.notes
      or new.status is distinct from old.status
    ) and length(btrim(coalesce(new.correction_reason, ''))) < 5 then
      raise exception 'Alasan koreksi pemeriksaan minimal 5 karakter.'
        using errcode = '23514';
    end if;
  end if;
  return new;
end;
$$;

drop trigger if exists trg_checkups_validate_scope on public.checkups;
create trigger trg_checkups_validate_scope
before insert or update on public.checkups
for each row execute function private.validate_checkup_scope();

drop trigger if exists trg_checkups_protect_identity on public.checkups;
create trigger trg_checkups_protect_identity
before update on public.checkups
for each row execute function private.protect_checkup_identity();

drop policy if exists checkups_insert_midwife on public.checkups;
create policy checkups_insert_midwife on public.checkups for insert to authenticated
with check (
  private.current_app_role() = 'BIDAN'
  and midwife_id = (select auth.uid())
  and private.is_assigned_midwife(mother_id)
  and private.is_pregnancy_of_mother(pregnancy_id, mother_id)
);

drop policy if exists checkups_update_midwife on public.checkups;
create policy checkups_update_assigned_midwife on public.checkups for update to authenticated
using (
  private.current_app_role() = 'BIDAN'
  and private.is_assigned_midwife(mother_id)
)
with check (
  private.current_app_role() = 'BIDAN'
  and private.is_assigned_midwife(mother_id)
  and private.is_pregnancy_of_mother(pregnancy_id, mother_id)
);

grant execute on function private.is_pregnancy_of_mother(uuid, uuid) to authenticated;

comment on policy checkups_update_assigned_midwife on public.checkups is
  'Bidan aktif dapat mengoreksi pemeriksaan ibu dampingannya; identitas row tetap immutable dan koreksi wajib beralasan.';

commit;
