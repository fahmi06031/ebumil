begin;

create or replace function private.protect_appointment_processing()
returns trigger
language plpgsql
set search_path = public, pg_temp
as $$
declare
  v_allowed boolean := false;
begin
  if auth.uid() is not null and private.current_app_role() = 'BIDAN' then
    if new.id <> old.id
      or new.mother_id <> old.mother_id
      or new.midwife_id <> old.midwife_id
      or new.purpose <> old.purpose
      or new.rescheduled_from_id is distinct from old.rescheduled_from_id
      or new.created_at <> old.created_at
      or new.created_by is distinct from old.created_by
      or new.deleted_at is distinct from old.deleted_at
      or new.is_active <> old.is_active then
      raise exception 'Identitas, tujuan, dan histori janji temu tidak boleh diubah Bidan.'
        using errcode = '42501';
    end if;

    v_allowed := new.status = old.status
      or (old.status = 'PENDING' and new.status in ('APPROVED', 'RESCHEDULED', 'REJECTED'))
      or (old.status = 'APPROVED' and new.status in ('RESCHEDULED', 'COMPLETED'))
      or (old.status = 'RESCHEDULED' and new.status in ('APPROVED', 'COMPLETED', 'REJECTED'));
    if not v_allowed then
      raise exception 'Transisi status janji temu tidak diizinkan.'
        using errcode = '23514';
    end if;

    if new.status = 'RESCHEDULED' and new.requested_at = old.requested_at then
      raise exception 'Jadwal baru wajib berbeda dari jadwal sebelumnya.'
        using errcode = '23514';
    end if;
    if new.status <> 'RESCHEDULED'
      and new.requested_at is distinct from old.requested_at then
      raise exception 'Waktu hanya dapat diubah melalui proses jadwal ulang.'
        using errcode = '42501';
    end if;
    if new.status = 'COMPLETED' and new.requested_at > now() then
      raise exception 'Janji mendatang belum dapat ditandai selesai.'
        using errcode = '23514';
    end if;
  end if;
  return new;
end;
$$;

create or replace function private.prevent_appointment_overlap()
returns trigger
language plpgsql
security definer
set search_path = public, pg_temp
as $$
begin
  if new.deleted_at is not null
    or not new.is_active
    or new.status in ('CANCELLED', 'REJECTED', 'COMPLETED') then
    return new;
  end if;

  perform pg_advisory_xact_lock(hashtextextended(new.midwife_id::text, 0));
  if exists (
    select 1
    from public.appointments other
    where other.id <> new.id
      and other.midwife_id = new.midwife_id
      and other.deleted_at is null
      and other.is_active
      and other.status not in ('CANCELLED', 'REJECTED', 'COMPLETED')
      and new.requested_at < coalesce(other.end_at, other.requested_at + interval '30 minutes')
      and coalesce(new.end_at, new.requested_at + interval '30 minutes') > other.requested_at
  ) then
    raise exception 'Slot pelayanan Bidan sudah digunakan.' using errcode = '23P01';
  end if;
  return new;
end;
$$;

drop trigger if exists trg_appointments_protect_processing on public.appointments;
create trigger trg_appointments_protect_processing
before update on public.appointments
for each row execute function private.protect_appointment_processing();

drop trigger if exists trg_appointments_prevent_overlap on public.appointments;
create trigger trg_appointments_prevent_overlap
before insert or update of requested_at, end_at, status, midwife_id, is_active, deleted_at
on public.appointments
for each row execute function private.prevent_appointment_overlap();

drop policy if exists appointments_update_assigned_midwife on public.appointments;
create policy appointments_process_designated_midwife on public.appointments for update to authenticated
using (
  private.current_app_role() = 'BIDAN'
  and midwife_id = (select auth.uid())
  and private.is_assigned_midwife(mother_id)
)
with check (
  private.current_app_role() = 'BIDAN'
  and midwife_id = (select auth.uid())
  and private.is_assigned_midwife(mother_id)
);

comment on policy appointments_process_designated_midwife on public.appointments is
  'Hanya Bidan penerima dengan assignment aktif yang dapat memproses janji melalui transisi status tervalidasi.';

commit;
