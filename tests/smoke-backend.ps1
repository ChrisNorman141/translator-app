param(
    [Parameter(Mandatory)]
    [string]$WavPath,
    [uri]$BaseUri = 'http://127.0.0.1:8000',
    [ValidateRange(1, 3600)]
    [int]$TimeoutSeconds = 720
)

$ErrorActionPreference = 'Stop'

if (-not $BaseUri.IsAbsoluteUri -or $BaseUri.AbsolutePath -ne '/' -or
    $BaseUri.Query -or $BaseUri.Fragment -or $BaseUri.UserInfo -or
    ($BaseUri.Scheme -ne 'https' -and -not ($BaseUri.Scheme -eq 'http' -and $BaseUri.IsLoopback))) {
    throw 'Use an HTTPS gateway origin or an HTTP loopback origin.'
}
$origin = $BaseUri.GetLeftPart([System.UriPartial]::Authority)
$wav = Get-Item -LiteralPath $WavPath
if ($wav.PSIsContainer -or $wav.Extension -ne '.wav') {
    throw 'Provide a WAV file containing known English speech.'
}
if (-not $env:TRANSLATOR_TEST_TOKEN) {
    throw 'Set TRANSLATOR_TEST_TOKEN to a provisioned test account token.'
}
$headers = @{ Authorization = "Bearer $env:TRANSLATOR_TEST_TOKEN" }

$health = Invoke-RestMethod -Uri "$origin/health" -TimeoutSec 15
if ($health.status -ne 'ok') { throw 'Gateway did not report healthy database access.' }
Write-Host 'Gateway and database health passed.'

$jobId = $null
$testPassed = $false
try {
    $filename = "smoke-$([guid]::NewGuid()).wav"
    $request = @{
        Method = 'Post'
        Uri = "$origin/jobs?filename=$filename"
        Headers = $headers
        InFile = $wav.FullName
        ContentType = 'audio/wav'
        TimeoutSec = 120
    }
    $upload = Invoke-RestMethod @request
    $jobId = [guid]::Parse($upload.id)
    Write-Host "Ingestion accepted job $jobId."

    $timer = [System.Diagnostics.Stopwatch]::StartNew()
    $lastStatus = $null
    do {
        $detail = Invoke-RestMethod -Uri "$origin/jobs/$jobId" -Headers $headers -TimeoutSec 15
        if ($detail.status -ne $lastStatus) {
            Write-Host "Job status: $($detail.status)"
            $lastStatus = $detail.status
        }
        if ($detail.status -eq 'failed') { throw "Worker failed: $($detail.error)" }
        $jobs = Invoke-RestMethod -Uri "$origin/jobs" -Headers $headers -TimeoutSec 15
        $listed = $jobs | Where-Object { $_.id -eq "$jobId" }
        if ($detail.status -eq 'complete' -and $listed.revision -and $listed.status -eq 'complete') { break }
        Start-Sleep -Seconds 2
    } while ($timer.Elapsed.TotalSeconds -lt $TimeoutSeconds)

    if ($detail.status -ne 'complete' -or -not $listed.revision -or $listed.status -ne 'complete') {
        throw "Timed out waiting for completion and a broker projection. Last status: $lastStatus."
    }
    if ($listed.shared -ne $false -or $listed.filename -ne $filename -or
        [string]::IsNullOrWhiteSpace($detail.original_text) -or
        [string]::IsNullOrWhiteSpace($detail.simplified_text) -or $detail.highlights -isnot [array]) {
        throw 'Expected a private upload with a transcript, simplified text and a highlights array.'
    }
    $previousEnd = 0
    foreach ($span in $detail.highlights) {
        if ($span.start -lt $previousEnd -or $span.end -le $span.start -or
            $span.end -gt $detail.simplified_text.Length -or
            $span.kind -cnotin @('nouns', 'adjectives', 'adverbs')) {
            throw 'Result contains an invalid highlight span.'
        }
        $previousEnd = $span.end
    }
    Write-Host 'Transcription, text processing and broker projection passed.'
    $testPassed = $true
}
finally {
    if ($null -ne $jobId) {
        try {
            Invoke-RestMethod -Method Delete -Uri "$origin/jobs/$jobId" -Headers $headers -TimeoutSec 15 | Out-Null
            $jobs = Invoke-RestMethod -Uri "$origin/jobs" -Headers $headers -TimeoutSec 15
            if ($jobs | Where-Object { $_.id -eq "$jobId" }) {
                throw 'Deleted test job still appears in the collection.'
            }
            Write-Host 'Test upload removed.'
        }
        catch {
            if ($testPassed) { throw }
            Write-Warning "Could not verify cleanup for test job $jobId."
        }
    }
}
