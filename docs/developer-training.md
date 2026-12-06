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
| **Audio Translator: Debug backend unit tests (WSL/Linux)** | Select a service and step through its unit suite with database and model calls replaced by test doubles. |

Use Flutter hot reload for UI changes. For Python changes, rerun the unit tests or rebuild the affected running service with `docker compose up -d --build <service>`. To diagnose a running backend, select **Terminal → Run Task → Audio Translator: Follow backend logs**, reproduce the issue and note the service and job ID. Stopping the Flutter debugger leaves containers running. Use `docker compose stop` at the end of local work.

## How Docker fits into this system

An **image** packages code and dependencies. A **container** is a running instance of an image. `infra/backend/Dockerfile` builds a Python image with the service code, dependencies and FFmpeg. Compose builds one image per service using the shared Dockerfile and starts each with its own entry point. It also starts PostgreSQL and RabbitMQ from their own images. Flutter runs on the user device outside Docker. [Docker Compose documentation](https://docs.docker.com/compose/)

Containers address each other by service name on a Compose network. The gateway is the sole backend port published on the host. Named volumes keep the database, broker data and managed WAVs across container restarts. The workers share the WAV volume and inference lock. Model binaries and weights are mounted read-only and must be compatible with the target architecture. Gateway TLS files are also mounted read-only. Removing volumes deletes persisted local data.

Each Python service starts from its own directory under `services/`. Begin there when changing service behaviour. The services share RabbitMQ transport, database access and worker execution in `libs/backend-common/common/`. Each service has a Compose definition under build/, entrypoints, domain, data access, and any external adapters directly under src/, and independent unit and integration suites.

## How RabbitMQ delivers a message

A **publisher** sends a message to an exchange with a routing key. A **binding** connects an exchange to a queue. A direct exchange routes the message to each queue whose binding key exactly matches the routing key. A **consumer** retrieves a message from the queue and runs the application handler. The queue can hold messages while the consumer is busy or unavailable. [RabbitMQ direct exchange tutorial](https://www.rabbitmq.com/tutorials/tutorial-four-python)

```mermaid
sequenceDiagram
    participant P as Publisher
    participant B as RabbitMQ direct exchange
    participant Q as RabbitMQ queue
    participant C as Consumer
    P->>B: Publish with routing key
    B->>Q: Route using the matching binding key
    B-->>P: Publisher confirm
    C->>Q: Request next message
    Q-->>C: Deliver message
    C->>C: Run handler and save outcome
    C-->>Q: Acknowledge delivery
```

A publisher confirm tells the publisher that RabbitMQ accepted the publish. A consumer acknowledgement tells RabbitMQ that the handler finished and the delivery can be removed. A delivery left unacknowledged when its connection closes can be delivered again. Application handlers therefore need to tolerate duplicates. [RabbitMQ confirms and acknowledgements](https://www.rabbitmq.com/docs/confirms)

## How Audio Translator uses RabbitMQ

```mermaid
flowchart LR
    Flutter["Flutter app"] -->|"HTTPS upload"| API["Gateway API"]
    API -->|"Internal HTTP"| Ingest["Ingestion"]
    FTP["External FTP source"] -->|"Ready WAV"| Ingest
    Ingest -->|"Register WAV and enqueue events"| DB[("PostgreSQL job data and outbox")]
    DB -->|"Pending event rows"| Dispatch["Ingestion outbox dispatcher"]
    Dispatch -->|"Publish by routing key"| Exchange
    subgraph Broker["RabbitMQ"]
      Exchange["translator direct exchange"]
      Exchange -->|"audio.ready"| Q1["transcription queue"]
      Exchange -->|"transcript.ready"| Q2["text_processing queue"]
      Exchange -->|"job.status"| Q3["gateway queue"]
    end
    Q1 --> Transcribe["Transcription worker"]
    Q2 --> Rewrite["Text-processing worker"]
    Q3 --> Project["Gateway status handler"]
    Transcribe -->|"Save transcript and enqueue next events"| DB
    Rewrite -->|"Save result and enqueue status"| DB
    Project -->|"Save collection revision"| DB
    Flutter -->|"Poll HTTP for status and detail"| API
    API -->|"Read saved jobs and results"| DB
```

Ingestion and the workers write state changes and their outgoing events in the same database transaction. The ingestion dispatcher reads that outbox and publishes persistent JSON messages. It clears outbox rows after confirmed publication. Messages carry a job ID and outbox revision, with a status field on `job.status`. Workers look up audio or text using the job ID. The handler commits its work before acknowledgement. If an interrupted publish or delivery causes a duplicate, workers check the current job stage and the gateway applies only newer revisions.

The shared [messaging module](../libs/backend-common/common/messaging.py) uses Pika's `basic_get` to poll each queue. Flutter polls the HTTP API. The API reads canonical status from PostgreSQL and includes the revision stored by the gateway's RabbitMQ handler.

### Inspect the broker and verify a handoff

Run these from the repository root while the local test stack is up.

```powershell
docker compose exec -T rabbitmq rabbitmq-diagnostics -q ping
docker compose exec -T rabbitmq rabbitmqctl list_bindings source_name destination_name routing_key
docker compose exec -T rabbitmq rabbitmqctl list_queues name messages_ready messages_unacknowledged
docker compose exec -T rabbitmq rabbitmqctl list_connections name user state
docker compose logs --tail 80 -f rabbitmq ingestion transcription text-processing gateway
```

- **Ping and bindings.** Ping checks node reachability. Look for the three routes from the `translator` exchange shown above. RabbitMQ also lists default-exchange bindings.
- **Queue depth.** `messages_ready` counts deliveries waiting to be fetched. A growing count suggests that the relevant handler is slower than incoming work or has stopped fetching. `messages_unacknowledged` counts deliveries that have been fetched and are awaiting acknowledgement. A worker can hold one while running inference or waiting for the shared inference lock. These are snapshots, so an idle system can show zeros across all queues.
- **Connections and logs.** Long-running workers and the gateway keep connections open. The outbox dispatcher connects for each dispatch pass. Because the services fetch with `basic_get`, `list_consumers` can be empty even when they are processing work.
- **End-to-end evidence.** Run the [smoke test](../tests/README.md) with a test WAV. A completed result for that new job proves both stage handoffs ran. A non-null collection revision proves the gateway handled at least one `job.status` event for that job. Use the printed job ID to correlate the result with service records.

See the [RabbitMQ CLI reference](https://www.rabbitmq.com/docs/man/rabbitmqctl.8) for the full command list.

## Choose the test that matches the change

| Scope | Fast check while developing | Production-like check on a test deployment |
| --- | --- | --- |
| Flutter app | Run the **Audio Translator: Run Flutter tests** task or `flutter test` from the app directory. Run `flutter analyze` for static analysis. | On each supported target you changed, sign in, upload a known WAV, observe progress and inspect the transcript, rewrite and highlights. Verify deletion and refresh after reconnecting. |
| Gateway | Unit tests check required authentication and that the list query receives the account ID. | Run the smoke test for health, authenticated listing, detail and deletion. Use two test accounts to verify private uploads remain isolated. |
| Ingestion | Unit tests check WAV header rejection, registration and queued events. | Smoke-test upload and deletion. For FTP changes, verify with the producer or a test FTP server that a temporary filename is skipped, a finalized WAV imports once while registered, and deleting its job allows a new ID if the source remains. |
| Transcription | Unit tests check FFmpeg arguments and transcript handling with a substitute model. | Compare the original transcript produced from a known English WAV with the recorded speech. |
| Text processing | Unit tests check UTF-16 highlight offsets. | Inspect the rewrite for preserved meaning and check that highlighted words fit their categories. |
| PostgreSQL and RabbitMQ | Use `docker compose ps` to check container health. | The health endpoint checks database access. The smoke test checks that a job moves through the workers and receives a broker-driven collection revision. |

Run **Audio Translator: Run backend unit tests in Docker** via **Terminal → Run Task** and select a service, or run the [repository test harness](../tests/README.md) in PowerShell. The harness can run each service's unit and integration suites independently. Its pipeline smoke suite starts all four services with real PostgreSQL and RabbitMQ and deterministic model commands.

To run one service's unit suite without Docker from the Linux or WSL repository root:

```bash
cd services/ingestion
PYTHONPATH="$PWD/.." ../../.venv/bin/python -m unittest discover -s tests/unit -v
```

Debugging lets you pause and inspect a controlled reproduction. Production-like testing runs rebuilt containers with live database and broker connections, configured models and uninterrupted execution. Use a test deployment with test recordings and accounts. Start the stack with `docker compose up -d --build --wait`, then follow the [smoke-test runbook](../tests/README.md). Run the [Nano acceptance checks](system-architecture.md#server-acceptance-evidence) for deployment or performance changes. A local smoke test exercises the pipeline. The Nano benchmark measures turnaround on target hardware.

## Before you commit

Run the fast checks for components you touched and exercise affected interfaces on the test deployment for changes across service boundaries. Record which checks ran and which need hardware, models or an external source. Update the nearest README and any affected architecture or Mermaid diagrams. Inspect the staged diff and commit the code, tests and documentation together.
