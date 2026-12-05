import os
import uuid
from contextlib import contextmanager

import psycopg2


def query(statement, params=()):
    connection = psycopg2.connect(os.environ["TEST_DATABASE_URL"])
    try:
        with connection, connection.cursor() as cursor:
            cursor.execute(statement, params)
            if cursor.description:
                return cursor.fetchall()
    finally:
        connection.close()


@contextmanager
def seeded_job(status, owner="pipeline-test"):
    job_id = str(uuid.uuid4())
    query(
        "INSERT INTO ingestion.job (id, filename, status, owner_id) VALUES (%s, %s, %s, %s)",
        (job_id, "sample.wav", status, owner),
    )
    try:
        yield job_id
    finally:
        query("DELETE FROM ingestion.job WHERE id = %s", (job_id,))
