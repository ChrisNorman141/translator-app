# RabbitMQ container

See the [application topology](docs/topology.mmd) and [broker handoff and inspection guide](../../docs/engineering-management/developer-training.md#how-audio-translator-uses-rabbitmq).

Runs the durable `translator` exchange and queues for transcription, text processing and gateway status. The ingestion outbox publishes `audio.ready`, `transcript.ready`, and `job.status`. Messages carry the job ID and outbox revision. Workers acknowledge after committing durable changes. The Flutter app receives status through the gateway API.

Set `RABBITMQ_PASSWORD` in the root environment. Run `docker compose up -d rabbitmq` and `docker compose exec rabbitmq rabbitmq-diagnostics -q ping` from the repository root. The broker port is private to the Docker network.

See the [developer training guide](../../docs/engineering-management/developer-training.md#inspect-the-broker-and-verify-a-handoff) for commands to inspect bindings, queue depth and connections and verify a handoff.
