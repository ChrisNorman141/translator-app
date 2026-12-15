import logging
import os
import tempfile
import threading
import time
import uuid
from pathlib import Path

from fastapi import Depends, FastAPI, HTTPException, Request, Response

from common.messaging import dispatch
from common.operational_log import event
from common.store import AUDIO
from src.domain import recordings
from src.entrypoints.auth import require_internal_key
from src.entrypoints.ftp import poll

app = FastAPI()


@app.post("/jobs", status_code=201, dependencies=[Depends(require_internal_key)])
async def upload(request: Request, filename: str, owner: str, upload_id: uuid.UUID | None = None):
    if Path(filename).name != filename or not filename.lower().endswith(".wav"):
        raise HTTPException(400, "Choose a WAV file")
    # Stage streamed bytes on the audio volume before registration. The
    # temporary directory also cleans up partial uploads on failure.
    with tempfile.TemporaryDirectory(dir=AUDIO) as directory:
        path = Path(directory) / "upload.wav"
        with path.open("wb") as output:
            async for chunk in request.stream():
                output.write(chunk)
        try:
            return {"id": recordings.register(path, filename, owner, upload_id)}
        except ValueError as error:
            raise HTTPException(400, str(error)) from error


@app.delete("/jobs/{job_id}", status_code=204, dependencies=[Depends(require_internal_key)])
def delete(job_id: uuid.UUID, owner: str):
    if not recordings.delete_recording(job_id, owner):
        raise HTTPException(404, "Recording not found")
    return Response(status_code=204)


def repeat(task, interval):
    while True:
        try:
            task()
        except Exception as error:
            event("ingestion", "task_retry", level=logging.WARNING, task=task.__name__, error=type(error).__name__)
        time.sleep(interval)


@app.on_event("startup")
def start():
    threading.Thread(target=repeat, args=(dispatch, 1), daemon=True).start()
    # FTP polling assumes the producer uses a final WAV name only once the
    # upload is complete, so operators must explicitly enable that contract.
    if os.getenv("FTP_HOST") and os.getenv("FTP_FINAL_WAV_READY") == "true":
        interval = float(os.getenv("FTP_POLL_SECONDS", "5"))
        threading.Thread(target=repeat, args=(poll, interval), daemon=True).start()
