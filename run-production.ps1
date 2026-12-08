# Starts Pulse on 127.0.0.1:43817 and restarts it if the process exits.
$ErrorActionPreference = 'Stop'
$projectRoot = Split-Path -Parent $MyInvocation.MyCommand.Path
Set-Location -LiteralPath $projectRoot

$logPath = Join-Path $projectRoot 'production-server.log'
$port = 43817
$hostAddress = '127.0.0.1'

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

function Ensure-Build([string]$Npm) {
  $index = Join-Path $projectRoot 'dist\index.html'
  if (Test-Path -LiteralPath $index) { return }

  Write-Log 'dist/ is missing; running npm run build'
  & $Npm run build
  if ($LASTEXITCODE -ne 0) {
    throw "npm run build failed with exit code $LASTEXITCODE"
  }
}

$npm = Resolve-Npm
Write-Log "Using npm at $npm"

while ($true) {
  try {
    Ensure-Build -Npm $npm
    Write-Log "Starting Pulse preview on http://${hostAddress}:${port}/"
    & $npm run preview -- --host $hostAddress --port $port --strictPort *>> $logPath
    Write-Log "Pulse exited with code $LASTEXITCODE; restarting in 5 seconds"
  } catch {
    Write-Log ("Pulse failed: {0}" -f $_.Exception.Message)
  }
  Start-Sleep -Seconds 5
}
