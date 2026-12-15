import threading
import uuid

from fastapi import Depends, FastAPI, HTTPException, Request
from starlette.background import BackgroundTask
from starlette.responses import StreamingResponse

from common.messaging import consume
from common.store import AUDIO
from src.adapters import events
from src.domain.projection import project
from src.entrypoints.auth import account, configured_tokens
from src.data_access import repository
from src.adapters.ingestion_client import forward

app = FastAPI()


@app.get("/events")
async def changes(owner: str = Depends(account)):
    return StreamingResponse(events.stream(owner), media_type="text/event-stream",
                             headers={"Cache-Control": "no-store", "X-Accel-Buffering": "no"})


@app.get("/health")
def health():
    repository.check_connection()
    return {"status": "ok"}


@app.get("/jobs")
def jobs(owner: str = Depends(account)):
    return repository.list_jobs(owner)


@app.get("/jobs/{job_id}")
def result(job_id: uuid.UUID, owner: str = Depends(account)):
    row = repository.get_result(str(job_id), owner)
    if row is None:
        raise HTTPException(404, "Recording not found")
    return row


@app.get("/jobs/{job_id}/audio", response_class=StreamingResponse)
def audio(job_id: uuid.UUID, owner: str = Depends(account)):
    # Apply the same account visibility rule as the detail endpoint before
    # opening a recording from the read-only audio mount.
    if not repository.can_access(str(job_id), owner):
        raise HTTPException(404, "Recording not found")

    try:
        recording = (AUDIO / f"{job_id}.wav").open("rb")
    except FileNotFoundError as error:
        raise HTTPException(404, "Recording audio is unavailable") from error

    return StreamingResponse(
        iter(lambda: recording.read(64 * 1024), b""),
        media_type="audio/wav",
        headers={"Cache-Control": "no-store"},
        background=BackgroundTask(recording.close),
    )


@app.post("/jobs")
async def upload(request: Request, filename: str, upload_id: uuid.UUID | None = None, owner: str = Depends(account)):
    # Use the authenticated owner and forward the stream to ingestion, which
    # owns registration and WAV storage.
    query = {"filename": filename, "owner": owner}
    if upload_id:
        query["upload_id"] = str(upload_id)
    return await forward("POST", "/jobs", query, request.stream())


@app.delete("/jobs/{job_id}")
async def delete(job_id: uuid.UUID, owner: str = Depends(account)):
    return await forward("DELETE", f"/jobs/{job_id}", {"owner": owner})


@app.on_event("startup")
def start():
    configured_tokens()
    threading.Thread(target=consume, args=("gateway", project), daemon=True).start()
