$ErrorActionPreference = 'Stop'
$projectRoot = Split-Path -Parent $PSScriptRoot
Set-Location $projectRoot

& 'D:\flutter-sdk\bin\flutter.bat' run `
  --release `
  -d web-server `
  --web-hostname 127.0.0.1 `
  --web-port 8765 `
  --no-web-resources-cdn `
  --dart-define=SIP_BACKEND_URL=http://127.0.0.1:8088
