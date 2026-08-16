param(
  [ValidateSet('run-web', 'build-web', 'analyze', 'test')]
  [string]$Action = 'run-web'
)

$ErrorActionPreference = 'Stop'
$projectRoot = Split-Path -Parent $PSScriptRoot
$envPath = Join-Path $projectRoot '.env'
$flutter = 'D:\flutter-sdk\bin\flutter.bat'

if (-not (Test-Path -LiteralPath $flutter)) {
  $flutter = (Get-Command flutter -ErrorAction Stop).Source
}
if (-not (Test-Path -LiteralPath $envPath)) {
  throw '.env tidak ditemukan. Salin .env.example dan isi konfigurasi lokal.'
}

$config = @{}
foreach ($line in Get-Content -LiteralPath $envPath -Encoding utf8) {
  if ($line -match '^\s*([^#][^=]*)=(.*)$') {
    $config[$matches[1].Trim()] = $matches[2].Trim()
  }
}

$url = $config['SUPABASE_URL']
$publishableKey = $config['SUPABASE_PUBLISHABLE_KEY']
if ($url -notmatch '^https://[a-z0-9]+\.supabase\.co$') {
  throw 'SUPABASE_URL pada .env tidak valid.'
}
if ($publishableKey -notmatch '^sb_publishable_') {
  throw 'SUPABASE_PUBLISHABLE_KEY pada .env tidak tersedia.'
}

$env:PUB_CACHE = 'D:\DevCaches\pub-cache'
$env:TEMP = 'D:\tmp'
$env:TMP = 'D:\tmp'
$defines = @(
  "--dart-define=SUPABASE_URL=$url",
  "--dart-define=SUPABASE_PUBLISHABLE_KEY=$publishableKey",
  "--dart-define=SUPABASE_PASSWORD_REDIRECT_URL=$($config['SUPABASE_PASSWORD_REDIRECT_URL'])",
  "--dart-define=SUPABASE_EMAIL_REDIRECT_URL=$($config['SUPABASE_EMAIL_REDIRECT_URL'])"
)

Push-Location $projectRoot
try {
  switch ($Action) {
    'run-web' { & $flutter run -d chrome @defines }
    'build-web' { & $flutter build web --release --no-wasm-dry-run @defines }
    'analyze' { & $flutter analyze }
    'test' { & $flutter test --reporter compact }
  }
  if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }
} finally {
  Pop-Location
}
