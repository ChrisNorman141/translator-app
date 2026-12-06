# Operations and support runbook

| Symptom | Initial checks |
| --- | --- |
| Gateway unavailable | Check Compose service status, migration completion, gateway logs and the health endpoint. Check bind address and trusted TLS from the client device. |
| Job stuck | Find its job ID, inspect ingestion and worker logs, and check RabbitMQ queue depth and service connections. Check model files and the shared inference slot. |
| FTP item missing | Check FTP settings, connectivity, final-name readiness, polling interval and whether a job already claims that filename. |
| Access or playback failure | Check gateway origin and account token, collection ownership and the managed WAV on the backend. |
| Host or storage failure | Identify the last recoverable database backup and managed audio snapshot. Restore using the documented PostgreSQL procedure and validate collection, playback and a new job. |

Record affected jobs, time, deployment revision and recovery actions in the incident record. Limit access to logs and recordings during diagnosis. At handover, confirm the operator can provision accounts and models, rotate credentials, inspect services, restore data and run the end-to-end checks.

See the [deployment guide](../../README.md#deployment), [RabbitMQ inspection guide](../../infra/rabbitmq/README.md) and [PostgreSQL operations](../../infra/postgresql/README.md).
