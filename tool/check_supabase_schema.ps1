$ErrorActionPreference = 'Stop'

$projectRoot = Split-Path -Parent $PSScriptRoot
$migrationPath = Join-Path $projectRoot 'supabase\migrations\202608080001_initial_schema.sql'
$configPath = Join-Path $projectRoot 'supabase\config.toml'
$seedPath = Join-Path $projectRoot 'supabase\seed.sql'
$healthFunctionPath = Join-Path $projectRoot 'supabase\functions\health\index.ts'
$adminFunctionPath = Join-Path $projectRoot 'supabase\functions\admin-users\index.ts'
$rlsTestPath = Join-Path $projectRoot 'supabase\tests\rls_uuid_isolation_test.sql'
$rlsTestRunnerPath = Join-Path $projectRoot 'tool\run_rls_tests.ps1'
$syncMigrationPath = Join-Path $projectRoot 'supabase\migrations\202608080012_offline_online_sync.sql'
$syncFunctionPath = Join-Path $projectRoot 'supabase\functions\sync\index.ts'

foreach ($requiredFile in @($migrationPath, $configPath, $seedPath, $healthFunctionPath, $adminFunctionPath, $rlsTestPath, $rlsTestRunnerPath, $syncMigrationPath, $syncFunctionPath)) {
  if (-not (Test-Path -LiteralPath $requiredFile)) {
    throw "File Supabase wajib tidak ditemukan: $requiredFile"
  }
}

$config = Get-Content -LiteralPath $configPath -Raw -Encoding utf8
$adminFunction = Get-Content -LiteralPath $adminFunctionPath -Raw -Encoding utf8
foreach ($requiredAdminControl in @(
  'callerClient.auth.getUser()',
  'callerProfile.role !== "ADMIN"',
  'callerProfile.is_active',
  'SUPABASE_SERVICE_ROLE_KEY',
  'adminClient.auth.admin.createUser',
  'managed_by_admin: true',
  'adminClient.auth.admin.inviteUserByEmail',
  'action === "activate-local"',
  'activation_source: "LOCAL_ACCOUNT"',
  'ACTIVATE_LOCAL_ACCOUNT',
  'writeAdminAudit',
  'UPDATE_ACCOUNT',
  'DEACTIVATE_ACCOUNT',
  'request_id: requestId'
)) {
  if (-not $adminFunction.Contains($requiredAdminControl)) {
    throw "Kontrol keamanan admin-users tidak ditemukan: $requiredAdminControl"
  }
}
if ($adminFunction -match '(?i)(passwordHash|localPassword|password_hash)') {
  throw 'Edge Function aktivasi tidak boleh menerima atau membaca hash sandi lokal.'
}
if ($config -notmatch '(?s)\[functions\.admin-users\].*?verify_jwt\s*=\s*true') {
  throw 'Edge Function admin-users wajib menggunakan verify_jwt = true.'
}

