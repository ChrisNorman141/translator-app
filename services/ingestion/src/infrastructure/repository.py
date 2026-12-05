from common.store import database


def claim_job(cursor, job_id, filename, owner):
    cursor.execute(
        """INSERT INTO ingestion.job(id, filename, owner_id, status)
           VALUES (%s, %s, %s, 'queued') ON CONFLICT DO NOTHING RETURNING id""",
        (job_id, filename, owner),
    )
    return cursor.fetchone() is not None


def delete_job(cursor, job_id, owner):
    cursor.execute(
        "DELETE FROM ingestion.job WHERE id=%s AND (owner_id=%s OR owner_id IS NULL)",
        (job_id, owner),
    )
    return cursor.rowcount > 0


def ftp_filename_claimed(filename):
    with database() as cursor:
        cursor.execute(
            "SELECT 1 FROM ingestion.job WHERE filename=%s AND owner_id IS NULL",
            (filename,),
        )
        return cursor.fetchone() is not None
