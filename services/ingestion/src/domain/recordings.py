import shutil
import uuid

from common.operational_log import event
from common.store import AUDIO, database, emit, log
from src.data_access import repository


def check_wav(path):
    with path.open("rb") as audio:
        header = audio.read(12)
    if len(header) != 12 or header[:4] not in (b"RIFF", b"RF64") or header[8:] != b"WAVE":
        raise ValueError("Choose a valid WAV file")


def register(path, filename, owner, upload_id=None):
    check_wav(path)
    # Scope retry IDs to the authenticated uploader. Legacy and FTP jobs keep random IDs.
    job_id = str(uuid.uuid5(uuid.NAMESPACE_URL, f"audio:{owner}:{upload_id}") if upload_id else uuid.uuid4())
    moved = False
    target = AUDIO / f"{job_id}.wav"
    try:
        with database() as cursor:
            if not repository.claim_job(cursor, job_id, filename, owner):
                return job_id if upload_id else None
            # Store under the job ID before publishing readiness so a worker
            # can resolve the file without trusting the original filename.
            shutil.move(path, target)
            moved = True
            log(cursor, "ingestion", "WAV stored", job_id)
            emit(cursor, job_id, "job.status", status="queued")
            emit(cursor, job_id, "audio.ready")
    except Exception:
        # Database rollback cannot undo the move on the shared audio volume.
        if moved:
            target.unlink(missing_ok=True)
        raise
    event("ingestion", "recording_registered", job_id=job_id)
    return job_id


def delete_recording(job_id, owner):
    # Commit the authorized database deletion first. Workers use that row to
    # decide whether a result can still be saved.
    with database() as cursor:
        if not repository.delete_job(cursor, str(job_id), owner):
            return False
    (AUDIO / f"{job_id}.wav").unlink(missing_ok=True)
    event("ingestion", "recording_deleted", job_id=str(job_id))
    return True
