#!/bin/sh
set -eu

# Use a stable filename order on every host. Migration versions sort as text.
export LC_ALL=C
cd "${1:-/migration/migrations}"
plan=$(mktemp)
trap 'rm -f "$plan"' EXIT

# Run the generated plan in one psql session so the advisory lock covers
# validation as well as every migration and its ledger entry.
cat > "$plan" <<'SQL'
SELECT pg_advisory_lock(754981352116433810);
CREATE SCHEMA IF NOT EXISTS database_migrations;
CREATE TABLE IF NOT EXISTS database_migrations.applied (
    version text PRIMARY KEY,
    filename text NOT NULL,
    checksum text NOT NULL,
    applied_at timestamptz NOT NULL DEFAULT now()
);
CREATE TEMP TABLE available_migrations (
    version text PRIMARY KEY,
    filename text NOT NULL,
    checksum text NOT NULL
);
SQL

for file in ./*.sql; do
    name=${file#./}
    if [ ! -f "$file" ] || ! printf '%s\n' "$name" | grep -Eq '^[0-9]{4}_[a-z][a-z0-9_]*\.sql$'; then
        printf 'Expected a migration named NNNN_description.sql, found: %s\n' "$file" >&2
        exit 1
    fi
    digest=$(sha256sum "$file")
    printf "INSERT INTO available_migrations VALUES ('%s', '%s', '%s');\n" \
        "${name%%_*}" "$name" "${digest%% *}" >> "$plan"
done

cat >> "$plan" <<'SQL'
DO $$
BEGIN
    IF EXISTS (
        SELECT FROM database_migrations.applied a
        LEFT JOIN available_migrations m USING (version)
        WHERE (a.filename, a.checksum) IS DISTINCT FROM (m.filename, m.checksum)
    ) THEN
        RAISE EXCEPTION 'An applied migration is missing or has changed';
    END IF;

    IF EXISTS (
        SELECT FROM available_migrations m
        WHERE m.version < (SELECT max(version) FROM database_migrations.applied)
          AND NOT EXISTS (SELECT FROM database_migrations.applied a WHERE a.version = m.version)
    ) THEN
        RAISE EXCEPTION 'An unapplied migration precedes an applied version';
    END IF;
END $$;
SQL

for file in ./*.sql; do
    name=${file#./}
    version=${name%%_*}
    # A migration and its ledger row commit together. A failed script can
    # therefore be retried without recording it as applied.
    cat >> "$plan" <<SQL
SELECT EXISTS (SELECT FROM database_migrations.applied WHERE version = '$version') AS already_applied \gset
\if :already_applied
\else
\echo Applying migration $name
BEGIN;
\i $file
INSERT INTO database_migrations.applied (version, filename, checksum)
SELECT version, filename, checksum FROM available_migrations WHERE version = '$version';
COMMIT;
\endif
SQL
done

psql --no-psqlrc --no-password --set ON_ERROR_STOP=1 --file "$plan"
