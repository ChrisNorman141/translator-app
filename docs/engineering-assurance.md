# Audio Translator engineering assurance walkthrough

This one-hour walkthrough is for all stakeholders. It explains the target deployment, follows a recording through the system, and identifies the evidence required for acceptance. Q&A follows the hour.

**Target verification is pending.** The deployment target is a 4 GB NVIDIA Nano. The pipeline example describes expected behavior and the checks available in the repository. [Target acceptance checks](system-architecture.md#server-acceptance-evidence)

## System overview and hardware · 0–8 min

Introduce the product through its inputs and outputs. A user submits a WAV from the Flutter app, or an external producer supplies a WAV through FTP. The system returns the original English transcript and a plain-English rewrite with highlights.

Use the context and deployment diagram to trace the two input paths and point out the boundary between the Android or Windows device and the target Nano. Identify where the API, workers, broker, database, WAV storage and model files run. [System context and hardware](system-architecture.md#system-context-and-deployment) · [Mermaid diagram](system-context-and-deployment.mmd) · [Nano deployment instructions](../README.md#run-on-the-nano)

The user device connects to the gateway over HTTPS using a provisioned token. The Nano runs the backend in Docker Compose, mounts model binaries and weights locally, and starts the application services after PostgreSQL migrations succeed. The FTP producer controls when a recording becomes eligible for import. [External interfaces and ownership](system-architecture.md#external-interfaces-and-ownership)

## Software · 8–20 min

- **Components and data.** Trace the app's HTTP calls and the backend's asynchronous processing. Identify which component owns job status, audio, transcripts, rewrites and collection revisions. [Software architecture](software-architecture.md#components-and-data) · [Mermaid diagram](software-components.mmd)
- **RabbitMQ topology.** Follow an outbox entry through the direct exchange to its consumer. Discuss confirmation, acknowledgement and how handlers deal with a repeated delivery. [Handoff contracts](software-architecture.md#events-and-stage-handoffs) · [Broker guide](developer-training.md#how-audio-translator-uses-rabbitmq) · [Mermaid diagram](../infra/rabbitmq/docs/topology.mmd)
- **Job state.** Follow a job from registration through processing to completion. Explain what the user sees on failure and how deletion affects persisted results. [Job lifecycle](software-architecture.md#job-state) · [Mermaid diagram](job-state.mmd)

The normal path is `queued → transcribing → simplifying → complete`. The `audio.ready` and `transcript.ready` events trigger the worker stages. The `job.status` event updates the gateway's collection projection. A processing exception records `failed`. If a delivery recurs after interruption, workers check the persisted stage, and the gateway applies only newer revisions. [State and event contracts](software-architecture.md#events-and-stage-handoffs)

## Flutter and Dart UI · 20–27 min

Walk through connecting to the gateway, uploading a recording, viewing progress, and opening the result or playing the original WAV. Explain the refresh and retry behavior from the user's perspective. [UI architecture](../apps/audio-translator/docs/architecture.md) · [Session and refresh diagram](../apps/audio-translator/docs/session-and-refresh.mmd) · [Design wireframes](software-design-specification.md#ui-wireframes)

## Services · 27–41 min

Follow the request from the gateway through the three processing services. At each boundary, identify the input, the persisted output, and what triggers the next step.

| Service | Walkthrough focus | Canonical sources |
| --- | --- | --- |
| Gateway | Authorize the upload and show how the API later serves status and results | [Architecture](../services/gateway/docs/architecture.md) · [Mermaid diagram](../services/gateway/docs/architecture.mmd) |
| Ingestion | Show where private uploads and FTP imports converge on WAV registration and the outbox | [Architecture](../services/ingestion/docs/architecture.md) · [Mermaid diagram](../services/ingestion/docs/architecture.mmd) |
| Transcription | Follow audio normalization and speech recognition through to the saved transcript and next event | [Architecture](../services/transcription/docs/architecture.md) · [Mermaid diagram](../services/transcription/docs/architecture.mmd) |
| Text processing | Follow the transcript through rewriting and highlight extraction to the stored result | [Architecture](../services/text-processing/docs/architecture.md) · [Mermaid diagram](../services/text-processing/docs/architecture.mmd) |

## Database · 41–47 min

Start with the ingestion job in the ERD. Follow its relationships to the transcript, rewrite, collection projection and outgoing events. Explain how ownership controls visibility and how deletion cascades through the related rows. [Data model](software-design-specification.md#database-erd) · [Mermaid ERD](../infra/postgresql/docs/job-data.mmd) · [PostgreSQL migration](../infra/postgresql/migrations/0001_initial_schema.sql)

## Pipeline walkthrough and acceptance evidence · 47–60 min

Follow one private WAV from upload and job UUID through both worker stages to the stored transcript and rewrite. Use that same UUID to explain collection revision and cleanup. [Private WAV walkthrough](../tests/docs/pipeline-walkthrough.md)

The evidence to point out is the UUID returned at registration, the completed detail and collection entries for that UUID, and the collection revision. The real-model smoke script checks both text fields and validates the bounds and kinds of any highlight spans. It then deletes the recording and verifies that the collection no longer contains the job. [Real-model smoke script](../tests/smoke-backend.ps1)

Use the smoke checks to explain what evidence can be collected for pipeline wiring and real-model execution. Close with the pending target checks for app behavior, access and recovery, FTP readiness and re-import, and Nano memory and elapsed time. The benchmark target is five minutes from FTP readiness to displayed result for a representative two-minute WAV. [Smoke tests](../tests/README.md) · [Target acceptance evidence](system-architecture.md#server-acceptance-evidence) · [Product requirements](product-requirements-document.md)
