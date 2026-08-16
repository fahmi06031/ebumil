begin;

-- Signup publik tidak boleh mengambil role dari user metadata. Akun BIDAN dan
-- ADMIN hanya dibuat melalui Edge Function admin-users yang memverifikasi role
-- pemanggil menggunakan service_role di sisi server.
create or replace function private.handle_new_auth_user()
returns trigger
language plpgsql
security definer
set search_path = public, pg_temp
as $$
begin
  insert into public.profiles (
    id,
    name,
    email,
    role,
    consent_accepted_at,
    created_by
  )
  values (
    new.id,
    coalesce(
      nullif(btrim(new.raw_user_meta_data ->> 'name'), ''),
      split_part(new.email, '@', 1)
    ),
    new.email,
    'IBU_HAMIL',
    timezone('utc', now()),
    new.id
  )
  on conflict (id) do nothing;
  return new;
end;
$$;

revoke all on function private.handle_new_auth_user() from public, anon, authenticated;

comment on function private.handle_new_auth_user() is
  'Membuat profil signup publik dengan role tetap IBU_HAMIL; metadata role klien diabaikan.';

commit;
