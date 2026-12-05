# Text Processing architecture

```mermaid
flowchart LR
    RabbitMQ --> Worker[Transcript event handler]
    Worker --> Rewrite[Rewrite and highlight extraction]
    Rewrite --> Llama[llama.cpp with JSON grammar]
    Rewrite --> Repository[Transcript and result repository]
    Worker --> Repository
    Repository --> Postgres[(PostgreSQL)]
```

The prompt expects JSON with `text` and `tags` fields. The included adapter strips a trailing `[end of text]` marker emitted by some llama.cpp builds. Custom commands should write JSON directly to the output file.

See the [service README](../README.md) for configuration, Docker deployment and verification.
