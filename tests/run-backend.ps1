param(
    [ValidateSet('Unit', 'Migration', 'Integration', 'Smoke', 'All')]
    [string]$Suite = 'All',

    [ValidateSet('gateway', 'ingestion', 'transcription', 'text-processing')]
    [string]$Service
)

$ErrorActionPreference = 'Stop'
if ($Service -and $Suite -in 'Smoke', 'Migration') { throw 'This suite is repository-wide.' }

$root = (Resolve-Path (Join-Path $PSScriptRoot '..')).Path
# A unique project isolates test containers and volumes from the running app.
$project = "translator-test-$([guid]::NewGuid().ToString('N').Substring(0, 12))"
$compose = @('compose', '-p', $project, '--env-file', 'tests/compose.env',
    '-f', 'compose.yaml', '-f', 'tests/compose.yaml')
$services = @('gateway', 'ingestion', 'transcription', 'text-processing')
if ($Service) { $services = @($Service) }

function Invoke-TestCompose {
    & docker @compose @args
    if ($LASTEXITCODE -ne 0) { throw "Docker Compose failed with exit code $LASTEXITCODE." }
}

$temporary = $null
$stackStarted = $false
$originalToken = $env:TRANSLATOR_TEST_TOKEN
Push-Location $root
try {
    if ($Suite -ne 'Migration') { Invoke-TestCompose build @services }

    if ($Suite -in 'Unit', 'All') {
        foreach ($name in $services) {
            Write-Host "Unit tests for $name"
            Invoke-TestCompose run --no-deps --rm -T --volume "${root}/services/$name/tests/unit:/tests:ro" `
                $name python -m unittest discover -s /tests -v
        }
    }

    if ($Suite -in 'Migration', 'Integration', 'All') {
        $stackStarted = $true
        Invoke-TestCompose up -d --wait --wait-timeout 120 postgresql
        Invoke-TestCompose run --no-deps --rm -T database-migrations
    }

    if ($Suite -eq 'Migration' -or ($Suite -eq 'All' -and -not $Service)) {
        Write-Host 'Checking database migrations'
        Invoke-TestCompose run --no-deps --rm -T --volume "${root}/tests/support:/test-support:ro" `
            --entrypoint /bin/sh database-migrations /test-support/check-migrations.sh
    }

    if ($Suite -in 'Integration', 'All') {
        $password = if ($env:POSTGRES_PASSWORD) { $env:POSTGRES_PASSWORD } else { 'test_postgres' }
        $databaseUrl = "postgresql://translator:$([uri]::EscapeDataString($password))@postgresql/translator"
        foreach ($name in $services) {
            Write-Host "Integration tests for $name"
            Invoke-TestCompose run --no-deps --rm -T --volume "${root}/services/$name/tests/integration:/tests:ro" `
                --volume "${root}/tests/support:/test-support:ro" --env PYTHONPATH=/app:/test-support `
                --env "TEST_DATABASE_URL=$databaseUrl" $name python -m unittest discover -s /tests -v
        }
    }

    if ($Suite -eq 'Smoke' -or ($Suite -eq 'All' -and -not $Service)) {
        $stackStarted = $true
        Invoke-TestCompose up -d --wait --wait-timeout 120
        $address = (Invoke-TestCompose port gateway 8000 | Select-Object -First 1).Trim()
        $origin = "http://$address"
        $deadline = [datetime]::UtcNow.AddSeconds(30)
        do {
            try {
                $ready = (Invoke-RestMethod "$origin/health" -TimeoutSec 3).status -eq 'ok'
            } catch {
                $ready = $false
                Start-Sleep -Seconds 1
            }
        } until ($ready -or [datetime]::UtcNow -ge $deadline)
        if (-not $ready) { throw 'The test gateway did not become healthy.' }

        $temporary = Join-Path ([IO.Path]::GetTempPath()) $project
        New-Item -ItemType Directory -Path $temporary | Out-Null
        $wav = Join-Path $temporary 'pipeline-smoke.wav'
        Invoke-TestCompose exec -T gateway python /test-support/fixtures.py wav /tmp/pipeline-smoke.wav
        Invoke-TestCompose cp gateway:/tmp/pipeline-smoke.wav $wav
        $env:TRANSLATOR_TEST_TOKEN = 'local-pipeline-test-token-00001'
        & (Join-Path $PSScriptRoot 'smoke-backend.ps1') -WavPath $wav -BaseUri $origin -TimeoutSeconds 90
    }
} catch {
    if ($stackStarted) { & docker @compose logs --tail 40 }
    throw
} finally {
    try {
        if ($temporary -and (Test-Path -LiteralPath $temporary)) {
            $wav = Join-Path $temporary 'pipeline-smoke.wav'
            if (Test-Path -LiteralPath $wav) { Remove-Item -LiteralPath $wav }
            Remove-Item -LiteralPath $temporary
        }
        $env:TRANSLATOR_TEST_TOKEN = $originalToken
        Invoke-TestCompose down --volumes --remove-orphans --rmi local
    } finally {
        Pop-Location
    }
}
