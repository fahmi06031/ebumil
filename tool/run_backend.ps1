$ErrorActionPreference = 'Stop'
$projectRoot = Split-Path -Parent $PSScriptRoot
$environmentFile = Join-Path $projectRoot '.env'

if (Test-Path -LiteralPath $environmentFile) {
  foreach ($environmentLine in Get-Content -LiteralPath $environmentFile -Encoding utf8) {
    $trimmedLine = $environmentLine.Trim()
    if (-not $trimmedLine -or $trimmedLine.StartsWith('#')) { continue }
    $parts = $trimmedLine.Split('=', 2)
    if ($parts.Count -ne 2 -or $parts[0] -notmatch '^[A-Z][A-Z0-9_]*$') {
      throw "Format konfigurasi .env tidak valid."
    }
    $variableName = $parts[0]
    $variableValue = $parts[1]
    $existingValue = [Environment]::GetEnvironmentVariable($variableName, 'Process')
    if (-not $existingValue -and $variableValue) {
      [Environment]::SetEnvironmentVariable($variableName, $variableValue, 'Process')
    }
  }
}

$env:PUB_CACHE = 'D:\DevCaches\pub-cache'
$env:TEMP = 'D:\DevCaches\tmp'
$env:TMP = 'D:\DevCaches\tmp'
$env:SIP_BACKEND_HOST = if ($env:SIP_BACKEND_HOST) { $env:SIP_BACKEND_HOST } else { '127.0.0.1' }
$env:SIP_BACKEND_PORT = if ($env:SIP_BACKEND_PORT) { $env:SIP_BACKEND_PORT } else { '8088' }
$env:SIP_BACKEND_DB = if ($env:SIP_BACKEND_DB) { $env:SIP_BACKEND_DB } else { 'D:\APLIKASIYA\sip_bumil_flutter\backend\data\sip_bumil_server.sqlite' }
Set-Location 'D:\APLIKASIYA\sip_bumil_flutter\backend'
& 'D:\flutter-sdk\bin\dart.bat' run bin/server.dart
