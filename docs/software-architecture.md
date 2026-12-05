# Audio Translator software architecture

This reference describes the current source. For the device and deployment boundaries, see the [system architecture](system-architecture.md). The [design specification](software-design-specification.md) contains design intent, wireframes and the data model.

## Components and data

[Software architecture and RabbitMQ topology at a glance](software-architecture-rabbitmq.png)

```mermaid
flowchart TD
    Session["SessionView · address and token"] --> Dart["Dart Gateway · HTTP requests"]
    Session --> Recordings["Recordings · widget state and refresh"]
    Recordings --> Dart
    Dart --> API["FastAPI gateway · authorization and query"]
    API -->|"Upload and delete"| Ingest["Ingestion · FTP, WAV registration, outbox dispatch"]
    Ingest -->|"Publish pending outbox entries"| MQ["RabbitMQ · translator exchange"]
    MQ -->|"audio.ready"| STT["Transcription · FFmpeg and whisper.cpp"]
    MQ -->|"transcript.ready"| Text["Text processing · llama.cpp and highlight spans"]
    MQ -->|"job.status"| Projection["Gateway status consumer"]
    Ingest --> Store["PostgreSQL · service schemas"]
    STT -->|"Transcript, status and outbox"| Store
    Text -->|"Result, status and outbox"| Store
    Projection -->|"Collection projection"| Store
    API -->|"List and detail queries"| Store
```

| Owner | Implementation and stored data |
| --- | --- |
| Flutter app | [SessionView](../apps/audio-translator/lib/main.dart) validates the origin and tests the token through the list call. [Recordings](../apps/audio-translator/lib/recordings.dart) holds transient selection, collection and action state. [Dart Gateway](../apps/audio-translator/lib/gateway.dart) owns the HTTP client. |
| Gateway | [FastAPI gateway](../services/gateway/src/entrypoints/api.py) checks tokens, proxies mutations and serves SQL reads. `gateway.collection_item` stores projected status and the latest applied revision. The list reads canonical status from ingestion and left joins the projected revision. |
| Ingestion | [Ingestion](../services/ingestion/src/entrypoints/api.py) owns `ingestion.job`, `ingestion.outbox` and the WAV copy at `/audio/<job_id>.wav`. A missing owner ID denotes a shared FTP job. |
| Transcription | The [transcription worker](../services/transcription/src/entrypoints/worker.py) normalizes audio to mono 16 kHz PCM via FFmpeg, invokes whisper.cpp, then persists English text in `transcription.transcript`. |
| Text processing | The [text-processing worker](../services/text-processing/src/entrypoints/worker.py) invokes llama.cpp with a JSON grammar and persists a plain-English rewrite and highlight spans in `text_processing.result`. |

Each service has its own entry point. Both model stages use the [shared worker runner](../services/common/worker.py) for stage checks, the inference lock and transaction boundaries. The [model CLI](../services/model_runner.py) forwards existing configured commands to the service-specific adapters.

Each service defines its container command, configuration and mounts in its own `build/compose.yaml`. The [root Compose file](../compose.yaml) extends those definitions and supplies the common PostgreSQL and RabbitMQ dependencies. The shared Dockerfile copies one service's `src/` into each image.

## HTTP contracts

The gateway publishes FastAPI OpenAPI at `/openapi.json` and interactive documentation at `/docs`. The following table records the response fields used or returned by the implementation. Job endpoints require `Authorization: Bearer <token>`.

| Method and path | Input | Success response |
| --- | --- | --- |
| `GET /health` | No token | 200 with `{"status":"ok"}` after a database probe |
| `POST /jobs?filename=<name.wav>` | Raw WAV body | 201 with `{"id":"<UUID>"}` after registration |
| `GET /jobs` | No query parameters | 200 array of `id`, `filename`, `shared`, `status`, `revision`, `created_at`, `error`, newest first |
| `GET /jobs/{job_id}` | UUID path parameter | 200 object with `id`, `filename`, `shared`, `status`, `error`, `original_text`, `simplified_text`, `highlights` |
| `GET /jobs/{job_id}/audio` | UUID path parameter | 200 original WAV stream with `Content-Type: audio/wav` and `Cache-Control: no-store` |
| `DELETE /jobs/{job_id}` | UUID path parameter | 204 after database deletion and WAV unlink |

