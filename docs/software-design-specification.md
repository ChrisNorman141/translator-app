# Audio Translator — MVP design

Companion to [the PRD](product-requirements-document.md). The end-user device runs Flutter and an in-process Dart gateway on Android or Windows. The external source hosts FTP. The Nano runs the authenticated Python API and status relay, backend workers, RabbitMQ, PostgreSQL and local AI inference.

## Flutter patterns

| Pattern | How and why |
| --- | --- |
| Model–View–ViewModel (MVVM) | Give the collection, upload and result screens their own view models. Keep presentation and platform layout in widgets so both platforms share the same behaviour and the view models can be tested independently. |
| Repository and adapters | Provide session and recording repositories. Wrap the device gateway and native file picker behind adapters so the screens can use the same interfaces on both platforms. |
| Unidirectional state and commands | Render loading, data, empty, offline and error states from the view model. Model upload and delete as asynchronous commands to expose progress and guard against repeated taps. |
| Adaptive list–detail | On narrow screens drill down from recording list to detail. On wide screens show both side by side. Reuse the same transcript and highlight components in both layouts. |

[Flutter architecture guide](https://docs.flutter.dev/app-architecture/guide) · [Flutter command pattern](https://docs.flutter.dev/app-architecture/design-patterns/command)

## Service patterns

| Service | Patterns and rationale |
| --- | --- |
| Device gateway | **Facade and adapter.** Expose a Dart interface to Flutter for sign-in, uploads, queries and deletion. Refresh job status through the API while the app is open. The gateway runs in the app process on both platforms. |
| Nano API and status relay | **Backend for frontend and read model.** Authenticate requests and enforce collection permissions for uploads, reads and deletion. Consume RabbitMQ status events and persist collection revisions in the gateway schema. Serve current job status from PostgreSQL so clients can catch up after sleep. Keep broker and database credentials on the Nano. |
| Ingestion | **Scheduled poller and source adapters.** Poll FTP independently of the app and feed ready files and manual uploads into the same validation path. Use a unique filename claim for active FTP imports and store WAV copies in a managed Nano volume. |
| Transcription | **Queue worker and model adapter.** Read the stored WAV by reference, run local English speech-to-text and persist the transcript. An adapter makes model candidates interchangeable for on-device benchmarking. |
| Text processing | **Pipeline and model adapter.** Rewrite with a local LLM, tag the resulting text, and validate highlight spans. Keep tagging as a distinct step so a lightweight part-of-speech tagger can be evaluated independently. |
| Nano event producers and workers | **Transactional outbox and idempotent consumer.** Commit output and the outgoing event together. Publish with confirms and acknowledge deliveries after committing work. Make duplicate deliveries harmless by job ID and stage. Bound retries and record terminal failures. |

RabbitMQ carries job IDs and references. Keep an explicit concurrency limit for inference and benchmark one active recording with sequential model stages first. [RabbitMQ reliability guide](https://www.rabbitmq.com/docs/reliability)

## Database ERD

One PostgreSQL database. Prefixes indicate service schemas. Relationships across schemas denote logical links through stable IDs and service contracts. Each service writes its own tables.

```mermaid
erDiagram
    GATEWAY_ACCOUNT o|--o{ INGESTION_JOB : owns_manual_uploads
    INGESTION_JOB ||--o| TRANSCRIPTION_TRANSCRIPT : produces
    INGESTION_JOB ||--o| TEXT_PROCESSING_RESULT : produces
    TEXT_PROCESSING_RESULT ||--o{ TEXT_PROCESSING_HIGHLIGHT : contains
    INGESTION_JOB ||--o| GATEWAY_COLLECTION_ITEM : projects

    GATEWAY_ACCOUNT {
        uuid account_id PK
        string identity_subject UK
    }
    INGESTION_JOB {
        uuid job_id PK
        uuid owner_id "Null for shared FTP imports"
        string source_kind
        string filename
        string audio_storage_key
        string status
        timestamp created_at
    }
    TRANSCRIPTION_TRANSCRIPT {
        uuid job_id PK
        text original_text
        string model_version
    }
    TEXT_PROCESSING_RESULT {
        uuid job_id PK
        text simplified_text
        string model_version
    }
    TEXT_PROCESSING_HIGHLIGHT {
        uuid highlight_id PK
        uuid job_id FK
        int start_offset
        int end_offset
        string part_of_speech
    }
    GATEWAY_COLLECTION_ITEM {
        uuid job_id PK
        uuid owner_id "Null for shared FTP imports"
        string filename
        string status
        int revision
    }
```

Ingestion owns canonical job status. The gateway collection item is a projection. Enforce a unique FTP filename among active imports, including in-progress jobs. Keep a structured log table per service with timestamp, severity, optional job ID and event details. Service outbox tables hold pending events. These repeated infrastructure tables are omitted from the ERD. Define one Unicode offset convention in the API and test conversion to Dart string indices.

## UI wireframes

**Android · Collection and result**

```text
┌──────────────────────────┐    ┌──────────────────────────┐
│ Recordings       Account │    │ ‹ Recordings             │
│ [ Choose WAV ]           │    │ traffic.wav              │
│ [ My uploads ] [ Shared ]│    │ Shared FTP · Complete    │
│                          │    │                          │
│ traffic.wav     Complete ├───▶│ Simplified               │
│ morning.wav  Transcribing│    │ The pretty car moved     │
│                          │    │ slowly.                  │
│                          │    │ Noun Adjective Adverb    │
│                          │    │                          │
│                          │    │ Original transcript ▾    │
│                          │    │ [ Delete shared result ]  │
└──────────────────────────┘    └──────────────────────────┘
```

**Windows · Collection and detail**

```text
┌──────────────────────────────────────────────────────────────────┐
│ Recordings                                      Choose WAV  Account│
├─────────────────────────┬────────────────────────────────────────┤
│ [ My uploads ] [Shared] │ traffic.wav · Shared FTP · Complete     │
│                         │                                        │
│ › traffic.wav   Complete│ Simplified                             │
│   morning.wav    Queued │ The pretty car moved slowly.           │
│                         │ Noun · Adjective · Adverb              │
│                         │                                        │
│                         │ Original transcript                    │
│                         │ The beautiful car travelled slowly.   │
│                         │                  [Delete shared result]│
└─────────────────────────┴────────────────────────────────────────┘
```

Use distinct inline colours for **car** (noun), **pretty** (adjective) and **slowly** (adverb), with labels available on tap, keyboard focus or hover. Queue and failure states take the place of the result content until it becomes available. The shared-delete confirmation explains that the result disappears for everyone and that the WAV will be processed again if it is still on FTP.

## Job lifecycle and contracts

```mermaid
flowchart LR
    Ready["WAV ready on FTP or uploaded"] --> Queued
    Queued --> Transcribing --> Simplifying --> Complete
    Transcribing --> Failed
    Simplifying --> Failed
    Complete --> Deleted
    Failed --> Deleted
    Deleted -->|FTP WAV still present after cleanup| QueuedAgain["New job ID"]
    QueuedAgain --> Queued
```

- **API and event contracts.** The API serves OpenAPI for upload, list, detail and delete. RabbitMQ events carry the job ID and outbox revision, and status events also carry the stage. Reconnect by reloading persisted state.
- **Deletion and recovery.** Ingestion deletes the old job and cascades to its database records, releasing the FTP filename claim. It then removes the old Nano WAV copy by job ID. Workers and projections check the job ID so stale events cannot recreate the old result. The external WAV stays in place.
- **Acceptance checklist.** Benchmark FTP readiness to persisted result within five minutes for a two-minute WAV, with the app open to verify the display and the full stack running on the 4 GB Nano. Record peak memory and stage timing. Test partial uploads, duplicate delivery, client reconnect, cross-account visibility, deletion and fresh import of the same filename.
## First implementation milestone

The MVP uses provisioned account tokens and refreshes the persisted collection every three seconds while the app is open. RabbitMQ events update the Nano's collection projection. Docker mounts locally provisioned model binaries and weights for the two inference workers. Setup and smoke checks are in the [repository README](../README.md).

Scaffold the monorepo, then build one end-to-end path from a completed WAV on FTP to a saved result served by the Nano API. Use that path for the first hardware benchmark before expanding the UI and backend.

- **FTP readiness.** Use a temporary filename followed by a rename to `.wav` after upload when the recorder supports it. Verify that behaviour on the actual external source before relying on it. If the recorder cannot do this, establish another completion signal before enabling automated imports.
- **Nano benchmark inputs.** Record the exact Nano model and installed JetPack version, and use a representative two-minute English WAV. Run the full stack on the 4 GB Nano and record model compatibility, output quality, peak memory, and elapsed time from FTP readiness to display against the five-minute target. Use those measurements to select models.
- **Sign-in.** The API uses administrator-provisioned bearer tokens for stable account IDs. Use HTTPS when connecting from another device.