$migration = Get-Content -LiteralPath $migrationPath -Raw -Encoding utf8
$signupRoleMigrationPath = Join-Path $projectRoot 'supabase\migrations\202608080002_enforce_signup_role.sql'
if (-not (Test-Path -LiteralPath $signupRoleMigrationPath)) {
  throw "Migration aturan role signup tidak ditemukan: $signupRoleMigrationPath"
}
$signupRoleMigration = Get-Content -LiteralPath $signupRoleMigrationPath -Raw -Encoding utf8
$rlsMigrationPath = Join-Path $projectRoot 'supabase\migrations\202608080003_harden_rls.sql'
if (-not (Test-Path -LiteralPath $rlsMigrationPath)) {
  throw "Migration hardening RLS tidak ditemukan: $rlsMigrationPath"
}
$rlsMigration = Get-Content -LiteralPath $rlsMigrationPath -Raw -Encoding utf8
$checkupMigrationPath = Join-Path $projectRoot 'supabase\migrations\202608080004_midwife_checkup_management.sql'
if (-not (Test-Path -LiteralPath $checkupMigrationPath)) {
  throw "Migration pengelolaan pemeriksaan Bidan tidak ditemukan: $checkupMigrationPath"
}
$checkupMigration = Get-Content -LiteralPath $checkupMigrationPath -Raw -Encoding utf8
$ancMigrationPath = Join-Path $projectRoot 'supabase\migrations\202608080005_midwife_anc_management.sql'
if (-not (Test-Path -LiteralPath $ancMigrationPath)) {
  throw "Migration pengelolaan ANC Bidan tidak ditemukan: $ancMigrationPath"
}
$ancMigration = Get-Content -LiteralPath $ancMigrationPath -Raw -Encoding utf8
$appointmentMigrationPath = Join-Path $projectRoot 'supabase\migrations\202608080006_midwife_appointment_processing.sql'
if (-not (Test-Path -LiteralPath $appointmentMigrationPath)) {
  throw "Migration pemrosesan janji Bidan tidak ditemukan: $appointmentMigrationPath"
}
$appointmentMigration = Get-Content -LiteralPath $appointmentMigrationPath -Raw -Encoding utf8
$referralMigrationPath = Join-Path $projectRoot 'supabase\migrations\202608080007_midwife_referral_management.sql'
if (-not (Test-Path -LiteralPath $referralMigrationPath)) {
  throw "Migration pengelolaan rujukan Bidan tidak ditemukan: $referralMigrationPath"
}
$referralMigration = Get-Content -LiteralPath $referralMigrationPath -Raw -Encoding utf8
$chatMigrationPath = Join-Path $projectRoot 'supabase\migrations\202608080008_midwife_chat_participant_access.sql'
if (-not (Test-Path -LiteralPath $chatMigrationPath)) {
  throw "Migration pembatasan chat Bidan tidak ditemukan: $chatMigrationPath"
}
$chatMigration = Get-Content -LiteralPath $chatMigrationPath -Raw -Encoding utf8
$adminManagementMigrationPath = Join-Path $projectRoot 'supabase\migrations\202608080009_admin_management.sql'
if (-not (Test-Path -LiteralPath $adminManagementMigrationPath)) {
  throw "Migration pengelolaan Admin tidak ditemukan: $adminManagementMigrationPath"
}
$adminManagementMigration = Get-Content -LiteralPath $adminManagementMigrationPath -Raw -Encoding utf8
$adminMedicalMigrationPath = Join-Path $projectRoot 'supabase\migrations\202608080010_admin_medical_read_only.sql'
if (-not (Test-Path -LiteralPath $adminMedicalMigrationPath)) {
  throw "Migration pembatasan medis Admin tidak ditemukan: $adminMedicalMigrationPath"
}
$adminMedicalMigration = Get-Content -LiteralPath $adminMedicalMigrationPath -Raw -Encoding utf8
$adminAuditMigrationPath = Join-Path $projectRoot 'supabase\migrations\202608080011_admin_audit_integrity.sql'
if (-not (Test-Path -LiteralPath $adminAuditMigrationPath)) {
  throw "Migration integritas audit Admin tidak ditemukan: $adminAuditMigrationPath"
}
$adminAuditMigration = Get-Content -LiteralPath $adminAuditMigrationPath -Raw -Encoding utf8
$tables = @(
  'profiles', 'pregnancy_profiles', 'pregnancy_assignments', 'checkups',
  'appointments', 'education_articles', 'notifications', 'chat_threads',
  'chat_messages', 'anc_schedules', 'referrals', 'postpartum_followups',
  'audit_logs', 'user_devices', 'sync_operations', 'app_settings'
)

foreach ($table in $tables) {
  if ($migration -notmatch "create table public\.$table\s*\(") {
    throw "Definisi tabel $table tidak ditemukan."
  }
  if ($migration -notmatch "alter table public\.$table enable row level security") {
    throw "RLS tabel $table belum diaktifkan."
  }
}

