param([string]$DeviceId)

$ErrorActionPreference = 'Stop'

# Docker reads its credential helper from PATH. Select a directory containing
# both executables so VS Code can start the same Docker Desktop CLI and helper.
$dockerDirectories = @(
    Get-Command docker.exe -CommandType Application -ErrorAction SilentlyContinue |
        ForEach-Object { Split-Path -Parent $_.Source }
    Join-Path $env:LOCALAPPDATA 'Programs\DockerDesktop\resources\bin'
    Join-Path $env:ProgramFiles 'Docker\Docker\resources\bin'
)
$dockerBin = $dockerDirectories | Where-Object {
    (Test-Path -LiteralPath (Join-Path $_ 'docker.exe') -PathType Leaf) -and
    (Test-Path -LiteralPath (Join-Path $_ 'docker-credential-desktop.exe') -PathType Leaf)
} | Select-Object -First 1

if (-not $dockerBin) {
    throw 'Could not find docker.exe and docker-credential-desktop.exe together. Add the Docker Desktop resources\bin directory to your Windows user Path.'
}

$env:Path = "$dockerBin;$env:Path"
Write-Host "Using Docker Desktop from $dockerBin"
& (Join-Path $dockerBin 'docker.exe') compose -f compose.yaml -f .vscode/compose.debug.yaml up --build --wait
if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }

if ($DeviceId -match '^emulator-\d+$') {
    & "$PSScriptRoot\connect-emulator.ps1" -DeviceId $DeviceId
}
