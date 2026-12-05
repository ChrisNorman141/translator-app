# Transcription

The transcription handler and whisper.cpp adapter live in [worker.py](worker.py). Compose starts `python -m transcription.worker`, which fetches from the `transcription` queue.

Run the [backend unit tests](../../docs/developer-training.md#choose-the-test-that-matches-the-change) for normalization and transcript handling. Use the [backend smoke test](../../infra/testing/README.md) with real speech to exercise the configured model.

Consumes RabbitMQ `audio.ready` events and writes the original English transcript to `transcription.transcript`. FFmpeg normalises WAV audio for the local speech model. Inference shares one slot with text processing. The worker commits its result and handoff event before acknowledging the message.

Provision the [local runtime](../../infra/models/README.md) and set `TRANSCRIPTION_COMMAND` if replacing the included adapter. Run with `docker compose up -d transcription` from the repository root. Verify an uploaded recording moves to Simplifying with an original transcript available. Model execution failures are recorded against the job.
