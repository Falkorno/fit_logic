# Installs a Windows Scheduled Task that keeps Pulse running after sign-in and reboot.
# Run once from an elevated or normal PowerShell in this folder:
#   powershell -ExecutionPolicy Bypass -File .\install-autostart.ps1

$ErrorActionPreference = 'Stop'
$projectRoot = Split-Path -Parent $MyInvocation.MyCommand.Path
$taskName = 'PulseTrainingPlanner'
$runner = Join-Path $projectRoot 'run-production.ps1'
$logPath = Join-Path $projectRoot 'production-server.log'

if (-not (Test-Path -LiteralPath $runner)) {
  throw "Missing $runner"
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

$existing = Get-ScheduledTask -TaskName $taskName -ErrorAction SilentlyContinue
if ($existing) {
  Unregister-ScheduledTask -TaskName $taskName -Confirm:$false
}

$argument = '-NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File "{0}"' -f $runner
$action = New-ScheduledTaskAction -Execute 'powershell.exe' -Argument $argument -WorkingDirectory $projectRoot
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
  -TaskName $taskName `
  -Action $action `
  -Trigger $trigger `
  -Settings $settings `
  -Principal $principal `
  -Description 'Keeps the Pulse training planner listening on 127.0.0.1:43817 for Cloudflare Tunnel.' |
  Out-Null

Start-ScheduledTask -TaskName $taskName
Start-Sleep -Seconds 3

$listening = Get-NetTCPConnection -LocalAddress 127.0.0.1 -LocalPort 43817 -State Listen -ErrorAction SilentlyContinue
if (-not $listening) {
  Write-Warning "Task '$taskName' was installed, but nothing is listening on 127.0.0.1:43817 yet. Check $logPath"
} else {
  Write-Host "Pulse is listening on 127.0.0.1:43817"
}

Write-Host "Installed Scheduled Task '$taskName'."
Write-Host 'It starts when you sign in to Windows and restarts if the process exits.'
Write-Host 'Cloudflare Tunnel Service URL must be: http://127.0.0.1:43817'
Write-Host "Remove later with: powershell -ExecutionPolicy Bypass -File .\uninstall-autostart.ps1"
