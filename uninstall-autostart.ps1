# Fully stops and removes Pulse web + Strava worker autostart, and kills related processes.
$ErrorActionPreference = 'Continue'

$taskNames = @('PulseTrainingPlanner', 'PulseStravaWorker')
foreach ($taskName in $taskNames) {
  $task = Get-ScheduledTask -TaskName $taskName -ErrorAction SilentlyContinue
  if ($task) {
    Stop-ScheduledTask -TaskName $taskName -ErrorAction SilentlyContinue
    Unregister-ScheduledTask -TaskName $taskName -Confirm:$false
    Write-Host "Removed Scheduled Task '$taskName'."
  } else {
    Write-Host "Scheduled Task '$taskName' was not installed."
  }
}

Get-CimInstance Win32_Process |
  Where-Object {
    $_.Name -match '^(node|npm|cmd|powershell)\.exe$' -and
    $_.CommandLine -and
    $_.CommandLine -match '43817|8790|pulse-training-planner|vite preview|worker:dev|run-production\.ps1|run-strava-worker\.ps1|fit_logic|Documents\\fit_logic'
  } |
  ForEach-Object {
    try {
      Stop-Process -Id $_.ProcessId -Force -ErrorAction Stop
      Write-Host ("Stopped process {0} ({1})" -f $_.ProcessId, $_.Name)
    } catch {
      Write-Host ("Could not stop process {0}: {1}" -f $_.ProcessId, $_.Exception.Message)
    }
  }

if (Get-Command docker -ErrorAction SilentlyContinue) {
  $containers = @(
    'fit-logic',
    'pulse'
  )
  foreach ($name in $containers) {
    docker stop $name 2>$null | Out-Null
    docker rm $name 2>$null | Out-Null
  }
  Write-Host 'Checked Docker containers fit-logic/pulse (stopped/removed if present).'
}

$ports = 43817, 8790
foreach ($port in $ports) {
  $listeners = Get-NetTCPConnection -LocalPort $port -State Listen -ErrorAction SilentlyContinue
  if ($listeners) {
    foreach ($listener in $listeners) {
      try {
        Stop-Process -Id $listener.OwningProcess -Force -ErrorAction Stop
        Write-Host ("Freed port {0} by stopping PID {1}" -f $port, $listener.OwningProcess)
      } catch {
        Write-Host ("Port {0} still held by PID {1}" -f $port, $listener.OwningProcess)
      }
    }
  } else {
    Write-Host ("Port {0} is free." -f $port)
  }
}

Write-Host 'Pulse app teardown complete.'
