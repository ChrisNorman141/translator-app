# Developer training for Audio Translator

Before changing code, read the [system architecture](system-architecture.md), [software architecture](software-architecture.md) and the README for the component you will change. The Flutter app uploads and displays recordings. The gateway authenticates requests, ingestion registers WAVs, RabbitMQ hands jobs to two workers, and PostgreSQL stores progress and results. The target deployment runs inference locally on a 4 GB NVIDIA Nano.

## Prepare your workspace

1. Open the repository root in VS Code. Install the Flutter extension and follow the [repository prerequisites](../README.md#prerequisites) for Windows or Android. Run `flutter pub get` from `apps/audio-translator`.
2. For backend work on Windows, start Docker Desktop in Linux container mode and configure the local `.env` per the [full-stack setup](../README.md#local-full-stack-development-on-windows). Leave FTP disabled for private upload testing.
3. For Python breakpoints, open the workspace in VS Code on Linux or via WSL. Install the Python and Python Debugger extensions there. From the root run `python3.11 -m venv .venv` and `.venv/bin/python -m pip install -r services/requirements.txt`. Use **Python: Select Interpreter** to select `.venv/bin/python`. The worker uses Linux file locking. Windows users can run the same unit tests in Docker. [VS Code Python debugging](https://code.visualstudio.com/docs/python/debugging)

## Debug in VS Code

Choose a profile in **Run and Debug**, set a breakpoint and press **F5**.

| Profile | When to use it |
| --- | --- |
| **Audio Translator: Frontend Only** | Inspect the Flutter app on the selected device. The sign-in screen can run by itself. Signing in requires a reachable gateway. |
| **Audio Translator: Full Stack (Windows)** | Build and start Compose, then debug the Windows Flutter app. Use `http://127.0.0.1:8000` and a provisioned token with the default local configuration. |
| **Audio Translator: Debug Flutter widget test** | Step through the sign-in validation regression and the UI code it exercises. |
| **Audio Translator: Debug backend unit tests (WSL/Linux)** | Step through gateway, ingestion, transcription and text-processing tests with database and model calls replaced by test doubles. |

Use Flutter hot reload for UI changes. For Python changes, rerun the unit tests or rebuild the affected running service with `docker compose up -d --build <service>`. To diagnose a running backend, select **Terminal → Run Task → Audio Translator: Follow backend logs**, reproduce the issue and note the service and job ID. Stopping the Flutter debugger leaves containers running. Use `docker compose stop` at the end of local work.

## How Docker fits into this system

An **image** packages code and dependencies. A **container** is a running instance of an image. `services/Dockerfile` builds a Python image with the service code, dependencies and FFmpeg. Compose starts that image with four commands for gateway, ingestion, transcription and text processing. It also starts PostgreSQL and RabbitMQ from their own images. Flutter runs on the user device outside Docker. [Docker Compose documentation](https://docs.docker.com/compose/)

Containers address each other by service name on a Compose network. The gateway is the sole backend port published on the host. Named volumes keep the database, broker data and managed WAVs across container restarts. The workers share the WAV volume and inference lock. Model binaries and weights are mounted read-only and must be compatible with the target architecture. Gateway TLS files are also mounted read-only. Removing volumes deletes persisted local data.

## Choose the test that matches the change

| Scope | Fast check while developing | Production-like check on a test deployment |
| --- | --- | --- |
| Flutter app | Run the **Audio Translator: Run Flutter tests** task or `flutter test` from the app directory. Run `flutter analyze` for static analysis. | On each supported target you changed, sign in, upload a known WAV, observe progress and inspect the transcript, rewrite and highlights. Verify deletion and refresh after reconnecting. |
| Gateway | Unit tests check required authentication and that the list query receives the account ID. | Run the smoke test for health, authenticated listing, detail and deletion. Use two test accounts to verify private uploads remain isolated. |
| Ingestion | Unit tests check WAV header rejection, registration and queued events. | Smoke-test upload and deletion. For FTP changes, verify with the producer or a test FTP server that a temporary filename is skipped, a finalized WAV imports once while registered, and deleting its job allows a new ID if the source remains. |
| Transcription | Unit tests check FFmpeg arguments and transcript handling with a substitute model. | Compare the original transcript produced from a known English WAV with the recorded speech. |
| Text processing | Unit tests check UTF-16 highlight offsets. | Inspect the rewrite for preserved meaning and check that highlighted words fit their categories. |
| PostgreSQL and RabbitMQ | Use `docker compose ps` to check container health. | The health endpoint checks database access. The smoke test checks that a job moves through the workers and receives a broker-driven collection revision. |

After configuring `.env`, run **Audio Translator: Run backend unit tests in Docker** via **Terminal → Run Task**. It rebuilds the image and runs tests in a temporary container without starting dependencies. In a Linux virtual environment, run `../../.venv/bin/python -m unittest discover -s ../tests -v` from `services/common`.

Debugging lets you pause and inspect a controlled reproduction. Production-like testing runs rebuilt containers with live database and broker connections, configured models and uninterrupted execution. Use a test deployment with test recordings and accounts. Start the stack with `docker compose up -d --build --wait`, then follow the [smoke-test runbook](../infra/testing/README.md). Run the [Nano acceptance checks](system-architecture.md#server-acceptance-evidence) for deployment or performance changes. A local smoke test exercises the pipeline. The Nano benchmark measures turnaround on target hardware.

## Before you commit

Run the fast checks for components you touched and exercise affected interfaces on the test deployment for changes across service boundaries. Record which checks ran and which need hardware, models or an external source. Update the nearest README and any affected architecture or Mermaid diagrams. Inspect the staged diff and commit the code, tests and documentation together.
