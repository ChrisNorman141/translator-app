from common.store import database


def check_connection():
    with database() as cursor:
        cursor.execute("SELECT 1")


def list_jobs(owner):
    # Read status from the job even if broker delivery is delayed. The optional
    # collection revision shows how far the status consumer has caught up.
    with database() as cursor:
        cursor.execute(
            """SELECT j.id, j.filename, j.owner_id IS NULL AS shared,
                      j.status, c.revision, j.created_at, j.error
               FROM ingestion.job j LEFT JOIN gateway.collection_item c ON c.job_id=j.id
               WHERE j.owner_id IS NULL OR j.owner_id=%s ORDER BY j.created_at DESC""",
            (owner,),
        )
        return cursor.fetchall()


def get_result(job_id, owner):
    with database() as cursor:
        cursor.execute(
            """SELECT j.id, j.filename, j.owner_id IS NULL AS shared, j.status, j.error,
                      t.original_text, r.simplified_text, r.highlights
               FROM ingestion.job j
               LEFT JOIN transcription.transcript t ON t.job_id=j.id
               LEFT JOIN text_processing.result r ON r.job_id=j.id
               WHERE j.id=%s AND (j.owner_id IS NULL OR j.owner_id=%s)""",
            (job_id, owner),
        )
        return cursor.fetchone()


def can_access(job_id, owner):
    with database() as cursor:
        cursor.execute(
            "SELECT 1 FROM ingestion.job WHERE id=%s AND (owner_id IS NULL OR owner_id=%s)",
            (job_id, owner),
        )
        return cursor.fetchone() is not None


def update_projection(cursor, event):
    # Applying only a newer revision protects against repeats and out-of-order
    # events. Selecting through the job table also ignores deleted jobs.
    cursor.execute(
        """INSERT INTO gateway.collection_item(job_id, status, revision)
           SELECT id, %s, %s FROM ingestion.job WHERE id=%s
           ON CONFLICT (job_id) DO UPDATE SET status=excluded.status, revision=excluded.revision
           WHERE gateway.collection_item.revision < excluded.revision""",
        (event["status"], event["revision"], event["job_id"]),
    )
    return cursor.rowcount > 0


def set_device(owner, platform, endpoint, enabled):
    with database() as cursor:
        if enabled:
            cursor.execute(
                """INSERT INTO gateway.push_device (owner_id, platform, endpoint)
                   VALUES (%s, %s, %s) ON CONFLICT (endpoint) DO UPDATE
                   SET owner_id=excluded.owner_id, updated_at=now()""",
                (owner, platform, endpoint),
            )
        else:
            cursor.execute("DELETE FROM gateway.push_device WHERE owner_id=%s AND endpoint=%s",
                           (owner, endpoint))


def recipients(cursor, job_id):
    cursor.execute(
        """SELECT d.* FROM gateway.push_device d
           JOIN ingestion.job j ON j.owner_id=d.owner_id OR j.owner_id IS NULL
           WHERE j.id=%s AND j.status='complete'""",
        (job_id,),
    )
    return cursor.fetchall()
