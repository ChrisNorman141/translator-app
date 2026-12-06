from common.store import emit, status


def save_transcript(cursor, job_id, text):
    cursor.execute("INSERT INTO transcription.transcript VALUES (%s, %s)", (job_id, text))
    status(cursor, job_id, "simplifying")
    emit(cursor, job_id, "transcript.ready")
