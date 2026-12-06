# Backend testing

The [private WAV walkthrough](docs/pipeline-walkthrough.md) explains the pipeline and the checks behind the smoke tests.

Run these commands from the repository root in PowerShell. Use Docker with Linux containers and a Compose version that supports `!override`.

```powershell
./tests/run-backend.ps1
./tests/run-backend.ps1 -Suite Unit -Service ingestion
./tests/run-backend.ps1 -Suite Migration
./tests/run-backend.ps1 -Suite Integration -Service ingestion
./tests/run-backend.ps1 -Suite Smoke
```

| Suite | What it checks |
| --- | --- |
| Unit | Runs each service's unit tests in its own image. No broker, database, or model runtime is started. |
| Migration | Checks a fresh PostgreSQL volume, a re-run, adoption of a legacy schema with data, transactional rollback and rejection of changed migration files. |
| Integration | Runs one service at a time against real PostgreSQL with its deployment database role. The worker tests use deterministic model commands. Transcription also runs FFmpeg. |
| Smoke | Uploads a generated WAV to a running gateway, checks ingestion, both worker handoffs through RabbitMQ, the stored result and collection revision, then deletes the job and checks that it is gone. |

With no options, the runner executes all four suites. `-Service` also accepts `gateway`, `transcription` and `text-processing`. With `-Service` alone it runs that service's unit and integration suites. The runner uses a unique Compose project and a dynamically assigned loopback gateway port, then removes the project's containers and volumes. Model fixtures check the pipeline and its wiring without testing model output quality.

Flutter tests run from the [app directory](../apps/audio-translator/README.md). Use the app for device and UI acceptance checks.

## Smoke test with real models

Run from the repository root against a local or staging Compose deployment with working model binaries and weights. The script requires PowerShell, an English speech WAV with known content and a provisioned test account.

```powershell
$env:TRANSLATOR_TEST_TOKEN = Read-Host 'Provisioned test account token'
try {
    ./tests/smoke-backend.ps1 -WavPath 'C:/test-data/known-speech.wav'
} finally {
    Remove-Item Env:TRANSLATOR_TEST_TOKEN
}
```

Supply `-BaseUri https://nano-test.example:8000` for a remote gateway with trusted TLS. The script probes health, uploads a uniquely named private WAV, and polls for a completed result and a broker-driven collection revision. It checks the transcript and rewrite fields and any highlight offsets. It removes its own job and verifies its absence once it has a job ID. If the upload response is lost, look for the smoke upload in the test account. The default polling budget is 720 seconds and can be set with `-TimeoutSeconds`.

On failure, inspect `docker compose ps` and `docker compose logs --tail 80 gateway ingestion transcription text-processing`. The [developer training guide](../docs/engineering-management/developer-training.md#choose-the-test-that-matches-the-change) covers app, FTP, privacy and content checks. The [system architecture](../docs/system/system-architecture.md#server-acceptance-evidence) defines the hardware acceptance benchmark.
