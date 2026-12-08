# Installs a Windows Scheduled Task that keeps Pulse running after sign-in and reboot.
# Run once from an elevated or normal PowerShell in this folder:
#   powershell -ExecutionPolicy Bypass -File .\install-autostart.ps1

$ErrorActionPreference = 'Stop'
$projectRoot = Split-Path -Parent $MyInvocation.MyCommand.Path
$webTaskName = 'PulseTrainingPlanner'
$workerTaskName = 'PulseStravaWorker'
$webRunner = Join-Path $projectRoot 'run-production.ps1'
$workerRunner = Join-Path $projectRoot 'run-strava-worker.ps1'
$webLogPath = Join-Path $projectRoot 'production-server.log'
$workerLogPath = Join-Path $projectRoot 'strava-worker.log'

if (-not (Test-Path -LiteralPath $webRunner)) {
  throw "Missing $webRunner"
}

if (-not (Test-Path -LiteralPath $workerRunner)) {
  throw "Missing $workerRunner"
}

$npm = Get-Command npm.cmd -ErrorAction SilentlyContinue
if (-not $npm) {
  throw 'npm.cmd was not found on PATH. Install Node.js, open a new PowerShell, then run this script again.'
}

Set-Location -LiteralPath $projectRoot
if (-not (Test-Path -LiteralPath (Join-Path $projectRoot 'dist\index.html'))) {
  Write-Host 'Building Pulse once before enabling autostart...'
  & npm.cmd run build
  if ($LASTEXITCODE -ne 0) {
    throw "npm run build failed with exit code $LASTEXITCODE"
  }
}

foreach ($taskName in @($webTaskName, $workerTaskName)) {
  $existing = Get-ScheduledTask -TaskName $taskName -ErrorAction SilentlyContinue
  if ($existing) {
    Unregister-ScheduledTask -TaskName $taskName -Confirm:$false
  }
}

$webArgument = '-NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File "{0}"' -f $webRunner
$workerArgument = '-NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File "{0}"' -f $workerRunner
$webAction = New-ScheduledTaskAction -Execute 'powershell.exe' -Argument $webArgument -WorkingDirectory $projectRoot
$workerAction = New-ScheduledTaskAction -Execute 'powershell.exe' -Argument $workerArgument -WorkingDirectory $projectRoot
$trigger = New-ScheduledTaskTrigger -AtLogOn -User $env:USERNAME
$settings = New-ScheduledTaskSettingsSet `
  -AllowStartIfOnBatteries `
  -DontStopIfGoingOnBatteries `
  -StartWhenAvailable `
  -RestartCount 999 `
  -RestartInterval (New-TimeSpan -Minutes 1) `
  -ExecutionTimeLimit ([TimeSpan]::Zero) `
  -MultipleInstances IgnoreNew
$principal = New-ScheduledTaskPrincipal -UserId $env:USERNAME -LogonType Interactive -RunLevel Limited

Register-ScheduledTask `
  -TaskName $webTaskName `
  -Action $webAction `
  -Trigger $trigger `
  -Settings $settings `
  -Principal $principal `
  -Description 'Keeps Pulse web app listening on 127.0.0.1:43817 for Cloudflare Tunnel.' |
  Out-Null

Register-ScheduledTask `
  -TaskName $workerTaskName `
  -Action $workerAction `
  -Trigger $trigger `
  -Settings $settings `
  -Principal $principal `
  -Description 'Keeps Pulse Strava worker listening on 127.0.0.1:8790 for /api/strava routes.' |
  Out-Null

Start-ScheduledTask -TaskName $webTaskName
Start-ScheduledTask -TaskName $workerTaskName
Start-Sleep -Seconds 3

$listening = Get-NetTCPConnection -LocalAddress 127.0.0.1 -LocalPort 43817 -State Listen -ErrorAction SilentlyContinue
if (-not $listening) {
  Write-Warning "Task '$webTaskName' was installed, but nothing is listening on 127.0.0.1:43817 yet. Check $webLogPath"
} else {
  Write-Host "Pulse web app is listening on 127.0.0.1:43817"
}

$workerListening = Get-NetTCPConnection -LocalAddress 127.0.0.1 -LocalPort 8790 -State Listen -ErrorAction SilentlyContinue
if (-not $workerListening) {
  Write-Warning "Task '$workerTaskName' was installed, but nothing is listening on 127.0.0.1:8790 yet. Check $workerLogPath"
} else {
  Write-Host "Pulse Strava worker is listening on 127.0.0.1:8790"
}

Write-Host "Installed Scheduled Tasks '$webTaskName' and '$workerTaskName'."
Write-Host 'Both start when you sign in and restart if the process exits.'
Write-Host 'Cloudflare routes should be:'
Write-Host '  fitlogic.jamestd.co.uk -> http://127.0.0.1:43817'
Write-Host '  fitlogic.jamestd.co.uk/api/strava/* -> http://127.0.0.1:8790'
Write-Host "Remove later with: powershell -ExecutionPolicy Bypass -File .\uninstall-autostart.ps1"
