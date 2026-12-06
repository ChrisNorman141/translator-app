# Audio Translator system architecture

Audio Translator turns recorded English speech into an original transcript and a plain-English rewrite. It highlights nouns, adjectives and adverbs in the rewritten text. Android and Windows users can submit WAV files privately or browse a collection populated by an external FTP source. Inference runs on the backend host using locally provisioned models.

## System context and deployment

```mermaid
flowchart LR
    Producer["External recording producer"] -->|"Publishes final WAV"| FTP["External FTP server"]
    User["Android or Windows user"] --> App
    subgraph Device["User device"]
      App["Flutter app and in-process Dart gateway"]
    end
    subgraph Host["Backend host · target 4 GB NVIDIA Nano"]
      API["Gateway API"]
      Ingest["Ingestion"]
      Broker["RabbitMQ"]
      DB["PostgreSQL"]
      Migrations["One-shot database migrations"]
      Audio["Managed WAV volume"]
      Workers["Transcription and text-processing workers"]
      Models["Worker-specific model binary and weight mounts"]
      API -->|"Internal HTTP"| Ingest
      Ingest --> Audio
      Audio --> Workers
      Audio -->|"Read-only for playback"| API
      Ingest --> Broker
      Broker --> Workers
      Broker --> API
      Workers --> DB
      Ingest --> DB
      API --> DB
      DB -->|"Accepts TCP connections"| Migrations
      Migrations -->|"Startup gate"| API
      Migrations -->|"Startup gate"| Ingest
      Migrations -->|"Startup gate"| Workers
      Models --> Workers
    end
    App -->|"HTTPS · bearer token"| API
    Ingest -->|"FTP list and download"| FTP
```

Docker Compose runs the gateway, ingestion, two workers, RabbitMQ and PostgreSQL on the backend host. The same topology supports same-machine Windows development through Docker Desktop with Linux containers. Remote clients require a reachable gateway address and trusted TLS. The app permits plain HTTP for loopback development.

The backend containers started by Compose wait for [versioned PostgreSQL migrations](../infra/postgresql/README.md) to finish successfully.

## External interfaces and ownership

| Boundary | Exchange | Access and ownership |
| --- | --- | --- |
| User device → gateway | Upload WAV bytes, list jobs, fetch job detail, play the original WAV, delete jobs | A provisioned bearer token maps to an account. Private jobs are visible and deletable only by that account. Any authenticated account can view and delete shared jobs. Playback follows the same visibility rules. |
| Ingestion → external FTP server | Poll directory and download final `.wav` files | The producer owns the source file and its readiness signal. Enable polling only after verifying that final names mark completed uploads. Jobs already registered for a shared filename are skipped. |
| Operator → backend host | Provision tokens, FTP settings, model files and TLS; start and inspect Compose services | The backend holds managed WAV copies, job data, transcripts and results. Database and broker access stay inside the Compose deployment. |

Manual upload and FTP import converge at ingestion. The workers process jobs asynchronously, and the app periodically reads persisted state. Deleting a shared item removes it from everyone's collection. If the source WAV remains eligible on FTP, polling can import it again under a new job ID.

## Server acceptance evidence

The user reports that the basic solution appears to work. Server behaviour and Nano performance remain unverified. Use these checks in order.

| Check | Evidence to capture |
| --- | --- |
| Start Compose and query `GET /health` | Service status and gateway database connectivity. |
| Submit a representative English WAV through the app | The job reaches `complete` and displays the original transcript, rewrite and expected highlights. |
| Exercise access and recovery | Two accounts show private isolation and shared visibility. The app catches up after reconnecting. A failed recording displays an error. |
| Verify the real FTP producer | An in-progress file stays out of the collection. The final file imports once while its job exists. Deletion followed by re-import produces a new ID. |
| Benchmark on the target Nano | Record board, JetPack, model builds, peak memory and time from FTP readiness to displayed result. The PRD target is five minutes for a representative two-minute WAV. |

See the [PRD](product-requirements-document.md), [software architecture](software-architecture.md) and [deployment instructions](../README.md#run-on-the-nano). Open the [stakeholder deck](stakeholder-presentation.html) as a local file in a browser. Use arrow keys or the on-screen buttons to advance.
