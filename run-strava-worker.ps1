# Starts Strava worker on 127.0.0.1:8790 and restarts it if it exits.
$ErrorActionPreference = 'Stop'
$projectRoot = Split-Path -Parent $MyInvocation.MyCommand.Path
Set-Location -LiteralPath $projectRoot

$logPath = Join-Path $projectRoot 'strava-worker.log'
$port = 8790

function Write-Log([string]$Message) {
  $line = '{0:u} {1}' -f (Get-Date).ToUniversalTime(), $Message
  Add-Content -LiteralPath $logPath -Value $line
  Write-Host $line
}

function Resolve-Npm {
  $command = Get-Command npm.cmd -ErrorAction SilentlyContinue
  if ($command) { return $command.Source }

  $candidates = @(
    (Join-Path ${env:ProgramFiles} 'nodejs\npm.cmd'),
    (Join-Path ${env:ProgramFiles(x86)} 'nodejs\npm.cmd'),
    (Join-Path $env:APPDATA 'npm\npm.cmd')
  )
  foreach ($candidate in $candidates) {
    if (Test-Path -LiteralPath $candidate) { return $candidate }
  }
  throw 'npm.cmd was not found. Install Node.js and reopen PowerShell.'
}

function Ensure-WorkerSecrets {
  $example = Join-Path $projectRoot 'worker\.dev.vars.example'
  $vars = Join-Path $projectRoot 'worker\.dev.vars'
  if (Test-Path -LiteralPath $vars) { return }
  if (-not (Test-Path -LiteralPath $example)) {
    throw 'worker/.dev.vars is missing and no template was found.'
  }
  Copy-Item -LiteralPath $example -Destination $vars
  Write-Log 'Created worker/.dev.vars from template. Fill STRAVA_CLIENT_ID and STRAVA_CLIENT_SECRET.'
}

$npm = Resolve-Npm
Write-Log "Using npm at $npm"

while ($true) {
  try {
    Ensure-WorkerSecrets
    Write-Log "Starting Strava worker on http://127.0.0.1:${port}/"
    & $npm run worker:dev *>> $logPath
    Write-Log "Worker exited with code $LASTEXITCODE; restarting in 5 seconds"
  } catch {
    Write-Log ("Worker failed: {0}" -f $_.Exception.Message)
  }
  Start-Sleep -Seconds 5
}
