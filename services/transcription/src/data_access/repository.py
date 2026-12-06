from common.store import emit, status


def save_transcript(cursor, job_id, text):
    # Enqueue the handoff in the same transaction as the transcript so
    # text processing can read the result when it receives the event.
    cursor.execute("INSERT INTO transcription.transcript VALUES (%s, %s)", (job_id, text))
    status(cursor, job_id, "simplifying")
    emit(cursor, job_id, "transcript.ready")
