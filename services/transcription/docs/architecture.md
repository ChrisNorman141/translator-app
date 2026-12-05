# Transcription architecture

```mermaid
flowchart LR
    RabbitMQ --> Worker[Audio event handler]
    Worker --> Transcription[Normalise and transcribe]
    Audio[(WAV volume)] --> Transcription
    Transcription --> FFmpeg
    Transcription --> Whisper[whisper.cpp]
    Worker --> Repository[Transcript and handoff repository]
    Repository --> Postgres[(PostgreSQL)]
```

The common worker runner checks job state before running inference and commits the result and handoff together. FFmpeg runs with its own timeout. Use a deployment with compatible binaries and weights to verify speech output.

See the [service README](../README.md) for configuration, Docker deployment and verification.
