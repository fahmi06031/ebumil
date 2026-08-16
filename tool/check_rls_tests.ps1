$ErrorActionPreference = 'Stop'

$projectRoot = Split-Path -Parent $PSScriptRoot
$testPath = Join-Path $projectRoot 'supabase\tests\rls_uuid_isolation_test.sql'
$runnerPath = Join-Path $projectRoot 'tool\run_rls_tests.ps1'
$readmePath = Join-Path $projectRoot 'supabase\tests\README.md'
$workflowPath = Join-Path $projectRoot '.github\workflows\supabase-rls-tests.yml'

foreach ($requiredFile in @($testPath, $runnerPath, $readmePath, $workflowPath)) {
  if (-not (Test-Path -LiteralPath $requiredFile)) {
    throw "Artefak pengujian RLS tidak ditemukan: $requiredFile"
  }
}

$workflow = Get-Content -LiteralPath $workflowPath -Raw -Encoding utf8
foreach ($requiredWorkflowControl in @(
  'uses: supabase/setup-cli@v1',
  'run: supabase start',
  'run: supabase test db',
  'permissions:',
  'contents: read'
)) {
  if (-not $workflow.Contains($requiredWorkflowControl)) {
    throw "Kontrol workflow RLS tidak ditemukan: $requiredWorkflowControl"
  }
}

$sql = Get-Content -LiteralPath $testPath -Raw -Encoding utf8

foreach ($requiredControl in @(
  'create extension if not exists pgtap',
  'select plan(67)',
  "set local role authenticated",
  "set_config('request.jwt.claim.sub'",
  "set_config('request.jwt.claims'",
  'pg_temp.rls_denies',
  'when insufficient_privilege',
  'select * from finish()',
  'rollback'
)) {
  if (-not $sql.Contains($requiredControl)) {
    throw "Kontrol runtime pgTAP tidak ditemukan: $requiredControl"
  }
}

foreach ($table in @(
  'profiles', 'pregnancy_profiles', 'pregnancy_assignments', 'checkups',
  'appointments', 'notifications', 'chat_threads', 'chat_messages',
  'anc_schedules', 'referrals', 'postpartum_followups', 'user_devices',
  'sync_operations', 'app_settings', 'audit_logs'
)) {
  if ($sql -notmatch "(?i)\b$table\b") {
    throw "Tabel $table belum tercakup dalam pengujian RLS."
  }
}

foreach ($identity in @(
  'f1000000-0000-4000-8000-000000000001',
  'f1000000-0000-4000-8000-000000000002',
  'f2000000-0000-4000-8000-000000000001',
  'f2000000-0000-4000-8000-000000000002',
  'f3000000-0000-4000-8000-000000000001'
)) {
  if (-not $sql.Contains($identity)) {
    throw "Identitas fixture lintas pengguna tidak ditemukan: $identity"
  }
}

$assertionCount = ([regex]::Matches($sql, '(?im)^select\s+(?:is|ok)\s*\(')).Count
if ($assertionCount -ne 67) {
  throw "Jumlah assertion pgTAP $assertionCount; deklarasi plan mewajibkan 67."
}

Write-Output 'LULUS STATIS: 67 assertion pgTAP mencakup UUID lintas ibu, bidan, admin, dan akun nonaktif.'
Write-Output 'CATATAN: jalankan tool/run_rls_tests.ps1 pada Supabase lokal untuk validasi PostgreSQL/RLS nyata.'
