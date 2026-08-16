$ErrorActionPreference = 'Stop'

$projectRoot = Split-Path -Parent $PSScriptRoot
$testPath = Join-Path $projectRoot 'supabase\tests\rls_uuid_isolation_test.sql'

if (-not (Test-Path -LiteralPath $testPath)) {
  throw "Test RLS tidak ditemukan: $testPath"
}

$supabaseCommand = Get-Command supabase -ErrorAction SilentlyContinue
if ($null -eq $supabaseCommand) {
  throw 'Supabase CLI tidak tersedia. Instal CLI dan aktifkan Docker, lalu jalankan ulang runner ini.'
}

Push-Location $projectRoot
try {
  & $supabaseCommand.Source test db
  if ($LASTEXITCODE -ne 0) {
    throw "Pengujian RLS gagal dengan exit code $LASTEXITCODE."
  }
}
finally {
  Pop-Location
}
