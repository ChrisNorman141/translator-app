-- The pre-migration release created these same tables on first start.
SELECT EXISTS (
    SELECT FROM pg_namespace
    WHERE nspname IN ('ingestion', 'transcription', 'text_processing', 'gateway')
) AS legacy_schema \gset

\if :legacy_schema
-- Refuse partial installations instead of marking them as initialized.
SELECT id, filename, owner_id, status, error, created_at FROM ingestion.job LIMIT 0;
SELECT id, job_id, routing_key, args FROM ingestion.outbox LIMIT 0;
SELECT job_id, original_text FROM transcription.transcript LIMIT 0;
SELECT job_id, simplified_text, highlights FROM text_processing.result LIMIT 0;
SELECT job_id, status, revision FROM gateway.collection_item LIMIT 0;
SELECT id, job_id, created_at, message FROM ingestion.logs LIMIT 0;
SELECT id, job_id, created_at, message FROM transcription.logs LIMIT 0;
SELECT id, job_id, created_at, message FROM text_processing.logs LIMIT 0;
SELECT id, job_id, created_at, message FROM gateway.logs LIMIT 0;
DO $$
BEGIN
    IF NOT EXISTS (
        SELECT FROM pg_index
        WHERE indexrelid = to_regclass('ingestion.shared_filename')
          AND indrelid = 'ingestion.job'::regclass AND indisunique AND indisvalid
    ) THEN
        RAISE EXCEPTION 'Legacy schema is missing the shared filename unique index';
    END IF;
END $$;
\else
CREATE SCHEMA ingestion;
CREATE SCHEMA transcription;
CREATE SCHEMA text_processing;
CREATE SCHEMA gateway;

CREATE TABLE ingestion.job (
    id uuid PRIMARY KEY,
    filename text NOT NULL,
    owner_id text,
    status text NOT NULL CHECK (status IN ('queued','transcribing','simplifying','complete','failed')),
    error text,
    created_at timestamptz NOT NULL DEFAULT now()
);
CREATE UNIQUE INDEX shared_filename ON ingestion.job(filename) WHERE owner_id IS NULL;

CREATE TABLE transcription.transcript (
    job_id uuid PRIMARY KEY REFERENCES ingestion.job(id) ON DELETE CASCADE,
    original_text text NOT NULL
);
CREATE TABLE text_processing.result (
    job_id uuid PRIMARY KEY REFERENCES ingestion.job(id) ON DELETE CASCADE,
    simplified_text text NOT NULL,
    highlights jsonb NOT NULL
);
CREATE TABLE gateway.collection_item (
    job_id uuid PRIMARY KEY REFERENCES ingestion.job(id) ON DELETE CASCADE,
    status text NOT NULL,
    revision bigint NOT NULL
);
CREATE TABLE ingestion.outbox (
    id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    job_id uuid NOT NULL REFERENCES ingestion.job(id) ON DELETE CASCADE,
    routing_key text NOT NULL,
    args jsonb NOT NULL DEFAULT '{}'::jsonb
);
DO $$
DECLARE namespace text;
BEGIN
    FOREACH namespace IN ARRAY ARRAY['ingestion','transcription','text_processing','gateway'] LOOP
        EXECUTE format('CREATE TABLE %I.logs (
            id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
            job_id uuid REFERENCES ingestion.job(id) ON DELETE CASCADE,
            created_at timestamptz NOT NULL DEFAULT now(),
            message text NOT NULL
        )', namespace);
    END LOOP;
END $$;
\endif

\getenv ingestion_password INGESTION_DB_PASSWORD
\getenv transcription_password TRANSCRIPTION_DB_PASSWORD
\getenv text_password TEXT_PROCESSING_DB_PASSWORD
\getenv gateway_password GATEWAY_DB_PASSWORD

SELECT format('CREATE ROLE %I LOGIN PASSWORD %L', name, password)
FROM (VALUES
    ('ingestion_app', :'ingestion_password'),
    ('transcription_app', :'transcription_password'),
    ('text_processing_app', :'text_password'),
    ('gateway_app', :'gateway_password')
) AS roles(name, password)
WHERE NOT EXISTS (SELECT FROM pg_roles WHERE rolname = name)
\gexec

GRANT USAGE ON SCHEMA ingestion TO ingestion_app, transcription_app, text_processing_app, gateway_app;
GRANT USAGE ON SCHEMA transcription TO transcription_app, text_processing_app, gateway_app;
GRANT USAGE ON SCHEMA text_processing TO text_processing_app, gateway_app;
GRANT USAGE ON SCHEMA gateway TO gateway_app;

GRANT SELECT, INSERT, DELETE, UPDATE ON ALL TABLES IN SCHEMA ingestion TO ingestion_app;
GRANT USAGE ON ALL SEQUENCES IN SCHEMA ingestion TO ingestion_app;
GRANT SELECT ON ingestion.job TO transcription_app, text_processing_app, gateway_app;
GRANT UPDATE (status, error) ON ingestion.job TO transcription_app, text_processing_app;
GRANT INSERT ON ingestion.outbox TO transcription_app, text_processing_app;
GRANT USAGE ON SEQUENCE ingestion.outbox_id_seq TO transcription_app, text_processing_app;
GRANT INSERT ON ALL TABLES IN SCHEMA transcription TO transcription_app;
GRANT USAGE ON ALL SEQUENCES IN SCHEMA transcription TO transcription_app;
GRANT SELECT ON transcription.transcript TO text_processing_app, gateway_app;
GRANT INSERT ON ALL TABLES IN SCHEMA text_processing TO text_processing_app;
GRANT USAGE ON ALL SEQUENCES IN SCHEMA text_processing TO text_processing_app;
GRANT SELECT ON text_processing.result TO gateway_app;
GRANT SELECT, INSERT, UPDATE ON ALL TABLES IN SCHEMA gateway TO gateway_app;
GRANT USAGE ON ALL SEQUENCES IN SCHEMA gateway TO gateway_app;
