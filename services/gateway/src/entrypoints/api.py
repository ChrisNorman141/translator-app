import threading
import uuid
from typing import Literal

from fastapi import Depends, FastAPI, HTTPException, Request
from pydantic import BaseModel, Field
from starlette.background import BackgroundTask
from starlette.responses import StreamingResponse

from common.messaging import consume
from common.store import AUDIO
from src.adapters import push
from src.domain.projection import project
from src.entrypoints.auth import account, configured_tokens
from src.data_access import repository
from src.adapters.ingestion_client import forward

app = FastAPI()


class Device(BaseModel):
    platform: Literal["fcm", "wns"]
    endpoint: str = Field(min_length=1, max_length=2048)
    enabled: bool


@app.put("/device")
def register(device: Device, owner: str = Depends(account)):
    if not push.valid_endpoint(device.platform, device.endpoint):
        raise HTTPException(400, "Invalid notification address")
    if device.enabled and not push.configured(device.platform):
        raise HTTPException(503, "Push credentials are not configured on this server.")
    repository.set_device(owner, device.platform, device.endpoint, device.enabled)
    return {"enabled": device.enabled}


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
async def upload(request: Request, filename: str, owner: str = Depends(account)):
    # Use the authenticated owner and forward the stream to ingestion, which
    # owns registration and WAV storage.
    return await forward("POST", "/jobs", {"filename": filename, "owner": owner}, request.stream())


@app.delete("/jobs/{job_id}")
async def delete(job_id: uuid.UUID, owner: str = Depends(account)):
    return await forward("DELETE", f"/jobs/{job_id}", {"owner": owner})


@app.on_event("startup")
def start():
    configured_tokens()
    threading.Thread(target=consume, args=("gateway", project), daemon=True).start()
