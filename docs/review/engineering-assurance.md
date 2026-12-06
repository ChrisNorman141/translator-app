# Audio Translator engineering assurance

Audio Translator turns recorded English speech into a transcript and a plain-English rewrite. It highlights nouns, adjectives and adverbs in the rewrite. Users can upload a private WAV or browse recordings imported into a shared collection.

**Target verification is pending.** The deployment target is a 4 GB NVIDIA Nano. The repository defines smoke tests and target acceptance checks for that deployment. [Target acceptance checks](../system/system-architecture.md#server-acceptance-evidence)

## System overview and hardware

The Flutter app runs on Android and Windows and connects to the gateway over HTTPS with a provisioned account token. An external recording producer supplies shared WAV files through FTP and controls when those files are ready to import. Both input paths converge at ingestion. [System context and interfaces](../system/system-architecture.md#external-interfaces-and-ownership) · [Context and deployment diagram](../system/system-context-and-deployment.mmd)

<!-- mermaid: docs/system/system-context-and-deployment.mmd -->

The Nano is intended to host the gateway, ingestion, both workers, RabbitMQ and PostgreSQL in Docker Compose. The backend stores managed copies of the WAV files, and the workers use model binaries and weights provisioned on the host. The application services start after the database migrations succeed. [Deployment architecture](../system/system-architecture.md#system-context-and-deployment) · [Nano deployment instructions](../../README.md#run-on-the-nano)

## Software

- **Components and data.** The app submits recordings and reads status and results through the gateway. Processing continues in the background after ingestion registers a job. [Software architecture](../system/software-architecture.md#components-and-data) · [Component diagram](../system/software-components.mmd)
- **RabbitMQ topology.** Services store outgoing events in a PostgreSQL outbox alongside the changes that produced them. The dispatcher clears entries after RabbitMQ confirms publication. If a delivery repeats, the workers check the saved job stage and the gateway applies only newer collection revisions. [Event contracts](../system/software-architecture.md#events-and-stage-handoffs) · [Broker guide](../engineering-management/developer-training.md#how-audio-translator-uses-rabbitmq) · [Topology diagram](../../infra/rabbitmq/docs/topology.mmd)
- **Job state.** A recording moves from **queued** to **transcribing**, **simplifying**, and **complete**. A processing exception marks the job **failed**, and the app can display the recorded error. [Job lifecycle](../system/software-architecture.md#job-state) · [State diagram](../system/job-state.mmd)

<!-- mermaid: docs/system/software-components.mmd -->

<!-- mermaid: infra/rabbitmq/docs/topology.mmd -->

<!-- mermaid: docs/system/job-state.mmd -->

## Flutter and Dart UI

Users connect with a gateway address and token. The collection screen lets them upload recordings and check progress. Selecting a completed recording opens the transcript and highlighted rewrite, with an option to play the original WAV. If a refresh fails, the app keeps the last successfully loaded data visible and offers a retry. [UI architecture](../../apps/audio-translator/docs/architecture.md) · [Session and refresh diagram](../../apps/audio-translator/docs/session-and-refresh.mmd) · [Design wireframes](../system/software-design-specification.md#ui-wireframes)

<!-- mermaid: apps/audio-translator/docs/session-and-refresh.mmd -->

## Services

| Service | Responsibility | Sources |
| --- | --- | --- |
| Gateway | Checks account access, forwards uploads to ingestion, and serves job status, results and original audio. | [Architecture](../../services/gateway/docs/architecture.md) · [Diagram](../../services/gateway/docs/architecture.mmd) |
| Ingestion | Registers private uploads and shared FTP imports, stores each WAV, and queues the event that starts transcription. | [Architecture](../../services/ingestion/docs/architecture.md) · [Diagram](../../services/ingestion/docs/architecture.mmd) |
| Transcription | Normalizes the audio, saves the English transcript, and queues the event that starts text processing. | [Architecture](../../services/transcription/docs/architecture.md) · [Diagram](../../services/transcription/docs/architecture.mmd) |
| Text processing | Reads the transcript and stores the plain-English rewrite and highlight spans. | [Architecture](../../services/text-processing/docs/architecture.md) · [Diagram](../../services/text-processing/docs/architecture.mmd) |

<!-- mermaid: services/gateway/docs/architecture.mmd -->

<!-- mermaid: services/ingestion/docs/architecture.mmd -->

<!-- mermaid: services/transcription/docs/architecture.mmd -->

<!-- mermaid: services/text-processing/docs/architecture.mmd -->

## Database

The ingestion job is the central record in PostgreSQL. The transcript, rewrite, collection projection and outgoing events all reference its job ID. Private jobs carry an account ID that the gateway uses to enforce visibility. Deleting a job removes the related database rows, and ingestion removes the managed WAV. [Data model](../system/software-design-specification.md#database-erd) · [Entity relationship diagram](../../infra/postgresql/docs/job-data.mmd) · [PostgreSQL migration](../../infra/postgresql/migrations/0001_initial_schema.sql)

<!-- mermaid: infra/postgresql/docs/job-data.mmd -->

## Pipeline walkthrough

When a user uploads a private English speech WAV, the gateway returns a job ID. Ingestion registers the recording, transcription saves the original English text, and text processing saves the rewrite and highlight spans. The same job ID links the upload, collection entry and result. The collection revision shows that the gateway has processed a status event. [Private WAV walkthrough](../../tests/docs/pipeline-walkthrough.md)

The automated smoke suite uses deterministic model commands to check service handoffs and result retrieval. The real-model smoke script checks that the collection and detail both report completion, that the transcript and rewrite contain text, and that any highlight spans have valid bounds and categories. It then removes the test job and checks that it disappears from the collection. [Smoke tests](../../tests/README.md) · [Real-model smoke script](../../tests/smoke-backend.ps1)

## Target acceptance

Verification on the Nano requires evidence that the stack starts, a representative recording completes through the app, access and recovery behave as expected, and the actual FTP producer's readiness signal supports import and re-import. The benchmark records peak memory and elapsed time from FTP readiness to the displayed result. The product target is five minutes for a representative two-minute WAV. [Target acceptance checks](../system/system-architecture.md#server-acceptance-evidence) · [Product requirements](../requirements/product-requirements-document.md)
