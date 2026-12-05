# Audio Translator

Transcribe English WAV files on a 4 GB NVIDIA Nano, rewrite the text in plain English, and highlight nouns, adjectives and adverbs. Android and Windows users can upload private recordings or browse results imported from a shared FTP source.

## Repository map

- [Flutter app](apps/audio-translator/README.md)
- [Gateway API](services/gateway/README.md), [ingestion](services/ingestion/README.md), [transcription](services/transcription/README.md), and [text processing](services/text-processing/README.md)
- [PostgreSQL](infra/postgresql/README.md), [RabbitMQ](infra/rabbitmq/README.md), and [local model runtime](infra/models/README.md)
- [Product requirements](docs/product-requirements-document.md) and [software design, ERD and wireframes](docs/software-design-specification.md)
- [System context, deployment and interface overview](docs/system-architecture.md)
- [Implementation architecture, contracts and state diagrams](docs/software-architecture.md)
- [Stakeholder slide deck](docs/stakeholder-presentation.html)
- [Docker startup troubleshooting on Windows](docs/windows-docker-startup.md)
- [Developer training, VS Code profiles and test commands](docs/developer-training.md)
- [Repository test runner and full pipeline smoke test](tests/README.md)

Each backend service has its own `docs/`, `build/`, `src/` and `tests/` directories. The root [Docker Compose file](compose.yaml) combines the four service definitions with PostgreSQL and RabbitMQ.

## Prerequisites

### Frontend development

- Install the Flutter SDK and put it on your PATH. For the launch profiles, install Visual Studio Code and its Flutter extension. [Flutter setup](https://docs.flutter.dev/install) · [VS Code setup](https://docs.flutter.dev/tools/vs-code)
- For Windows desktop, install Visual Studio with the **Desktop development with C++** workload. For Android, install the Android SDK and set up an emulator or connect an Android device with USB debugging enabled. [Windows setup](https://docs.flutter.dev/platform-integration/windows/setup) · [Android setup](https://docs.flutter.dev/platform-integration/android/setup)
- Run `flutter doctor -v` and `flutter devices` to check your target. From `apps/audio-translator`, run `flutter pub get` to install app dependencies. Widget tests and the frontend connection screen can run without Docker. Signed-in screens require a running gateway and an access token.

### Local full-stack development on Windows

1. Complete the Windows frontend setup above. Install and start Docker Desktop with the WSL 2 backend for Linux containers. Reopen VS Code after installing Docker. [Docker Desktop for Windows](https://docs.docker.com/desktop/setup/install/windows-install/) · [WSL 2 backend](https://docs.docker.com/desktop/features/wsl/)
2. In the terminal you will use to start the app, run `docker version` and check for both **Client** and **Server**. Run `docker compose version` and `Get-Command docker-credential-desktop`. If a command is missing, see the [Windows Docker startup guide](docs/windows-docker-startup.md).
3. From the repository root, run `if (-not (Test-Path .env)) { Copy-Item .env.example .env }`. Set distinct random URL-safe passwords and an ingestion key, and configure `APP_TOKENS` with a stable account ID and a random token of at least 24 characters. Keep the default loopback address and TLS settings for same-machine testing. Leave `FTP_HOST` blank for manual uploads.
4. To process WAV files end to end, provision the [model runtime](infra/models/README.md) with binaries compatible with the Linux containers and host CPU architecture, plus the model weights.

Select **Audio Translator: Full Stack (Windows)** in **Run and Debug**, or start the backend manually from the repository root in PowerShell:

```powershell
docker compose config --quiet
docker compose build
docker compose up -d --wait --wait-timeout 120
docker compose ps
Invoke-RestMethod http://127.0.0.1:8000/health
```

The first build can take several minutes. Continue when the health check returns `status: ok`. Open the Flutter app and enter `http://127.0.0.1:8000` and the token value from `APP_TOKENS`. You can sign in and browse collections before provisioning models. WAV processing requires the model runtime.

## Test the backend

Run `./tests/run-backend.ps1` in PowerShell from the repository root. The runner builds a disposable Docker Compose project and runs unit tests, database migration checks, service integration tests and the full backend pipeline smoke test. It uses model fixtures, so it can run without model weights. [Repository test guide](tests/README.md)

## Run on the Nano

1. On the Nano, install Docker with Compose and provision the [local model runtime](infra/models/README.md). Prepare `.env` with deployment-specific credentials as described above.
2. From the repository root, run `docker compose config --quiet`, `docker compose build`, and `docker compose up -d --wait --wait-timeout 120`. For existing deployments, run the [database upgrade procedure](infra/postgresql/README.md#apply-migrations) before starting the updated backend. Verify the [gateway health endpoint](services/gateway/README.md). Enable FTP only after verifying the producer's completion signal.
3. For a different client device, configure the [gateway TLS certificate and bind address](services/gateway/README.md). Open the [Flutter app](apps/audio-translator/README.md), enter the Nano API origin, and sign in with a configured token. Use **Choose WAV** or open **Shared FTP** to view imported jobs.

For local development, use the [Visual Studio Code launch profiles](apps/audio-translator/README.md#run-and-debug-in-visual-studio-code) to start the Flutter frontend by itself or with the local Docker backend.

For acceptance, run a representative two-minute English WAV through the external FTP source on the actual Nano. Record JetPack, exact board model, model versions, peak memory and time from ready file to displayed result. The target is five minutes. Verify a shared result can be deleted and regenerated, and that private uploads are isolated between accounts.
