# Audio Translator

Transcribe English WAV files on a 4 GB NVIDIA Nano, rewrite the text in plain English, and highlight nouns, adjectives and adverbs. Android and Windows users can upload private recordings or browse results imported from a shared FTP source.

## Repository map

- [Flutter app](apps/audio-translator/README.md)
- [Gateway API](services/gateway/README.md), [ingestion](services/ingestion/README.md), [transcription](services/transcription/README.md), and [text processing](services/text-processing/README.md)
- [PostgreSQL](infra/postgresql/README.md), [RabbitMQ](infra/rabbitmq/README.md), and [local model runtime](infra/models/README.md)
- [Product requirements](docs/product-requirements-document.md) and [software design, ERD and wireframes](docs/software-design-specification.md)

## Run

1. On the Nano, install Docker with Compose and provision the [local model runtime](infra/models/README.md). Copy `.env.example` to `.env`. Set unique URL-safe passwords, an internal ingestion key, and a random token per app account. The JSON keys in `APP_TOKENS` are stable account IDs.
2. Run `docker compose config --quiet` and `docker compose up --build -d` from the repository root. Verify the [gateway health endpoint](services/gateway/README.md). Enable FTP only after verifying the producer's completion signal.
3. For a different client device, configure the [gateway TLS certificate and bind address](services/gateway/README.md). Open the [Flutter app](apps/audio-translator/README.md), enter the Nano API origin, and sign in with a configured token. Use **Choose WAV** or open **Shared FTP** to view imported jobs.

For local development, use the [Visual Studio Code launch profiles](apps/audio-translator/README.md#run-and-debug-in-visual-studio-code) to start the Flutter frontend by itself or with the local Docker backend.

For acceptance, run a representative two-minute English WAV through the external FTP source on the actual Nano. Record JetPack, exact board model, model versions, peak memory and time from ready file to displayed result. The target is five minutes. Verify a shared result can be deleted and regenerated, and that private uploads are isolated between accounts.
