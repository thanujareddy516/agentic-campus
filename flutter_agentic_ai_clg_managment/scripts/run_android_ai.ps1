param(
  [string]$DeviceId,
  [string]$SupabaseUrl = 'https://hiiflkjmwcssewanewuq.supabase.co',
  [int]$BackendPort = 8000
)

$ErrorActionPreference = 'Stop'
$adbPath = Join-Path $env:LOCALAPPDATA 'Android\Sdk\platform-tools\adb.exe'
if (-not (Test-Path -LiteralPath $adbPath)) {
  $adbCommand = Get-Command adb -ErrorAction SilentlyContinue
  if ($null -eq $adbCommand) {
    throw 'Android platform-tools (adb) was not found.'
  }
  $adbPath = $adbCommand.Source
}

$onlineDevices = @(& $adbPath devices -l | ForEach-Object {
  if ($_ -match '^(\S+)\s+device(?:\s|$)') { $matches[1] }
})
if (-not $DeviceId) {
  if ($onlineDevices.Count -ne 1) {
    throw "Expected one connected Android phone; found $($onlineDevices.Count). Pass -DeviceId when using two phones."
  }
  $DeviceId = $onlineDevices[0]
} elseif ($DeviceId -notin $onlineDevices) {
  throw "Android phone $DeviceId is not connected and authorized."
}

$healthUrl = "http://127.0.0.1:${BackendPort}/health"
try {
  $health = Invoke-RestMethod -Uri $healthUrl -TimeoutSec 5
} catch {
  throw "The local AI backend is not reachable at $healthUrl. Start it before running the phone app."
}
if ($health.status -ne 'ok') {
  throw "The local AI backend did not report healthy at $healthUrl."
}

$port = "tcp:${BackendPort}"
& $adbPath -s $DeviceId reverse $port $port
if ($LASTEXITCODE -ne 0) { throw 'Could not forward the AI backend to the phone.' }

$publishableKey = (Read-Host 'Paste the Supabase sb_publishable key').Trim()
if (-not $publishableKey.StartsWith('sb_publishable_')) {
  throw 'Use the Supabase publishable key, not a secret or example key.'
}

$projectRoot = Split-Path -Parent $PSScriptRoot
Push-Location $projectRoot
try {
  & flutter run -d $DeviceId `
    "--dart-define=SUPABASE_URL=$SupabaseUrl" `
    "--dart-define=SUPABASE_PUBLISHABLE_KEY=$publishableKey" `
    "--dart-define=BACKEND_URL=http://127.0.0.1:${BackendPort}"
} finally {
  Pop-Location
}
