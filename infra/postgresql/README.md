# PostgreSQL container

See the [job data ERD](docs/job-data.mmd) and [data model notes](../../docs/system/software-design-specification.md#database-erd).

PostgreSQL stores the four service schemas, job logs, ingestion outbox and collection projection. The Compose volume retains database data across restarts. Use distinct URL-safe credentials for the bootstrap and service roles in the root environment. PostgreSQL is reachable on the Compose network.

## Apply migrations

The one-shot `database-migrations` container waits for PostgreSQL to accept TCP connections. Backend containers started by Compose wait for it to succeed. The runner uses the existing PostgreSQL bootstrap account, and each running service retains its scoped database role.

From the repository root, run migrations explicitly before updating an existing deployment. Back up PostgreSQL and the managed WAV volume together before an upgrade.

```powershell
docker compose run --rm database-migrations
docker compose up -d --build --wait --wait-timeout 120
```

On a fresh database, the [initial migration](migrations/0001_initial_schema.sql) creates the four schemas and their application roles. When adopting a database from the previous release, it checks the expected tables, columns and shared filename index, then records the baseline. Existing rows and role passwords are preserved. Investigate a failed legacy check using the migration output before proceeding.

## Add a migration

Add a SQL file under `migrations/` with the next four-digit version, such as `0002_add_job_index.sql`. Keep statements compatible with a single transaction and grant any new application permissions explicitly. The runner serializes migrations with a PostgreSQL advisory lock and records each version and SHA-256 checksum in `database_migrations.applied` in the same transaction as its SQL. Leave applied files intact and use a later migration for corrections.

The checksum covers the entire file, including comments and whitespace. The [migration runner](migrate.sh) documents how the lock, SQL and ledger updates work together.

## Verify

Run `./tests/run-backend.ps1 -Suite Migration` in PowerShell. The suite uses a disposable PostgreSQL volume and covers fresh installation, re-runs, adoption of existing data, rollback and checksum validation. [Repository test guide](../../tests/README.md)

For deployment diagnosis, inspect `docker compose logs database-migrations` and query the ledger with:

```powershell
docker compose exec postgresql psql -U translator -d translator -c 'TABLE database_migrations.applied'
```

Migration 0002 created gateway.push_device for legacy deployments. Offline clients use no cloud registrations and the table is inactive. Only the gateway service receives read and write access. Treat backups as sensitive.
