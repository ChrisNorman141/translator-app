# Backend smoke test

Run from the repository root against a local or staging Compose deployment with working model binaries and weights. The script requires PowerShell, an English speech WAV with known content and a provisioned test account.

```powershell
$env:TRANSLATOR_TEST_TOKEN = Read-Host 'Provisioned test account token'
try {
    powershell.exe -NoProfile -ExecutionPolicy RemoteSigned -File ./infra/testing/smoke-backend.ps1 -WavPath 'C:/test-data/known-speech.wav'
} finally {
    Remove-Item Env:TRANSLATOR_TEST_TOKEN
}
```

Supply `-BaseUri https://nano-test.example:8000` for a remote gateway with trusted TLS. The script probes health, uploads a uniquely named private WAV, and polls for a completed result and a broker-driven collection revision. It checks the transcript and rewrite fields and any highlight offsets. It removes its own job and verifies its absence once it has a job ID. If the upload response is lost, look for the smoke upload in the test account. The default polling budget is 720 seconds and can be set with `-TimeoutSeconds`.

On failure, inspect `docker compose ps` and `docker compose logs --tail 80 gateway ingestion transcription text-processing`. The [developer training guide](../../docs/developer-training.md#choose-the-test-that-matches-the-change) covers app, FTP, privacy and content checks. The [system architecture](../../docs/system-architecture.md#server-acceptance-evidence) defines the hardware acceptance benchmark.
