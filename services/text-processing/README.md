# Text processing

Consumes RabbitMQ `transcript.ready` events, calls a local LLM, and stores simplified English and validated UTF-16 highlight offsets in `text_processing.result`. The MVP uses the model's word classifications for nouns, adjectives and adverbs. An inference lock shared with transcription limits memory pressure.

Provision the [local runtime](../../infra/models/README.md) and set `SIMPLIFICATION_COMMAND` if replacing the included adapter. Run with `docker compose up -d text-processing` from the repository root. Verify a job reaches Complete and that the app displays the original and simplified text with inline colours.
