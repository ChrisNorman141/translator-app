# Ingestion

The upload API, FTP poller and outbox dispatcher startup live in [api.py](api.py). Compose serves `ingestion.api:app` with Uvicorn.

Run the [backend unit tests](../../docs/developer-training.md#choose-the-test-that-matches-the-change) for WAV validation and registration. Use the [backend smoke test](../../infra/testing/README.md) for the deployed upload path, and the FTP check below for the external producer path.

Owns WAV storage, job status, FTP filename claims and the outbox in the `ingestion` PostgreSQL schema. The internal API receives uploads and deletes from the gateway. Postgres cascades a job deletion through application records, while ingestion removes its Nano WAV copy. The external FTP file stays in place.

Configure `FTP_HOST`, `FTP_PORT`, `FTP_USER`, `FTP_PASSWORD`, `FTP_DIRECTORY` and `FTP_POLL_SECONDS` in the root environment. Set `FTP_FINAL_WAV_READY=true` only after confirming the producer exposes its final `.wav` name on completion. The poller skips filenames already claimed and retries at the next poll. The dispatcher publishes durable outbox messages to RabbitMQ with publisher confirms.

Run with `docker compose up -d ingestion` from the repository root. Verify with `docker compose logs ingestion` and a finalised WAV with a new filename. Delete the result in the app and verify a subsequent poll creates a different job ID.
