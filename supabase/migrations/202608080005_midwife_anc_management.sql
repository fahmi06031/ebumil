begin;

create or replace function private.validate_anc_scope()
returns trigger
language plpgsql
security definer
set search_path = public, pg_temp
as $$
begin
  if not private.is_pregnancy_of_mother(new.pregnancy_id, new.mother_id) then
    raise exception 'Profil kehamilan tidak sesuai dengan ibu pada jadwal ANC.'
      using errcode = '23514';
  end if;
  return new;
end;
$$;

create or replace function private.protect_anc_identity()
returns trigger
language plpgsql
set search_path = public, pg_temp
as $$
begin
  if auth.uid() is not null and private.current_app_role() = 'BIDAN' then
    if new.id <> old.id
      or new.pregnancy_id <> old.pregnancy_id
      or new.mother_id <> old.mother_id
      or new.midwife_id <> old.midwife_id
      or new.created_at <> old.created_at
      or new.created_by is distinct from old.created_by
      or new.deleted_at is distinct from old.deleted_at
      or new.is_active <> old.is_active then
      raise exception 'Identitas dan histori jadwal ANC tidak boleh dipindahkan atau dihapus.'
        using errcode = '42501';
    end if;
  end if;
  return new;
end;
$$;

drop trigger if exists trg_anc_validate_scope on public.anc_schedules;
create trigger trg_anc_validate_scope
before insert or update on public.anc_schedules
for each row execute function private.validate_anc_scope();

drop trigger if exists trg_anc_protect_identity on public.anc_schedules;
create trigger trg_anc_protect_identity
before update on public.anc_schedules
for each row execute function private.protect_anc_identity();

drop policy if exists anc_write_midwife on public.anc_schedules;
create policy anc_insert_assigned_midwife on public.anc_schedules for insert to authenticated
with check (
  private.current_app_role() = 'BIDAN'
  and midwife_id = (select auth.uid())
  and private.is_assigned_midwife(mother_id)
  and private.is_pregnancy_of_mother(pregnancy_id, mother_id)
);

create policy anc_update_assigned_midwife on public.anc_schedules for update to authenticated
using (
  private.current_app_role() = 'BIDAN'
  and private.is_assigned_midwife(mother_id)
)
with check (
  private.current_app_role() = 'BIDAN'
  and private.is_assigned_midwife(mother_id)
  and private.is_pregnancy_of_mother(pregnancy_id, mother_id)
);

comment on policy anc_update_assigned_midwife on public.anc_schedules is
  'Bidan dengan assignment aktif dapat menjadwalkan ulang dan memperbarui status ANC tanpa menghapus histori.';

commit;
