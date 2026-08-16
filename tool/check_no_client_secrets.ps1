$ErrorActionPreference = 'Stop'

$projectRoot = Split-Path -Parent $PSScriptRoot
$clientPaths = @(
  (Join-Path $projectRoot 'lib'),
  (Join-Path $projectRoot 'web'),
  (Join-Path $projectRoot 'android'),
  (Join-Path $projectRoot 'ios')
) | Where-Object { Test-Path -LiteralPath $_ }

$forbiddenPatterns = @(
  'service_role',
  'SUPABASE_SERVICE_ROLE',
  'BEGIN PRIVATE KEY',
  'service_account_key'
)

$matches = foreach ($path in $clientPaths) {
  Get-ChildItem -LiteralPath $path -File -Recurse | Select-String -Pattern $forbiddenPatterns -SimpleMatch
}

if ($matches) {
  $matches | ForEach-Object { Write-Error "Credential server terdeteksi di source klien: $($_.Path):$($_.LineNumber)" }
  exit 1
}

Write-Output 'LULUS: tidak ada service_role/private server key di source Flutter.'
