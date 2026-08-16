begin;

create or replace function private.reject_admin_medical_mutation()
returns trigger
language plpgsql
set search_path = public, pg_temp
as $$
begin
  if auth.uid() is not null and private.current_app_role() = 'ADMIN' then
    raise exception 'Admin hanya memiliki akses baca pada data klinis.'
      using errcode = '42501';
  end if;
  if tg_op = 'DELETE' then
    return old;
  end if;
  return new;
end;
$$;

do $$
declare
  medical_table text;
begin
  foreach medical_table in array array[
    'pregnancy_profiles',
    'checkups',
    'anc_schedules',
    'referrals',
    'postpartum_followups'
  ] loop
    execute format(
      'drop trigger if exists trg_admin_medical_read_only on public.%I',
      medical_table
    );
    execute format(
      'create trigger trg_admin_medical_read_only before insert or update or delete on public.%I for each row execute function private.reject_admin_medical_mutation()',
      medical_table
    );
    execute format(
      'drop policy if exists admin_manage on public.%I',
      medical_table
    );
  end loop;
end $$;

comment on function private.reject_admin_medical_mutation() is
  'Pertahanan berlapis: Admin aplikasi hanya membaca data klinis; mutasi klinis dilakukan Bidan sesuai assignment dan policy khusus.';

commit;
