#!/bin/sh
set -eu
psql -v ON_ERROR_STOP=1 --username "$POSTGRES_USER" --dbname "$POSTGRES_DB" \
  -v ingestion_password="$INGESTION_DB_PASSWORD" \
  -v transcription_password="$TRANSCRIPTION_DB_PASSWORD" \
  -v text_password="$TEXT_PROCESSING_DB_PASSWORD" \
  -v gateway_password="$GATEWAY_DB_PASSWORD" <<'SQL'
CREATE ROLE ingestion_app LOGIN PASSWORD :'ingestion_password';
CREATE ROLE transcription_app LOGIN PASSWORD :'transcription_password';
CREATE ROLE text_processing_app LOGIN PASSWORD :'text_password';
CREATE ROLE gateway_app LOGIN PASSWORD :'gateway_password';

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
SQL
