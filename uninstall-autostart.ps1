# Removes the Pulse Windows Scheduled Tasks and stops web/worker processes.
$ErrorActionPreference = 'Stop'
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
    $_.Name -match '^(node|npm|cmd)\.exe$' -and
    $_.CommandLine -and
    $_.CommandLine -match '43817|8790|pulse-training-planner|vite preview|worker:dev|run-strava-worker'
  } |
  ForEach-Object {
    Stop-Process -Id $_.ProcessId -Force -ErrorAction SilentlyContinue
    Write-Host ("Stopped process {0} ({1})" -f $_.ProcessId, $_.Name)
  }
