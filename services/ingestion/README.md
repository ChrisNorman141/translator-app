# Ingestion

## Overview

Accepts private WAV uploads and imports shared WAVs from FTP. Owns `ingestion.job`, `ingestion.outbox`, `ingestion.logs`, and the WAV copy in `/audio`.

Private uploads may include an upload_id UUID. Ingestion derives a stable job ID from the owner and upload ID so retries return the same existing job without replacing audio or repeating outbox events. Clients must use a fresh ID for each new upload. The guarantee lasts until the job is deleted. FTP and older clients keep their existing IDs. Verify with the ingestion integration suite.

## Key features

- Validates WAV headers and claims shared filenames without duplicates.
- Registers jobs, logs and outbox events within one PostgreSQL transaction.
- Dispatches durable events with RabbitMQ publisher confirms and removes WAV copies when jobs are deleted.

## Architecture

The container starts `uvicorn src.entrypoints.api:app --host 0.0.0.0 --port 8001`. See the [service architecture](docs/architecture.md) for dependencies and data flow.

## Technology stack

Python 3.11, FastAPI, Uvicorn, Python FTP client, PostgreSQL and RabbitMQ.

## Repository structure

| Path | Contents |
| --- | --- |
| `docs/` | Component architecture and runtime behavior |
| `build/` | Docker Compose service definition |
| `src/entrypoints/` | HTTP routes or message handlers |
| `src/domain/` | Service workflows |
| `src/data_access/` | SQL repositories and persistence |
| `tests/unit/` | Isolated unit tests |
| `tests/integration/` | Tests using real infrastructure dependencies |

## Prerequisites

Use Docker with Compose and Linux containers. Configure the [root environment](../../README.md#local-full-stack-development-on-windows). The test harness also needs PowerShell.

## Getting started

From the repository root, start the service and its required local dependencies.

```powershell
docker compose up -d --build ingestion
```

Upload through the gateway or enable FTP and add a finalized WAV with a new filename. Check the registration event in Docker logs. Delete a shared result and verify the next eligible poll queues the remaining FTP file with a new job ID.

## Configuration

Set `INGESTION_KEY` to the same value as gateway. Configure `FTP_HOST`, `FTP_PORT`, `FTP_USER`, `FTP_PASSWORD`, `FTP_DIRECTORY` and `FTP_POLL_SECONDS` as needed. Set `FTP_FINAL_WAV_READY=true` only once the producer exposes the final WAV filename after the write completes. Blank `FTP_HOST` disables polling. Compose derives `DATABASE_URL` and `RABBITMQ_URL`.

## Development

Keep entry-point handling, application workflows and persistence in their respective source directories. Rebuild with `docker compose up -d --build ingestion` after a code change.

### Logging

Use `docker compose logs -f ingestion` for container logs. Structured application events include the service, severity, event and job ID where available. PostgreSQL retains the service’s job audit records. Avoid including credentials or recording content in application log events.

## Testing

From the repository root in PowerShell:

```powershell
./tests/run-backend.ps1 -Suite Unit -Service ingestion
./tests/run-backend.ps1 -Suite Integration -Service ingestion
```

Unit tests check internal request authentication, WAV header rejection and registration. Integration tests check file and outbox writes, owner-scoped deletion, and cascading cleanup against PostgreSQL. The live FTP check uses the producer or a test FTP server. See the [repository test guide](../../tests/README.md) for the full pipeline.

## Build

Run `docker compose build ingestion` from the repository root. The root Compose file extends this service’s [definition](build/compose.yaml). The shared [Dockerfile](../../infra/backend/Dockerfile) packages the service source and shared runtime.

## Deployment

Run `docker compose up -d --build --wait ingestion` from the configured deployment checkout to deploy this service and its infrastructure dependencies. Use [the root stack deployment](../../README.md#run-on-the-nano) for the complete pipeline. Check `docker compose ps ingestion` and the service logs after deployment.

## Contributing

Follow the [repository working agreements](../../AGENTS.md). Run unit and integration tests for changes here and the repository smoke test for changes that affect handoffs. Update the component docs alongside the change.

## Documentation

- [Service architecture](docs/architecture.md)
- [Backend contracts and job lifecycle](../../docs/system/software-architecture.md)
- [Repository test guide](../../tests/README.md)

## Known issues / roadmap

FTP readiness depends on the producer’s final filename convention. Full audio decoding occurs in transcription. See the [product requirements](../../docs/requirements/product-requirements-document.md) for project scope.

## Licence

The repository has no licence file. Third-party dependencies and model assets retain their respective licences.
