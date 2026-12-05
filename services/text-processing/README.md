# Text processing

The handler, llama.cpp adapter and JSON grammar live in [text_processing](text_processing/worker.py). Compose starts `python -m text_processing.worker`, which fetches from the `text_processing` queue.

Run the [backend unit tests](../../docs/developer-training.md#choose-the-test-that-matches-the-change) for highlight offsets. The [backend smoke test](../../infra/testing/README.md) exercises the configured model and checks the persisted result.

Consumes RabbitMQ `transcript.ready` events, calls a local LLM, and stores simplified English and validated UTF-16 highlight offsets in `text_processing.result`. The MVP uses the model's word classifications for nouns, adjectives and adverbs. An inference lock shared with transcription limits memory pressure.

Provision the [local runtime](../../infra/models/README.md) and set `SIMPLIFICATION_COMMAND` if replacing the included adapter. Run with `docker compose up -d text-processing` from the repository root. Verify a job reaches Complete and that the app displays the original and simplified text with inline colours.

The included adapter removes the trailing `[end of text]` console marker emitted by some llama.cpp builds before the worker parses the JSON. Custom commands should write JSON directly to the output file.
