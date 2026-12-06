import os
from contextlib import contextmanager
from pathlib import Path

import psycopg2
from psycopg2.extras import Json, RealDictCursor

AUDIO = Path(os.getenv("AUDIO_DIRECTORY", "/audio"))


@contextmanager
def database():
    connection = psycopg2.connect(os.environ["DATABASE_URL"])
    try:
        # The connection context makes a caller's writes one transaction. This
        # lets a state change and its associated outbox entries commit together.
        with connection, connection.cursor(cursor_factory=RealDictCursor) as cursor:
            yield cursor
    finally:
        connection.close()


def emit(cursor, job_id, routing_key, **args):
    cursor.execute(
        "INSERT INTO ingestion.outbox(job_id, routing_key, args) VALUES (%s, %s, %s)",
        (job_id, routing_key, Json(args)),
    )


def log(cursor, namespace, message, job_id=None):
    from psycopg2 import sql

    cursor.execute(
        sql.SQL("INSERT INTO {}.logs(job_id, message) VALUES (%s, %s)").format(
            sql.Identifier(namespace)
        ),
        (job_id, message),
    )


def status(cursor, job_id, value, error=None):
    cursor.execute(
        "UPDATE ingestion.job SET status=%s, error=%s WHERE id=%s",
        (value, error, job_id),
    )
    if cursor.rowcount:
        emit(cursor, job_id, "job.status", status=value)
