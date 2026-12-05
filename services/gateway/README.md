# Gateway API

The API and status handler live in [api.py](api.py). Compose starts the service with `python -m gateway.main` from the image's application directory.

`GET /jobs/{job_id}/audio` streams the original WAV from the read-only audio volume as `audio/wav`. It uses the same bearer token and private/shared visibility rules as recording detail. A missing, inaccessible or unavailable recording returns 404. The response asks intermediaries to avoid caching the audio.

Run the [backend unit tests](../../docs/developer-training.md#choose-the-test-that-matches-the-change) for authentication and list handling. The [backend smoke test](../../infra/testing/README.md) exercises the live gateway and database.

The Python API authenticates app accounts with provisioned bearer tokens, filters collections, forwards uploads and deletion to ingestion, and projects RabbitMQ job status in the `gateway` schema. The Flutter gateway refreshes collections over HTTP, including after disconnects. All signed-in accounts can view and delete shared FTP results. Manually uploaded jobs are visible and deletable by their owner.

Configure `APP_TOKENS` as a JSON object mapping stable account IDs to distinct random tokens of at least 24 characters. Set `INGESTION_KEY` for service-to-service calls. Start the full stack using the [root README](../../README.md#local-full-stack-development-on-windows) so uploads can reach ingestion and the workers. For same-host verification in PowerShell, run `Invoke-RestMethod http://127.0.0.1:8000/health` when TLS is disabled. A response of `status: ok` verifies gateway access to PostgreSQL. The app requires HTTPS for non-loopback connections.

For a real device, mount the Nano certificate and key under `infra/gateway/runtime/`, give container UID 10001 read access, and set `API_TLS_CERT=/tls/cert.pem`, `API_TLS_KEY=/tls/key.pem` and `API_BIND_ADDRESS` to the Nano's client-facing address. Use a certificate whose name matches the app URL and whose issuer the device trusts.

Routes are `GET /health`, `GET /jobs`, `GET /jobs/{id}`, `POST /jobs?filename=example.wav` with a raw WAV body, and `DELETE /jobs/{id}`. Uvicorn serves OpenAPI at `/openapi.json`.
