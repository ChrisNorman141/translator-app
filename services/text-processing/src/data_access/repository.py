from psycopg2.extras import Json

from common.store import database, status


def load_transcript(job_id):
    with database() as cursor:
        cursor.execute("SELECT original_text FROM transcription.transcript WHERE job_id=%s", (job_id,))
        row = cursor.fetchone()
    return row["original_text"] if row is not None else None


def save_result(cursor, job_id, text, highlights):
    # Commit the rewrite and completion status together so a completed job
    # can always be read with its final result.
    cursor.execute("INSERT INTO text_processing.result VALUES (%s, %s, %s)", (job_id, text, Json(highlights)))
    status(cursor, job_id, "complete")
