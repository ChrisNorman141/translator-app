# Transcription

Consumes RabbitMQ `audio.ready` events and writes the original English transcript to `transcription.transcript`. FFmpeg normalises WAV audio for the local speech model. Inference shares one slot with text processing. The worker commits its result and handoff event before acknowledging the message.

Provision the [local runtime](../../infra/models/README.md) and set `TRANSCRIPTION_COMMAND` if replacing the included adapter. Run with `docker compose up -d transcription` from the repository root. Verify an uploaded recording moves to Simplifying with an original transcript available. Model execution failures are recorded against the job.
