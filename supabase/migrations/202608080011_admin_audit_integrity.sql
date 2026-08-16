begin;

create or replace function private.protect_audit_log_integrity()
returns trigger
language plpgsql
set search_path = public, pg_temp
as $$
begin
  if auth.uid() is not null then
    raise exception 'Audit log bersifat append-only dan tidak dapat diubah atau dihapus.'
      using errcode = '42501';
  end if;
  if tg_op = 'DELETE' then
    return old;
  end if;
  return new;
end;
$$;

drop trigger if exists trg_audit_logs_append_only on public.audit_logs;
create trigger trg_audit_logs_append_only
before update or delete on public.audit_logs
for each row execute function private.protect_audit_log_integrity();

drop policy if exists admin_manage on public.audit_logs;
drop policy if exists audit_update_own on public.audit_logs;
drop policy if exists audit_delete_own on public.audit_logs;

comment on function private.protect_audit_log_integrity() is
  'Audit pengguna dan tindakan administratif bersifat append-only untuk seluruh sesi aplikasi.';

commit;
