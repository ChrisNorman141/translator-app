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
