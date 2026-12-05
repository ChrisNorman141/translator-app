# Ingestion architecture

```mermaid
flowchart LR
    Gateway --> HTTP[Internal HTTP and key check]
    FTP[FTP poller] --> Recordings[Registration and deletion]
    HTTP --> Recordings
    Recordings --> Audio[(WAV volume)]
    Recordings --> Repository[Job repository]
    Repository --> Postgres[(Jobs and outbox)]
    Postgres --> Dispatcher[Outbox dispatcher]
    Dispatcher --> RabbitMQ
```

Manual uploads and FTP downloads converge at the same registration workflow. The FTP lookup avoids downloading a filename already present. A database uniqueness rule still resolves concurrent claims. Deletion cascades through database records and ingestion removes its local WAV. The external FTP source stays in place.

See the [service README](../README.md) for configuration, Docker deployment and verification.
