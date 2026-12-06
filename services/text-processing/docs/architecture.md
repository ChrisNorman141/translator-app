# Text Processing architecture

[Mermaid source](architecture.mmd)

The prompt expects JSON with `text` and `tags` fields. The included adapter strips a trailing `[end of text]` marker emitted by some llama.cpp builds. Custom commands should write JSON directly to the output file.

See the [service README](../README.md) for configuration, Docker deployment and verification.
