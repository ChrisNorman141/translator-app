# PostgreSQL container

Stores the four service schemas, job logs, ingestion outbox and collection projection. The Compose volume retains database data across restarts. First-time initialisation uses `init.sql` and `02-roles.sh`; existing volumes keep their schema. Use distinct URL-safe credentials for the bootstrap and service roles in the root environment.

Run `docker compose up -d postgresql` and `docker compose exec postgresql pg_isready -U translator -d translator` from the repository root. Only the Docker network reaches PostgreSQL. Back up the database and the Nano audio volume together.

Compose checks readiness over TCP so it waits for the network listener after first-time initialisation. The [repository test runner](../../tests/README.md) creates a separate PostgreSQL volume for its suites.
