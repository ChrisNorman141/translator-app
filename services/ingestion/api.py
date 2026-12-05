import ftplib
import os
import shutil
import tempfile
import threading
import time
import uuid
from pathlib import Path

from fastapi import FastAPI, Header, HTTPException, Request, Response

from common.messaging import dispatch
from common.store import AUDIO, database, emit, log

app = FastAPI()


def internal_only(key):
    import secrets

    if not key or not secrets.compare_digest(key, os.environ["INGESTION_KEY"]):
        raise HTTPException(403, "Access denied")


def check_wav(path):
    with path.open("rb") as audio:
        header = audio.read(12)
    if len(header) != 12 or header[:4] not in (b"RIFF", b"RF64") or header[8:] != b"WAVE":
        raise ValueError("Choose a valid WAV file")


def register(path, filename, owner):
    check_wav(path)
    job_id = str(uuid.uuid4())
    target = AUDIO / f"{job_id}.wav"
    try:
        with database() as cursor:
            cursor.execute(
                """INSERT INTO ingestion.job(id, filename, owner_id, status)
                   VALUES (%s, %s, %s, 'queued') ON CONFLICT DO NOTHING RETURNING id""",
                (job_id, filename, owner),
            )
            if cursor.fetchone() is None:
                return None
            shutil.move(path, target)
            log(cursor, "ingestion", "WAV stored", job_id)
            emit(cursor, job_id, "job.status", status="queued")
            emit(cursor, job_id, "audio.ready")
    except Exception:
        target.unlink(missing_ok=True)
        raise
    return job_id


@app.post("/jobs", status_code=201)
async def upload(request: Request, filename: str, owner: str, x_internal_key: str = Header()):
    internal_only(x_internal_key)
    if Path(filename).name != filename or not filename.lower().endswith(".wav"):
        raise HTTPException(400, "Choose a WAV file")
    with tempfile.TemporaryDirectory(dir=AUDIO) as directory:
        path = Path(directory) / "upload.wav"
        with path.open("wb") as output:
            async for chunk in request.stream():
                output.write(chunk)
        try:
            return {"id": register(path, filename, owner)}
        except ValueError as error:
            raise HTTPException(400, str(error)) from error


@app.delete("/jobs/{job_id}", status_code=204)
def delete(job_id: uuid.UUID, owner: str, x_internal_key: str = Header()):
    internal_only(x_internal_key)
    with database() as cursor:
        cursor.execute(
            "DELETE FROM ingestion.job WHERE id=%s AND (owner_id=%s OR owner_id IS NULL)",
            (str(job_id), owner),
        )
        if not cursor.rowcount:
            raise HTTPException(404, "Recording not found")
    (AUDIO / f"{job_id}.wav").unlink(missing_ok=True)
    return Response(status_code=204)


def poll():
    with ftplib.FTP(timeout=15, encoding="utf-8") as ftp:
        ftp.connect(os.environ["FTP_HOST"], int(os.getenv("FTP_PORT", "21")))
        ftp.login(os.getenv("FTP_USER", "anonymous"), os.getenv("FTP_PASSWORD", ""))
        ftp.cwd(os.getenv("FTP_DIRECTORY", "/"))
        for entry in ftp.nlst():
            filename = entry.rsplit("/", 1)[-1]
            if not filename.lower().endswith(".wav") or "\n" in entry or "\r" in entry:
                continue
            with database() as cursor:
                cursor.execute("SELECT 1 FROM ingestion.job WHERE filename=%s AND owner_id IS NULL", (filename,))
                if cursor.fetchone():
                    continue
            try:
                with tempfile.TemporaryDirectory(dir=AUDIO) as directory:
                    path = Path(directory) / "download.wav"
                    with path.open("wb") as output:
                        ftp.retrbinary(f"RETR {entry}", output.write)
                    register(path, filename, None)
            except (ftplib.error_perm, ValueError) as error:
                with database() as cursor:
                    log(cursor, "ingestion", f"FTP WAV skipped: {type(error).__name__}")


def repeat(task, interval):
    while True:
        try:
            task()
        except Exception as error:
            print(f"{task.__name__}: {type(error).__name__}", flush=True)
        time.sleep(interval)


@app.on_event("startup")
def start():
    threading.Thread(target=repeat, args=(dispatch, 1), daemon=True).start()
    if os.getenv("FTP_HOST") and os.getenv("FTP_FINAL_WAV_READY") == "true":
        interval = float(os.getenv("FTP_POLL_SECONDS", "5"))
        threading.Thread(target=repeat, args=(poll, interval), daemon=True).start()
