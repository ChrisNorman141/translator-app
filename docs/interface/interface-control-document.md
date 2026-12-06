# Interface control document

| Boundary | Contract | Owner |
| --- | --- | --- |
| App to gateway | Bearer-authenticated HTTP job upload, list, detail, WAV playback and deletion. Remote access uses trusted TLS. Use the deployed gateway's OpenAPI at /openapi.json and the linked contract table. | Gateway |
| Gateway to ingestion | Internal HTTP for upload and deletion with X-Internal-Key and account ownership derived from authentication. | Ingestion |
| FTP producer to ingestion | Producer exposes complete files under final WAV names. Ingestion identifies a shared recording by filename while its job exists. | FTP producer and ingestion |
| Services over RabbitMQ | Durable queues bind to the translator exchange. audio.ready, transcript.ready and job.status carry job ID and revision. Status events also carry status. Consumers can receive a delivery again. | Publishing and consuming services |
| Gateway to Flutter highlights | Each span uses inclusive start and exclusive end UTF-16 offsets into the simplified string. Kinds are nouns, adjectives and adverbs. | Gateway and Flutter app |

Review compatibility with all consumers before changing paths, field types, offsets, event keys or readiness rules. Check HTTP behaviour with the client and pipeline tests. Check message handoffs with the smoke test and FTP readiness against the actual producer.

See the [HTTP contract and errors](../system/software-architecture.md#http-contracts) and [event payloads and handoffs](../system/software-architecture.md#events-and-stage-handoffs).
