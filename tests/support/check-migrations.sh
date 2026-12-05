#!/bin/sh
set -eu

psql_value() {
    psql --no-psqlrc --no-password --set ON_ERROR_STOP=1 --tuples-only --no-align "$@"
}

assert_value() {
    actual=$(psql_value --command "$1")
    if [ "$actual" != "$2" ]; then
        printf 'Expected %s, got %s for %s\n' "$2" "$actual" "$1" >&2
        exit 1
    fi
}

run_migrations() {
    /bin/sh /migration/migrate.sh "$@"
}

files=$(find /migration/migrations -maxdepth 1 -name '*.sql' | wc -l)
assert_value 'SELECT count(*) FROM database_migrations.applied' "$files"
run_migrations
assert_value 'SELECT count(*) FROM database_migrations.applied' "$files"

# Provision the original schema without a migration ledger and give it data to preserve.
psql_value --command 'CREATE DATABASE legacy_migration_test'
export PGDATABASE=legacy_migration_test
psql_value --single-transaction --file /migration/migrations/0001_initial_schema.sql
psql_value --command "INSERT INTO ingestion.job (id, filename, status)
    VALUES ('00000000-0000-0000-0000-000000000001', 'legacy.wav', 'queued')"
assert_value "SELECT to_regclass('database_migrations.applied') IS NULL" t
INGESTION_DB_PASSWORD=unused-on-adoption run_migrations
assert_value 'SELECT count(*) FROM database_migrations.applied' "$files"
assert_value "SELECT filename FROM ingestion.job WHERE id='00000000-0000-0000-0000-000000000001'" legacy.wav
PGUSER=ingestion_app PGPASSWORD="$INGESTION_DB_PASSWORD" \
    assert_value "SELECT count(*) FROM ingestion.job WHERE filename='legacy.wav'" 1

fixture=$(mktemp -d)
trap 'rm -f "$fixture"/*.sql; rmdir "$fixture"' EXIT
cp /migration/migrations/*.sql "$fixture/"
cat > "$fixture/9999_test_migration.sql" <<'SQL'
CREATE TABLE public.migration_test (id integer);
SELECT 1 / 0;
SQL
if run_migrations "$fixture"; then
    echo 'Expected the invalid migration to fail' >&2
    exit 1
fi
assert_value "SELECT to_regclass('public.migration_test') IS NULL" t
assert_value "SELECT count(*) FROM database_migrations.applied WHERE version='9999'" 0

printf '%s\n' 'CREATE TABLE public.migration_test (id integer);' > "$fixture/9999_test_migration.sql"
run_migrations "$fixture"
assert_value "SELECT to_regclass('public.migration_test') IS NOT NULL" t
assert_value "SELECT count(*) FROM database_migrations.applied WHERE version='9999'" 1
echo '-- Change an applied migration' >> "$fixture/9999_test_migration.sql"
if run_migrations "$fixture"; then
    echo 'Expected the checksum mismatch to fail' >&2
    exit 1
fi
echo 'Database migration checks passed.'
