# Transcription

## Overview

Consumes `audio.ready` events and creates an English transcript. Owns `transcription.transcript` and `transcription.logs`.

## Key features

- Normalises audio to mono 16 kHz PCM with FFmpeg.
- Runs a local speech model under the shared inference lock.
- Commits the transcript and `transcript.ready` event before acknowledging the broker message.

## Architecture

The container starts `python -m src.entrypoints.worker`. See the [service architecture](docs/architecture.md) for dependencies and data flow.

## Technology stack

Python 3.11, FFmpeg, whisper.cpp, PostgreSQL and RabbitMQ.

## Repository structure

| Path | Contents |
| --- | --- |
| `docs/` | Component architecture and runtime behavior |
| `build/` | Docker Compose service definition |
| `src/entrypoints/` | HTTP routes or message handlers |
| `src/domain/` | Service workflows |
| `src/data_access/` | SQL repositories and persistence |
| `src/adapters/` | External integrations |
| `tests/unit/` | Isolated unit tests |
| `tests/integration/` | Tests using real infrastructure dependencies |

## Prerequisites

Use Docker with Compose and Linux containers. Configure the [root environment](../../README.md#local-full-stack-development-on-windows). The test harness also needs PowerShell. For real inference, provision the [compatible model runtime](../../infra/models/README.md).

## Getting started

From the repository root, start the service and its required local dependencies.

```powershell
docker compose up -d --build transcription
```

Verify an uploaded recording moves to Simplifying and exposes an original transcript through the gateway. Inspect logs for `stage_completed` or `stage_failed`.

## Configuration

Place whisper-cli and speech.bin in services/transcription/runtime/models/, or set TRANSCRIPTION_MODEL_DIR to an absolute host path. Compose mounts that directory read-only at /models.

`TRANSCRIPTION_COMMAND` is a JSON argument array using `{audio}` and `{output}` placeholders. The default calls the included whisper.cpp adapter. Set `MODEL_TIMEOUT_SECONDS` to override the 300-second default. Compose derives `DATABASE_URL` and `RABBITMQ_URL`.

## Development

Keep entry-point handling, application workflows and persistence in their respective source directories. Rebuild with `docker compose up -d --build transcription` after a code change.

### Logging

Use `docker compose logs -f transcription` for container logs. Structured application events include the service, severity, event and job ID where available. PostgreSQL retains the service’s job audit records. Avoid including credentials or recording content in application log events.

## Testing

From the repository root in PowerShell:

```powershell
./tests/run-backend.ps1 -Suite Unit -Service transcription
./tests/run-backend.ps1 -Suite Integration -Service transcription
```

Unit tests check FFmpeg arguments and transcript trimming with a substitute model. Integration tests use real FFmpeg, the configured PostgreSQL role, and a substitute model to check transcript output, duplicate handling and outbox handoff. See the [repository test guide](../../tests/README.md) for the full pipeline.

## Build

Run `docker compose build transcription` from the repository root. The root Compose file extends this service’s [definition](build/compose.yaml). The shared [Dockerfile](../../infra/backend/Dockerfile) packages the service source and shared runtime.

## Deployment

Run `docker compose up -d --build --wait transcription` from the configured deployment checkout to deploy this service and its infrastructure dependencies. Use [the root stack deployment](../../README.md#run-on-the-nano) for the complete pipeline. Check `docker compose ps transcription` and the service logs after deployment.

## Contributing

Follow the [repository working agreements](../../AGENTS.md). Run unit and integration tests for changes here and the repository smoke test for changes that affect handoffs. Update the component docs alongside the change.

## Documentation

- [Service architecture](docs/architecture.md)
- [Backend contracts and job lifecycle](../../docs/system/software-architecture.md)
- [Repository test guide](../../tests/README.md)

## Known issues / roadmap

The configured speech adapter targets English. Transcription and text processing share one inference slot on the Nano. See the [product requirements](../../docs/requirements/product-requirements-document.md) for project scope.

## Licence

The repository has no licence file. Third-party dependencies and model assets retain their respective licences.
