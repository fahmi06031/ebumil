begin;

create or replace function private.protect_referral_management()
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
      or new.referred_at <> old.referred_at
      or new.created_at <> old.created_at
      or new.created_by is distinct from old.created_by
      or new.deleted_at is distinct from old.deleted_at
      or new.is_active <> old.is_active then
      raise exception 'Identitas dan histori rujukan tidak boleh dipindahkan atau dihapus.'
        using errcode = '42501';
    end if;

    if old.status <> 'DRAFT' and (
      new.destination_facility is distinct from old.destination_facility
      or new.reason is distinct from old.reason
      or new.priority is distinct from old.priority
    ) then
      raise exception 'Fasilitas, alasan, dan prioritas terkunci setelah draft dikirim.'
        using errcode = '42501';
    end if;

    v_allowed := new.status = old.status
      or (old.status = 'DRAFT' and new.status in ('DIKIRIM', 'DIBATALKAN'))
      or (old.status = 'DIKIRIM' and new.status in ('DITERIMA', 'DIBATALKAN'))
      or (old.status = 'DITERIMA' and new.status in ('DIPROSES', 'DIBATALKAN'))
      or (old.status = 'DIPROSES' and new.status in ('SELESAI', 'DIBATALKAN'));
    if not v_allowed then
      raise exception 'Transisi status rujukan tidak diizinkan.'
        using errcode = '23514';
    end if;

    if new.status = 'DIBATALKAN'
      and length(btrim(coalesce(new.notes, ''))) < 3 then
      raise exception 'Alasan pembatalan rujukan wajib diisi.'
        using errcode = '23514';
    end if;
    if new.status = 'SELESAI' and new.completed_at is null then
      new.completed_at := now();
    elsif new.status <> 'SELESAI' then
      new.completed_at := null;
    end if;
  end if;
  return new;
end;
$$;

drop trigger if exists trg_referrals_protect_management on public.referrals;
create trigger trg_referrals_protect_management
before update on public.referrals
for each row execute function private.protect_referral_management();

drop policy if exists referrals_write_midwife on public.referrals;
create policy referrals_insert_assigned_midwife on public.referrals for insert to authenticated
with check (
  private.current_app_role() = 'BIDAN'
  and midwife_id = (select auth.uid())
  and private.is_assigned_midwife(mother_id)
  and status = 'DRAFT'
);

create policy referrals_update_assigned_midwife on public.referrals for update to authenticated
using (
  private.current_app_role() = 'BIDAN'
  and private.is_assigned_midwife(mother_id)
)
with check (
  private.current_app_role() = 'BIDAN'
  and private.is_assigned_midwife(mother_id)
);

comment on policy referrals_update_assigned_midwife on public.referrals is
  'Bidan dengan assignment aktif dapat memproses rujukan ibu dampingannya tanpa delete permanen.';

commit;