foreach ($column in @('created_at', 'updated_at', 'deleted_at', 'created_by', 'updated_by', 'version')) {
  $count = ([regex]::Matches($migration, "(?m)^\s+$column\s+")).Count
  if ($count -lt $tables.Count) {
    throw "Kolom metadata $column hanya ditemukan $count kali; seharusnya minimal $($tables.Count)."
  }
}

foreach ($requiredSql in @(
  'private.touch_updated_row',
  'private.audit_important_change',
  'private.handle_new_auth_user',
  'alter publication supabase_realtime add table public.chat_messages',
  'create policy messages_send',
  'create policy checkups_insert_midwife'
)) {
  if (-not $migration.Contains($requiredSql)) {
    throw "Komponen SQL wajib tidak ditemukan: $requiredSql"
  }
}

$signupHandler = [regex]::Match(
  $signupRoleMigration,
  '(?s)create or replace function private\.handle_new_auth_user\(\).*?\$\$;'
).Value
if ([string]::IsNullOrWhiteSpace($signupHandler) -or $signupHandler -notmatch "'IBU_HAMIL'") {
  throw 'Trigger signup belum memaksa role IBU_HAMIL.'
}
if ($signupHandler -match "raw_user_meta_data\s*->>\s*'role'") {
  throw 'Trigger signup tidak boleh membaca role dari metadata klien.'
}

foreach ($requiredRlsControl in @(
  'private.current_actor_is_active()',
  'create policy active_account_only',
  'as restrictive for all to authenticated',
  "and role = 'IBU_HAMIL'",
  'and private.is_assigned_midwife(id)',
  'drop policy if exists pregnancies_insert_mother',
  'appointments_update_mother_pending',
  "and status = 'PENDING'",
  'drop policy if exists notifications_update_own',
  'private.protect_chat_message_read_fields()',
  "array['name', 'phone', 'updated_at', 'updated_by', 'version']"
)) {
  if (-not $rlsMigration.Contains($requiredRlsControl)) {
    throw "Kontrol hardening RLS tidak ditemukan: $requiredRlsControl"
  }
}

foreach ($requiredCheckupControl in @(
  'private.is_pregnancy_of_mother(',
  'private.validate_checkup_scope()',
  'private.protect_checkup_identity()',
  'checkups_update_assigned_midwife',
  'private.is_assigned_midwife(mother_id)',
  "length(btrim(coalesce(new.correction_reason, ''))) < 5",
  'new.deleted_at is distinct from old.deleted_at'
)) {
  if (-not $checkupMigration.Contains($requiredCheckupControl)) {
    throw "Kontrol pemeriksaan Bidan tidak ditemukan: $requiredCheckupControl"
  }
}

foreach ($requiredAncControl in @(
  'private.validate_anc_scope()',
  'private.protect_anc_identity()',
  'drop policy if exists anc_write_midwife',
  'anc_insert_assigned_midwife',
  'anc_update_assigned_midwife',
  'private.is_assigned_midwife(mother_id)',
  'private.is_pregnancy_of_mother(pregnancy_id, mother_id)',
  'new.deleted_at is distinct from old.deleted_at'
)) {
  if (-not $ancMigration.Contains($requiredAncControl)) {
    throw "Kontrol ANC Bidan tidak ditemukan: $requiredAncControl"
  }
}

foreach ($requiredAppointmentControl in @(
  'private.protect_appointment_processing()',
  'private.prevent_appointment_overlap()',
  'pg_advisory_xact_lock',
  'appointments_process_designated_midwife',
  "old.status = 'PENDING'",
  "new.status in ('APPROVED', 'RESCHEDULED', 'REJECTED')",
  'midwife_id = (select auth.uid())',
  'private.is_assigned_midwife(mother_id)',
  'new.deleted_at is distinct from old.deleted_at'
)) {
  if (-not $appointmentMigration.Contains($requiredAppointmentControl)) {
    throw "Kontrol pemrosesan janji Bidan tidak ditemukan: $requiredAppointmentControl"
  }
}

