# Transcription architecture

[Mermaid source](architecture.mmd)

The common worker runner checks job state before running inference and commits the result and handoff together. FFmpeg runs with its own timeout. Use a deployment with compatible binaries and weights to verify speech output.

See the [service README](../README.md) for configuration, Docker deployment and verification.
