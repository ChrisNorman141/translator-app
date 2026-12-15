# Nano model runtime

The workers use local CLI binaries and share an inference lock on the Nano. Docker includes Python and FFmpeg. Provision CPU builds compatible with the backend image's architecture and libraries, set executable permissions on the Nano, and supply readable model weights.

| Worker | Default host directory | Files | Host path override |
| --- | --- | --- | --- |
| Transcription | `services/transcription/runtime/models/` | `whisper-cli`, `speech.bin` | `TRANSCRIPTION_MODEL_DIR` |
| Text Processing | `services/text-processing/runtime/models/` | `llama-cli`, `language.gguf` | `TEXT_PROCESSING_MODEL_DIR` |

Each container mounts its directory read-only at `/models`. For an existing deployment, move the four files into the listed directories or set both overrides in `.env` to the absolute path of your existing `infra/models/runtime/` directory. Existing `python model_runner.py` commands continue to work.

Verify the binaries with `docker compose run --rm transcription /models/whisper-cli --help` and `docker compose run --rm text-processing /models/llama-cli --help`. The [Whisper adapter](../../services/transcription/src/adapters/whisper.py), [llama.cpp adapter](../../services/text-processing/src/adapters/llama.py), and [JSON grammar](../../services/text-processing/src/adapters/result.gbnf) live with their owning services.

Override `TRANSCRIPTION_COMMAND` or `SIMPLIFICATION_COMMAND` with JSON argument arrays to use different runtimes. Transcription passes `{audio}` and `{output}`. Write the English transcript as UTF-8. Simplification passes `{prompt}` and `{output}`. Write JSON with `text` and a `tags` object containing word arrays named `nouns`, `adjectives`, and `adverbs`. Model fit, output quality, and the five-minute target require the actual Nano benchmark.
## Troubleshoot a missing CLI

If the worker reports `FileNotFoundError` for `/models/whisper-cli` or `/models/llama-cli`, check the live mounts with `docker compose exec -T transcription ls -lh /models` and `docker compose exec -T text-processing ls -lh /models`. An empty directory can mean the files are still in the former shared runtime directory. Copy each pair into its default host directory above to update running bind mounts without disconnecting the debugger. If you change the directory overrides instead, recreate the workers with `docker compose up -d --no-deps transcription text-processing` using the same Compose files as the running stack.
