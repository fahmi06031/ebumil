$ErrorActionPreference = 'Stop'

$projectRoot = Split-Path -Parent $PSScriptRoot
$migrationPath = Join-Path $projectRoot 'supabase\migrations\202608080012_offline_online_sync.sql'
$completionMigrationPath = Join-Path $projectRoot 'supabase\migrations\202608090013_complete_sync_realtime_chat.sql'
$functionPath = Join-Path $projectRoot 'supabase\functions\sync\index.ts'
$transportPath = Join-Path $projectRoot 'lib\services\supabase_sync_transport.dart'
$servicePath = Join-Path $projectRoot 'lib\services\sync_service.dart'
$outboxPath = Join-Path $projectRoot 'lib\services\outbox_service.dart'
$localDataPath = Join-Path $projectRoot 'lib\data\local_data_source.dart'
$configPath = Join-Path $projectRoot 'supabase\config.toml'
$testPath = Join-Path $projectRoot 'supabase\tests\sync_change_log_test.sql'

foreach ($requiredFile in @($migrationPath, $completionMigrationPath, $functionPath, $transportPath, $servicePath, $outboxPath, $localDataPath, $configPath, $testPath)) {
  if (-not (Test-Path -LiteralPath $requiredFile)) {
    throw "Artefak sinkronisasi tidak ditemukan: $requiredFile"
  }
}

$migration = Get-Content -LiteralPath $migrationPath -Raw -Encoding utf8
$completionMigration = Get-Content -LiteralPath $completionMigrationPath -Raw -Encoding utf8
$function = Get-Content -LiteralPath $functionPath -Raw -Encoding utf8
$transport = Get-Content -LiteralPath $transportPath -Raw -Encoding utf8
$service = Get-Content -LiteralPath $servicePath -Raw -Encoding utf8
$outbox = Get-Content -LiteralPath $outboxPath -Raw -Encoding utf8
$localData = Get-Content -LiteralPath $localDataPath -Raw -Encoding utf8
$config = Get-Content -LiteralPath $configPath -Raw -Encoding utf8
$testSql = Get-Content -LiteralPath $testPath -Raw -Encoding utf8

foreach ($requiredMigrationControl in @(
  'create table public.sync_change_log',
  'generated always as identity primary key',
  'private.capture_sync_change()',
  "when tg_op = 'DELETE'",
  'operation_hash text',
  'result jsonb',
  'revoke all on public.sync_change_log from public, anon, authenticated',
  'grant select, insert on public.sync_change_log to service_role'
)) {
  if (-not $migration.Contains($requiredMigrationControl)) {
    throw "Kontrol migration sinkronisasi tidak ditemukan: $requiredMigrationControl"
  }
}

foreach ($requiredFunctionControl in @(
  'caller.auth.getUser()',
  'SUPABASE_SERVICE_ROLE_KEY',
  'operation_hash,result',
  'IDEMPOTENCY_MISMATCH',
  '.from("sync_change_log")',
  '.gt("sequence", cursor)',
  '.from(config.table)',
  'CLIENT_AUDIT_WRITE_FORBIDDEN',
  'deviceIdentifier',
  'baseVersion'
)) {
  if (-not $function.Contains($requiredFunctionControl)) {
    throw "Kontrol Edge Function sync tidak ditemukan: $requiredFunctionControl"
  }
}

foreach ($requiredClientControl in @(
  "'action': 'push'",
  "'action': 'pull'",
  "'deviceIdentifier': deviceId",
  'currentSession?.accessToken'
)) {
  if (-not $transport.Contains($requiredClientControl)) {
    throw "Kontrol transport Supabase tidak ditemukan: $requiredClientControl"
  }
}

foreach ($requiredLocalControl in @(
  "status: const Value('PROCESSING')",
  "attempts >= maxAttempts ? 'DEAD' : 'FAILED'",
  "status: const Value('REJECTED')",
  "'tombstone:`$type:`$key'",
  "await db.transaction(() async",
  "await _setState('cursor', '`$pageCursor')"
)) {
  if (-not ($service + $outbox + $localData).Contains($requiredLocalControl)) {
    throw "Kontrol local-first tidak ditemukan: $requiredLocalControl"
  }
}

foreach ($entity in @('PREGNANCY','ASSIGNMENT','NOTIFICATION','CHAT_THREAD','POSTPARTUM','SETTING')) {
  if (-not $function.Contains("serverType: `"$entity`"") -or -not $completionMigration.Contains("'$entity'")) {
    throw "Kontrak entitas lengkap tidak ditemukan: $entity"
  }
}

if ($config -notmatch '(?s)\[functions\.sync\].*?verify_jwt\s*=\s*true') {
  throw 'Edge Function sync wajib menggunakan verify_jwt = true.'
}
if ($transport -match 'SUPABASE_SERVICE_ROLE_KEY') {
  throw 'Transport Flutter tidak boleh memuat service_role key.'
}

foreach ($requiredTestControl in @(
  'select plan(9)',
  "entity_type = 'PROFILE'",
  "operation = 'UPSERT'",
  "'DELETE'",
  'permission_denied',
  'sync_operations',
  'sync_change_log',
  'select * from finish()',
  'rollback'
)) {
  if (-not $testSql.Contains($requiredTestControl)) {
    throw "Kontrol pgTAP sinkronisasi tidak ditemukan: $requiredTestControl"
  }
}

Write-Output 'LULUS STATIS: outbox, retry/backoff, cursor transaksional, tombstone, idempotensi, JWT, dan change log tersedia.'
Write-Output 'CATATAN: Edge Function/PostgreSQL tetap memerlukan Supabase lokal atau cloud untuk pengujian runtime.'
