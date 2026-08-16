-- Production hardening after the first cloud advisor pass.

-- The sync cursor is consumed only by the JWT-protected Edge Function through
-- its service-role client. Keep an explicit deny policy so the intent is both
-- machine-auditable and visible to future maintainers.
revoke all on table public.sync_change_log from anon, authenticated;
drop policy if exists sync_change_log_no_client_access on public.sync_change_log;
create policy sync_change_log_no_client_access
on public.sync_change_log
as restrictive
for all
to authenticated
using (false)
with check (false);

-- Administrators audit metadata, not confidential consultation content.
drop policy if exists admin_read on public.chat_threads;
drop policy if exists admin_read on public.chat_messages;
drop policy if exists admin_manage on public.chat_threads;
drop policy if exists admin_manage on public.chat_messages;

-- A private, owner-folder bucket. The Flutter UI is unchanged; this prepares
-- secure profile media without making any user file public.
insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values (
  'profile-media',
  'profile-media',
  false,
  5242880,
  array['image/jpeg', 'image/png', 'image/webp']
)
on conflict (id) do update set
  public = excluded.public,
  file_size_limit = excluded.file_size_limit,
  allowed_mime_types = excluded.allowed_mime_types;

drop policy if exists profile_media_select_own on storage.objects;
create policy profile_media_select_own on storage.objects
for select to authenticated
using (
  bucket_id = 'profile-media'
  and (storage.foldername(name))[1] = (select auth.uid())::text
  and private.current_actor_is_active()
);

drop policy if exists profile_media_insert_own on storage.objects;
create policy profile_media_insert_own on storage.objects
for insert to authenticated
with check (
  bucket_id = 'profile-media'
  and (storage.foldername(name))[1] = (select auth.uid())::text
  and private.current_actor_is_active()
);

drop policy if exists profile_media_update_own on storage.objects;
create policy profile_media_update_own on storage.objects
for update to authenticated
using (
  bucket_id = 'profile-media'
  and (storage.foldername(name))[1] = (select auth.uid())::text
  and private.current_actor_is_active()
)
with check (
  bucket_id = 'profile-media'
  and (storage.foldername(name))[1] = (select auth.uid())::text
  and private.current_actor_is_active()
);

drop policy if exists profile_media_delete_own on storage.objects;
create policy profile_media_delete_own on storage.objects
for delete to authenticated
using (
  bucket_id = 'profile-media'
  and (storage.foldername(name))[1] = (select auth.uid())::text
  and private.current_actor_is_active()
);

-- PostgreSQL does not index referencing FK columns automatically. These cover
-- joins plus ON DELETE CASCADE/SET NULL checks reported by Supabase Advisor.
create index if not exists idx_anc_schedules_created_by_fk on public.anc_schedules(created_by);
create index if not exists idx_anc_schedules_pregnancy_id_fk on public.anc_schedules(pregnancy_id);
create index if not exists idx_anc_schedules_updated_by_fk on public.anc_schedules(updated_by);
create index if not exists idx_app_settings_created_by_fk on public.app_settings(created_by);
create index if not exists idx_app_settings_updated_by_fk on public.app_settings(updated_by);
create index if not exists idx_appointments_created_by_fk on public.appointments(created_by);
create index if not exists idx_appointments_rescheduled_from_fk on public.appointments(rescheduled_from_id);
create index if not exists idx_appointments_updated_by_fk on public.appointments(updated_by);
create index if not exists idx_audit_logs_created_by_fk on public.audit_logs(created_by);
create index if not exists idx_audit_logs_updated_by_fk on public.audit_logs(updated_by);
create index if not exists idx_chat_messages_created_by_fk on public.chat_messages(created_by);
create index if not exists idx_chat_messages_updated_by_fk on public.chat_messages(updated_by);
create index if not exists idx_chat_threads_created_by_fk on public.chat_threads(created_by);
create index if not exists idx_chat_threads_updated_by_fk on public.chat_threads(updated_by);
create index if not exists idx_checkups_created_by_fk on public.checkups(created_by);
create index if not exists idx_checkups_pregnancy_id_fk on public.checkups(pregnancy_id);
create index if not exists idx_checkups_updated_by_fk on public.checkups(updated_by);
create index if not exists idx_articles_created_by_fk on public.education_articles(created_by);
create index if not exists idx_articles_updated_by_fk on public.education_articles(updated_by);
create index if not exists idx_notifications_created_by_fk on public.notifications(created_by);
create index if not exists idx_notifications_updated_by_fk on public.notifications(updated_by);
create index if not exists idx_postpartum_created_by_fk on public.postpartum_followups(created_by);
create index if not exists idx_postpartum_mother_id_fk on public.postpartum_followups(mother_id);
create index if not exists idx_postpartum_pregnancy_id_fk on public.postpartum_followups(pregnancy_id);
create index if not exists idx_postpartum_updated_by_fk on public.postpartum_followups(updated_by);
create index if not exists idx_assignments_created_by_fk on public.pregnancy_assignments(created_by);
create index if not exists idx_assignments_updated_by_fk on public.pregnancy_assignments(updated_by);
create index if not exists idx_pregnancies_created_by_fk on public.pregnancy_profiles(created_by);
create index if not exists idx_pregnancies_updated_by_fk on public.pregnancy_profiles(updated_by);
create index if not exists idx_profiles_created_by_fk on public.profiles(created_by);
create index if not exists idx_profiles_updated_by_fk on public.profiles(updated_by);
create index if not exists idx_referrals_created_by_fk on public.referrals(created_by);
create index if not exists idx_referrals_updated_by_fk on public.referrals(updated_by);
create index if not exists idx_sync_change_actor_fk on public.sync_change_log(actor_id);
create index if not exists idx_sync_operations_created_by_fk on public.sync_operations(created_by);
create index if not exists idx_sync_operations_device_id_fk on public.sync_operations(device_id);
create index if not exists idx_sync_operations_updated_by_fk on public.sync_operations(updated_by);
create index if not exists idx_user_devices_created_by_fk on public.user_devices(created_by);
create index if not exists idx_user_devices_updated_by_fk on public.user_devices(updated_by);

comment on policy sync_change_log_no_client_access on public.sync_change_log is
  'Explicit deny: only the service-role Edge Function consumes the append-only sync cursor.';