foreach ($requiredReferralControl in @(
  'private.protect_referral_management()',
  'drop policy if exists referrals_write_midwife',
  'referrals_insert_assigned_midwife',
  'referrals_update_assigned_midwife',
  'private.is_assigned_midwife(mother_id)',
  "old.status = 'DRAFT'",
  "new.status in ('DIKIRIM', 'DIBATALKAN')",
  'new.deleted_at is distinct from old.deleted_at',
  "new.status = 'DIBATALKAN'"
)) {
  if (-not $referralMigration.Contains($requiredReferralControl)) {
    throw "Kontrol rujukan Bidan tidak ditemukan: $requiredReferralControl"
  }
}

foreach ($requiredChatControl in @(
  'private.is_active_chat_pair(',
  'private.can_access_chat_thread(',
  'private.protect_chat_thread_identity()',
  'threads_touch_active_participant',
  'messages_participant',
  'messages_send',
  'messages_mark_read',
  'private.is_active_chat_pair(thread.mother_id, thread.midwife_id)',
  'private.can_access_chat_thread(thread_id)',
  'new.midwife_id is distinct from old.midwife_id',
  'new.deleted_at is distinct from old.deleted_at'
)) {
  if (-not $chatMigration.Contains($requiredChatControl)) {
    throw "Kontrol akses chat Bidan tidak ditemukan: $requiredChatControl"
  }
}

foreach ($requiredAdminManagementControl in @(
  'private.protect_admin_assignment()',
  'private.protect_master_setting()',
  'drop policy if exists admin_manage on public.profiles',
  'admin_insert_assignments',
  'admin_update_assignments',
  'admin_insert_articles',
  'admin_update_articles',
  'admin_insert_app_settings',
  'admin_update_app_settings',
  "new.status <> 'AKTIF'",
  'new.deleted_at is distinct from old.deleted_at',
  "new.value::jsonb"
)) {
  if (-not $adminManagementMigration.Contains($requiredAdminManagementControl)) {
    throw "Kontrol pengelolaan Admin tidak ditemukan: $requiredAdminManagementControl"
  }
}

foreach ($requiredAdminMedicalControl in @(
  'private.reject_admin_medical_mutation()',
  "private.current_app_role() = 'ADMIN'",
  'Admin hanya memiliki akses baca pada data klinis.',
  'before insert or update or delete',
  "'pregnancy_profiles'",
  "'checkups'",
  "'anc_schedules'",
  "'referrals'",
  "'postpartum_followups'",
  'drop policy if exists admin_manage'
)) {
  if (-not $adminMedicalMigration.Contains($requiredAdminMedicalControl)) {
    throw "Kontrol data medis read-only Admin tidak ditemukan: $requiredAdminMedicalControl"
  }
}

foreach ($requiredAdminAuditControl in @(
  'private.protect_audit_log_integrity()',
  'trg_audit_logs_append_only',
  'before update or delete on public.audit_logs',
  'Audit log bersifat append-only',
  'drop policy if exists admin_manage on public.audit_logs',
  'drop policy if exists audit_update_own on public.audit_logs',
  'drop policy if exists audit_delete_own on public.audit_logs'
)) {
  if (-not $adminAuditMigration.Contains($requiredAdminAuditControl)) {
    throw "Kontrol integritas audit Admin tidak ditemukan: $requiredAdminAuditControl"
  }
}

Write-Output 'LULUS STATIS: struktur, metadata, RLS, trigger, dan publikasi Supabase tersedia.'
Write-Output 'CATATAN: eksekusi PostgreSQL lokal belum dilakukan karena Docker/Supabase CLI tidak tersedia.'
