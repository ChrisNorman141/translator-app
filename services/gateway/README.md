# Gateway API

## Overview

Provides the Flutter app’s HTTP API. Owns `gateway.collection_item` and `gateway.logs`, and reads recording and result data through the gateway database role.

## Key features

- Authenticates provisioned accounts and filters private or shared recordings.
- Streams WAVs without caching and forwards uploads and deletions to ingestion.
- Projects RabbitMQ job statuses in revision order.

## Architecture

The container starts `python -m src.entrypoints.main`. See the [service architecture](docs/architecture.md) for dependencies and data flow.

## Technology stack

Python 3.11, FastAPI, Uvicorn, HTTPX, PostgreSQL and RabbitMQ.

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

Use Docker with Compose and Linux containers. Configure the [root environment](../../README.md#local-full-stack-development-on-windows). The test harness also needs PowerShell.

## Getting started

From the repository root, start the service and its required local dependencies.

```powershell
docker compose up -d --build gateway ingestion
```

Run `Invoke-RestMethod http://127.0.0.1:8000/health` for the default local configuration. Run the pipeline smoke test to verify requests through ingestion and both workers.

## Configuration

Set `APP_TOKENS` to a JSON map of stable account IDs to distinct tokens of at least 24 characters. Set `INGESTION_KEY` to the same value as ingestion. `API_BIND_ADDRESS` defaults to `127.0.0.1`. To serve remote devices, use a trusted matching certificate and mount readable certificate and key files under `infra/gateway/runtime/`. Set `API_TLS_CERT=/tls/cert.pem` and `API_TLS_KEY=/tls/key.pem` together. Compose derives `DATABASE_URL` and `RABBITMQ_URL` from the deployment credentials.

## Development

Keep entry-point handling, application workflows and persistence in their respective source directories. Rebuild with `docker compose up -d --build gateway` after a code change.

### Logging

Use `docker compose logs -f gateway` for container logs. Structured application events include the service, severity, event and job ID where available. PostgreSQL retains the service’s job audit records. Avoid including credentials or recording content in application log events.

## Testing

From the repository root in PowerShell:

```powershell
./tests/run-backend.ps1 -Suite Unit -Service gateway
./tests/run-backend.ps1 -Suite Integration -Service gateway
```

Unit tests check token enforcement and owner-scoped query paths. Integration tests check record visibility and rejection of stale status revisions against PostgreSQL. See the [repository test guide](../../tests/README.md) for the full pipeline.

## Build

Run `docker compose build gateway` from the repository root. The root Compose file extends this service’s [definition](build/compose.yaml). The shared [Dockerfile](../../infra/backend/Dockerfile) packages the service source and shared runtime.

## Deployment

Run `docker compose up -d --build --wait gateway` from the configured deployment checkout to deploy this service and its infrastructure dependencies. Use [the root stack deployment](../../README.md#run-on-the-nano) for the complete pipeline. Check `docker compose ps gateway` and the service logs after deployment.

## Contributing

Follow the [repository working agreements](../../AGENTS.md). Run unit and integration tests for changes here and the repository smoke test for changes that affect handoffs. Update the component docs alongside the change.

## Documentation

- [Service architecture](docs/architecture.md)
- [Backend contracts and job lifecycle](../../docs/system/software-architecture.md)
- [Repository test guide](../../tests/README.md)

## Known issues / roadmap

Accounts and access tokens are provisioned through environment configuration. See the [product requirements](../../docs/requirements/product-requirements-document.md) for project scope.

## Licence

The repository has no licence file. Third-party dependencies and model assets retain their respective licences.

## Native push

Authenticated PUT /device accepts platform (fcm or wns), endpoint and enabled. The gateway owns gateway.push_device. Protect channel addresses in database backups. Completion projections select the uploader's devices or all subscribed accounts for shared FTP jobs. The gateway sends generic text through FCM HTTP v1 or WNS after commit. Delivery is best effort without durable retries. Expired endpoints are removed on provider rejection.

For FCM enable the Firebase Cloud Messaging API, grant a dedicated service account messaging send permission and place its JSON key at infra/gateway/runtime/fcm.json. Set FCM_CREDENTIALS=/tls/fcm.json in the root .env. For WNS set WNS_PACKAGE_SID and WNS_CLIENT_SECRET from the matching Partner Center app. Keep keys server-side. Rebuild Compose to apply migration 0002 and restart the gateway. Unconfigured platforms reject enrollment. See [device setup and verification](../../apps/audio-translator/README.md#completion-alerts).