An invalid token returns 401. Missing jobs and other accounts' private jobs return 404 on detail and deletion. Invalid upload names or WAV headers return 400. The gateway returns 503 on an ingestion transport error. Read rows can contain null values for fields still pending, such as revision, text or highlights. Each highlight has inclusive `start` and exclusive `end` UTF-16 offsets and a `kind` of `nouns`, `adjectives` or `adverbs`.

For upload and delete, the gateway calls ingestion over internal HTTP with `X-Internal-Key` and an `owner` query parameter derived from the authenticated account. The gateway streams upload bytes to ingestion, which stages them on disk and checks the container header. Full audio decoding occurs in transcription.

For playback, the gateway authorizes the job against PostgreSQL and reads the managed WAV through a read-only mount. The app downloads it on first play to a temporary local file and releases the player and file when the detail panel closes or changes selection.

## Events and stage handoffs

[RabbitMQ pipeline diagram](rabbitmq-pipeline.png)

The [messaging module](../services/common/messaging.py) uses durable queues on the direct `translator` exchange. Each JSON message carries `job_id` and `revision` (the outbox row ID). Workers load audio or text by job reference.

See the [developer training guide](developer-training.md#how-audio-translator-uses-rabbitmq) for the full broker flow and inspection commands.

| Routing key | Produced when | Consumer and effect |
| --- | --- | --- |
| `audio.ready` | Ingestion registers a WAV | `transcription` claims the stage and writes the transcript |
| `transcript.ready` | Transcription saves the transcript and sets `simplifying` | `text_processing` writes the rewrite and highlight spans |
| `job.status` | Registration or processing updates status | `gateway` applies the event's additional `status` field if its revision is newer |

Stage results, status changes and outgoing events are committed together in PostgreSQL. The dispatcher confirms broker publication before clearing outbox entries. Consumers acknowledge after successful handler return. A delivery can recur if publishing or handling is interrupted. Workers check job ID and stage to avoid repeating committed work. Both workers share a file lock for one inference slot. A caught processing exception records a terminal failure. Infrastructure exceptions can cause the consumer to reconnect and receive the delivery again.

## Job state

```mermaid
stateDiagram-v2
    [*] --> queued: WAV registered
    queued --> transcribing: worker accepts audio.ready
    transcribing --> transcribing: interrupted delivery resumes
    transcribing --> simplifying: transcript committed
    simplifying --> complete: rewrite and highlights committed
    transcribing --> failed: processing exception
    simplifying --> failed: processing exception
    queued --> Removed: authorized DELETE
    transcribing --> Removed: authorized DELETE
    simplifying --> Removed: authorized DELETE
    complete --> Removed: authorized DELETE
    failed --> Removed: authorized DELETE
    Removed --> [*]
```

`Removed` represents a deleted row. Database cascades remove associated records and release the shared filename claim. Ingestion then removes the managed WAV. Workers check that the job still exists before saving output, and the projection ignores events for absent jobs. A remaining FTP source file can start a separate lifecycle under a new UUID.

## App session and refresh state

```mermaid
stateDiagram-v2
    [*] --> SignedOut
    SignedOut --> SignedOut: invalid address or empty token
    SignedOut --> Connecting: valid origin and token
    Connecting --> SignedOut: list request fails
    Connecting --> Collection: list request succeeds
    Collection --> ShowingDetail: select job
    ShowingDetail --> Collection: clear selection or job disappears
    Collection --> Collection: poll or retry refreshes list
    ShowingDetail --> ShowingDetail: refresh list and selected detail
    Collection --> SignedOut: sign out
    ShowingDetail --> SignedOut: sign out
```

The recordings screen refreshes every three seconds while mounted. Refresh failures display a retry banner and preserve the last successfully loaded data. Upload, delete and initial detail actions share an in-progress guard. On a wide layout the list and detail sit side by side. On a narrow layout selecting a job replaces the list with detail.
