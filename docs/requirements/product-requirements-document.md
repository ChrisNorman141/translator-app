# Audio Translator — Product Requirements

## Goal

Turn recorded English speech into a transcript and a plain-English version with colour-coded highlights. Support for other languages is a future goal.

## Initial scope

- **Import audio.** Build a responsive Flutter/Dart app for Android phones and Windows laptops. Users can upload `.wav` files to their private collection and browse shared results from FTP imports. The MVP must process recordings at least two minutes long. Support for recordings of any length is the longer-term goal. Consider `.mp3` after WAV support is in place.
- **Simplify English with AI.** Use a speech-to-text model for English recordings and an LLM to rewrite the transcript as readable sentences. Prefer familiar words where they preserve the meaning, such as “pretty” in place of “beautiful” where appropriate. Show the original transcript alongside the simplified text.
- **Highlight words in context.** Colour-code words inline in the simplified sentences by part of speech. Start with nouns, adjectives, and adverbs, with a legend for the colours. For “The pretty car moved slowly,” highlight `car` as a noun, `pretty` as an adjective, and `slowly` as an adverb. Domain-specific tags such as `Vehicle` are a future enhancement.
- **Poll an FTP server.** The ingestion service checks the configured FTP directory at regular intervals, even when the app is closed. On each check, it queues newly discovered WAV files that are ready to read in full. Keep partial files out of the queue and avoid processing the same file twice. Show results in the app as soon as processing completes.
- **Show processing status.** Use RabbitMQ to dispatch jobs and pass events between ingestion, transcription, and text-processing microservices. The Flutter app receives RabbitMQ-backed status updates through an app-facing gateway and shows queued, transcribing, simplifying, complete, or failed jobs.

## Device architecture

- **MVP turnaround target.** For a two-minute WAV, show the completed result within five minutes of the file becoming ready on FTP, including polling delay, queue time, and processing. This is 2.5 times the audio duration for the benchmark. Verify it on the 4 GB Nano.

- **Required stack.** Flutter/Dart for the UI, RabbitMQ for messaging, Python for backend microservices, and Docker for containerisation. Package the Nano services and infrastructure as containers.
- **End-user device.** An Android phone or Windows laptop runs the Flutter frontend and its in-process Dart gateway. The gateway calls the authenticated Python API on the Nano for uploads, collections, deletion, and live status.
- **External source.** A separate device hosts the FTP server. The Nano's ingestion service polls it for new WAV files.
- **NVIDIA Nano.** Runs the authenticated Python API and status relay, the ingestion, transcription, and text-processing microservices, RabbitMQ, and PostgreSQL. The API enforces collection permissions and relays RabbitMQ-backed status. Broker and database access stay on the Nano. Both AI models run locally on the 4 GB Nano.

```mermaid
flowchart LR
    subgraph Device["End-user device (Android phone or Windows laptop)"]
        App[Flutter frontend] -->|WAV upload| Gateway[App gateway]
        Gateway -->|Live status and results| App
    end

    subgraph Nano[NVIDIA Nano]
        API[Authenticated Python API and status relay]
        Ingest[Ingestion service] -->|Audio ready| MQ[RabbitMQ]
        MQ -->|Transcription job| STT[Transcription service]
        STT -->|Transcript ready| MQ
        MQ -->|Text processing job| NLP[Text processing service]
        NLP -->|Result ready| MQ
        DB[(Database with per-service namespaces)]
        Ingest -->|Import records and logs| DB
        STT -->|Transcripts and logs| DB
        NLP -->|Processed text and logs| DB
    end

    subgraph External["External source"]
        Server[FTP server]
    end

    Ingest -->|Poll for new WAV files| Server
    Gateway <-->|Uploads, collections, deletion and live status| API
    API -->|Submit manual upload| Ingest
    MQ -->|Job status and results| API
    API -->|Collection data and logs| DB
```

## Data storage

Retain application records indefinitely unless a user deletes them. Any app user can delete a shared FTP result. Deletion removes its associated application records, including status, transcript, simplified text, highlights, and the import record used for deduplication. The original WAV stays on the external FTP server. If it is still present on the next successful poll, the ingestion service queues it again under a new job ID and generates a new shared result.

Use the WAV filename as the unique reference for FTP imports. The ingestion service stores it and the latest processing status in the database so later polls can recognise the same file. FTP-derived results are visible to all app users. Manually uploaded recordings and their results belong to the signed-in user's private collection, available on both Android and Windows.

Use one database with a separate namespace per service. Each service owns its logs and outputs and writes through a role scoped to its namespace. Use a shared job ID to correlate records and logs across services. PostgreSQL on the Nano is the proposed first-release choice, with one schema per namespace and persistent storage for the database container. [PostgreSQL schema documentation](https://www.postgresql.org/docs/18/ddl-schemas.html)

| Namespace | Service-owned data, in addition to logs |
| --- | --- |
| `ingestion` | File metadata, source references, and import and deduplication records |
| `transcription` | Original transcripts and transcription status |
| `text_processing` | Simplified sentences and part-of-speech tags for inline highlights |
| `gateway` | Saved collection views and job status received through RabbitMQ |

A graph database could support cross-recording questions such as which vehicle types are mentioned alongside the same locations across multiple reports. The initial workflow is centred on retrieving recordings and their outputs by job ID, so PostgreSQL is the proposed primary store. Revisit a graph database as a derived view if relationship exploration becomes a product requirement. [Neo4j graph database concepts](https://neo4j.com/docs/getting-started/appendix/graphdb-concepts/)
