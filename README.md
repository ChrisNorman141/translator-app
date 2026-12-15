# Audio Translator

## Overview

Audio Translator turns English WAV recordings into transcripts and plain-English rewrites with highlighted parts of speech. The Flutter app runs on Android and Windows. The backend runs local inference on a target 4 GB NVIDIA Nano.

## Offline operation

Once provisioned, the app and Nano work on a private LAN without internet access. On the target architecture, prepare all Compose images, the [model runtime](infra/models/README.md), credentials and a locally trusted gateway TLS certificate before disconnecting. Use a reachable LAN address for API_BIND_ADDRESS and local DNS or an IP covered by the certificate. Leave FTP disabled or point it to a LAN host. Start prebuilt images with **docker compose up -d --no-build --pull never**. Development builds and SDK setup may still need downloads.

Sign in once on the LAN. The [Flutter app](apps/audio-translator/README.md#completion-alerts) can then reopen saved results and queue WAVs while separated from the Nano. Transcription and rewriting run on the Nano when connected.

## Key features

- Upload private WAV recordings through the app or browse recordings imported from a shared FTP source.
- Track processing status and view the original transcript, rewrite, and highlighted nouns, adjectives, and adverbs.
- Play the original recording and delete results from the collection. If the source WAV remains on FTP, a deleted shared recording can be imported again.

## Architecture

The gateway is the client-facing API. Ingestion accepts WAVs from the gateway and the external FTP server. RabbitMQ carries job events between backend services, and PostgreSQL stores job state, results, and the transactional outbox. The model workers share one inference slot on the Nano.

```mermaid
flowchart LR
    App["Flutter app on Android or Windows"]
    FTP["External FTP server"]
    subgraph Nano["Backend host · target 4 GB NVIDIA Nano"]
        Gateway["Gateway API"]
        Ingestion["Ingestion"]
        Broker["RabbitMQ"]
        Transcription["Transcription · FFmpeg and whisper.cpp"]
        Text["Text processing · llama.cpp"]
        WAV[("Managed WAV volume")]
        DB[("PostgreSQL")]
        Migrations["One-shot database migrations"]

        Gateway -->|Upload and delete| Ingestion
        Ingestion -->|Write WAV| WAV
        WAV -->|Original audio| Gateway
        WAV -->|Read WAV| Transcription
        Ingestion -->|Publish outbox| Broker
        Broker -->|audio.ready| Transcription
        Broker -->|transcript.ready| Text
        Broker -->|job.status| Gateway
        Gateway --- DB
        Ingestion --- DB
        Transcription --- DB
        Text --- DB
        Migrations -->|Apply before backend startup| DB
    end
    App -->|HTTPS and bearer token| Gateway
    Ingestion -->|List and download final WAVs| FTP
```

An upload and an FTP import enter the same job lifecycle. Transcription stores the original text before text processing generates the rewrite and highlights.

```mermaid
stateDiagram-v2
    [*] --> queued
    queued --> transcribing: Audio event received
    transcribing --> simplifying: Transcript saved
    simplifying --> complete: Rewrite and highlights saved
    transcribing --> failed: Transcription fails
    simplifying --> failed: Text processing fails
```

See the [system architecture](docs/system/system-architecture.md) and [software architecture](docs/system/software-architecture.md) for device boundaries, API contracts, and message delivery.

## Technology stack

| Area | Technologies |
| --- | --- |
| Client | Flutter and Dart on Android and Windows |
| Backend | Python 3.11, FastAPI and Uvicorn |
| Messaging and persistence | RabbitMQ 4, PostgreSQL 16 and versioned SQL migrations |
| Local inference | FFmpeg, whisper.cpp and llama.cpp |
| Deployment and verification | Docker Compose, PowerShell, Python unittest and Flutter test |

## Repository structure

| Path | Contents |
| --- | --- |
| `apps/audio-translator/` | [Flutter app](apps/audio-translator/README.md) |
| `apps/engineering-docs/` | [Containerized MkDocs preview](apps/engineering-docs/README.md) |
| `services/` | [Gateway](services/gateway/README.md), [ingestion](services/ingestion/README.md), [transcription](services/transcription/README.md), [text processing](services/text-processing/README.md) |
| `libs/backend-common/` | [Shared Python messaging, storage, logging, and worker code](libs/backend-common/README.md) |
| `infra/` | [PostgreSQL and migrations](infra/postgresql/README.md), [RabbitMQ](infra/rabbitmq/README.md), and the [local model runtime](infra/models/README.md) |
| `tests/` | [Repository test runner and full pipeline smoke test](tests/README.md) |
| `docs/` | [Requirements](docs/requirements/product-requirements-document.md), [design](docs/system/software-design-specification.md), and [architecture](docs/system/system-architecture.md) |
| `compose.yaml` | [Root Docker Compose file](compose.yaml) joining service definitions with shared infrastructure |

Each backend service has its own `docs/`, `build/`, `src/`, and `tests/` directories.

## Prerequisites

- Install the Flutter SDK and put it on your PATH. Use `flutter doctor -v` and `flutter devices` to verify the target. [Flutter setup](https://docs.flutter.dev/install)
- For Windows desktop, install Visual Studio with **Desktop development with C++**. For Android, install the Android SDK and start an emulator or connect a device with USB debugging enabled. [Windows setup](https://docs.flutter.dev/platform-integration/windows/setup) · [Android setup](https://docs.flutter.dev/platform-integration/android/setup)
- Use Docker with Compose and Linux containers. On Windows, start Docker Desktop with the WSL 2 backend. Verify that `docker version` reports both Client and Server, and run `docker compose version` and `Get-Command docker-credential-desktop`. [Windows Docker startup guide](docs/release-and-deployment/windows-docker-startup.md)
- Use PowerShell for the repository test runner. For real audio processing, provision compatible Linux model binaries and weights for your host architecture. [Model runtime](infra/models/README.md)

## Getting started

### Local full-stack development on Windows

1. From the repository root, create the local environment file and set the values described under [Configuration](#configuration).

   ```powershell
   if (-not (Test-Path .env)) { Copy-Item .env.example .env }
   ```

2. Build and start the backend from the repository root.

   ```powershell
   docker compose config --quiet
   docker compose build
   docker compose up -d --wait --wait-timeout 120
   docker compose ps
   Invoke-RestMethod http://127.0.0.1:8000/health
   ```

3. When health returns `status: ok`, run the Flutter app from its directory.

   ```powershell
   cd apps/audio-translator
   flutter pub get
   flutter run -d windows
   ```

4. Enter `http://127.0.0.1:8000` and a token from `APP_TOKENS`. Use **Choose WAV** to submit a recording once the model runtime is ready. Health checks, sign-in, and collection browsing work before model provisioning.

## Configuration

| Area | Settings |
| --- | --- |
| Database and broker | Use distinct random URL-safe values for `POSTGRES_PASSWORD`, the four service database passwords, and `RABBITMQ_PASSWORD`. |
| Application access | Set `INGESTION_KEY` for internal calls. Set `APP_TOKENS` to a JSON object mapping stable account IDs to distinct random tokens of at least 24 characters. |
| Network and TLS | Keep `API_BIND_ADDRESS=127.0.0.1` and `API_TLS_CERT` and `API_TLS_KEY` unset for same-host development. For remote clients, set a reachable bind address and a trusted TLS certificate and key. |
| FTP imports | Leave `FTP_HOST` blank for manual uploads. Set the FTP connection and polling options to enable imports. Set `FTP_FINAL_WAV_READY=true` after verifying that the producer exposes the final filename only once the WAV is complete. |
| Models | The default `TRANSCRIPTION_COMMAND` and `SIMPLIFICATION_COMMAND` call the included adapters. Put compatible binaries and weights in the model runtime directory. |

See the [environment template](.env.example), [gateway configuration](services/gateway/README.md), [ingestion configuration](services/ingestion/README.md), and [model runtime setup](infra/models/README.md).

## Development

Use **Start** in VS Code with Flutter and Python Debugger installed to debug the selected Flutter device and all four containerized services. See [native completion alerts](apps/audio-translator/README.md#completion-alerts) for local Android and Windows notification setup. Use Flutter hot reload for UI changes. For backend changes, rebuild the affected service with `docker compose up -d --build <service>` and inspect logs with `docker compose logs -f <service>`. Structured job events include a job ID when available. [VS Code launch profiles](apps/audio-translator/README.md#run-and-debug-in-visual-studio-code) · [Developer training](docs/engineering-management/developer-training.md)

## Testing

From the repository root in PowerShell:

```powershell
./tests/run-backend.ps1
./tests/run-backend.ps1 -Suite Unit -Service ingestion
./tests/run-backend.ps1 -Suite Integration -Service ingestion
./tests/run-backend.ps1 -Suite Migration
./tests/run-backend.ps1 -Suite Smoke
```

The default run checks units, database migrations, service integrations, and the backend pipeline in a disposable Compose project. The automated smoke test uses real PostgreSQL and RabbitMQ with deterministic model substitutes. The test guide also covers the smoke test against a deployment with real models. [Repository test guide](tests/README.md)

Run `flutter analyze` and `flutter test` from `apps/audio-translator` for client checks. [Flutter app tests](apps/audio-translator/README.md)

## Build

Run `docker compose build` from the repository root to build all backend images, or `docker compose build ingestion` to build one service. Each service supplies a Compose definition in its `build/` directory. The shared Dockerfile packages the selected service and the common runtime. [Backend Dockerfile](infra/backend/Dockerfile)

Run `flutter build windows` or `flutter build apk` from `apps/audio-translator` with the corresponding target toolchain installed. [Flutter app](apps/audio-translator/README.md)

## Deployment

### Run on the Nano

1. Install Docker with Compose on the Nano. Prepare the deployment `.env` and provision the [local model runtime](infra/models/README.md).
2. From the deployment checkout, run `docker compose config --quiet` and `docker compose build`. For an existing installation, follow the [database backup and migration procedure](infra/postgresql/README.md#apply-migrations) before starting the updated backend.
3. Run `docker compose up -d --wait --wait-timeout 120` and verify [gateway health](services/gateway/README.md). Compose applies database migrations before starting the backend containers.
4. Configure the [gateway TLS certificate and bind address](services/gateway/README.md) for remote clients. Open the app, enter the Nano API origin, and sign in using a provisioned token. Enable FTP after verifying the producer’s completion signal.

For acceptance, use a representative two-minute English WAV from the production FTP source. Record the board model, JetPack, model versions, peak memory, and elapsed time from FTP readiness to the displayed result. Verify that deleted shared results re-import and that private uploads stay isolated between accounts. [Server acceptance checks](docs/system/system-architecture.md#server-acceptance-evidence)

## Contributing

Follow the [repository working agreements](AGENTS.md). Keep implementation, tests, and component documentation together. Run the affected component checks and the pipeline smoke test for cross-service changes. Update Mermaid diagrams when changes affect deployment, dependencies, message flow, or data relationships.

## Documentation

See the [documentation index](docs/README.md) for the project documents by category.

- [Engineering assurance walkthrough](docs/review/engineering-assurance.md)
- [Engineering docs preview in Docker and VS Code](apps/engineering-docs/README.md)
- [Product requirements](docs/requirements/product-requirements-document.md)
- [Software design, data model, and wireframes](docs/system/software-design-specification.md)
- [System context, deployment, and interfaces](docs/system/system-architecture.md)
- [Implementation architecture, contracts, and job lifecycle](docs/system/software-architecture.md)
- [Developer training and VS Code profiles](docs/engineering-management/developer-training.md)
- [Windows Docker troubleshooting](docs/release-and-deployment/windows-docker-startup.md)
- [Test guide and smoke test](tests/README.md)
- [Stakeholder slide deck](docs/review/stakeholder-presentation.html)

## Known issues / roadmap

- The five-minute turnaround target for a two-minute FTP recording still needs acceptance evidence on the target Nano with real models.
- The MVP targets English WAV recordings. Longer recordings and additional formats are longer-term goals. [Product requirements](docs/requirements/product-requirements-document.md)

## Licence

The repository has no project licence file. Third-party dependencies and separately provisioned model assets retain their respective licences.
