import json
import os
import secrets
import threading
import uuid

import httpx
from fastapi import Depends, FastAPI, HTTPException, Request, Response
from fastapi.security import HTTPAuthorizationCredentials, HTTPBearer
from starlette.background import BackgroundTask
from starlette.responses import StreamingResponse

from common.messaging import consume
from common.store import AUDIO, database, log

app = FastAPI()
bearer = HTTPBearer(auto_error=False)


def account(credentials: HTTPAuthorizationCredentials | None = Depends(bearer)):
    if credentials:
        for name, token in json.loads(os.environ["APP_TOKENS"]).items():
            if secrets.compare_digest(credentials.credentials.encode(), token.encode()):
                return name
    raise HTTPException(401, "Invalid access token")


@app.get("/health")
def health():
    with database() as cursor:
        cursor.execute("SELECT 1")
    return {"status": "ok"}


@app.get("/jobs")
def jobs(owner: str = Depends(account)):
    with database() as cursor:
        cursor.execute(
            """SELECT j.id, j.filename, j.owner_id IS NULL AS shared,
                      j.status, c.revision, j.created_at, j.error
               FROM ingestion.job j LEFT JOIN gateway.collection_item c ON c.job_id=j.id
               WHERE j.owner_id IS NULL OR j.owner_id=%s ORDER BY j.created_at DESC""",
            (owner,),
        )
        return cursor.fetchall()


@app.get("/jobs/{job_id}")
def result(job_id: uuid.UUID, owner: str = Depends(account)):
    with database() as cursor:
        cursor.execute(
            """SELECT j.id, j.filename, j.owner_id IS NULL AS shared, j.status, j.error,
                      t.original_text, r.simplified_text, r.highlights
               FROM ingestion.job j
               LEFT JOIN transcription.transcript t ON t.job_id=j.id
               LEFT JOIN text_processing.result r ON r.job_id=j.id
               WHERE j.id=%s AND (j.owner_id IS NULL OR j.owner_id=%s)""",
            (str(job_id), owner),
        )
        row = cursor.fetchone()
        if row is None:
            raise HTTPException(404, "Recording not found")
        return row


@app.get("/jobs/{job_id}/audio", response_class=StreamingResponse)
def audio(job_id: uuid.UUID, owner: str = Depends(account)):
    with database() as cursor:
        cursor.execute(
            "SELECT 1 FROM ingestion.job WHERE id=%s AND (owner_id IS NULL OR owner_id=%s)",
            (str(job_id), owner),
        )
        if cursor.fetchone() is None:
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


async def forward(method, path, query, body=None):
    try:
        async with httpx.AsyncClient(timeout=120) as client:
            response = await client.request(
                method, "http://ingestion:8001" + path, params=query, content=body,
                headers={"X-Internal-Key": os.environ["INGESTION_KEY"]},
            )
    except httpx.RequestError as error:
        raise HTTPException(503, "Ingestion is unavailable") from error
    return Response(response.content, status_code=response.status_code, media_type="application/json")


@app.post("/jobs")
async def upload(request: Request, filename: str, owner: str = Depends(account)):
    return await forward("POST", "/jobs", {"filename": filename, "owner": owner}, request.stream())


@app.delete("/jobs/{job_id}")
async def delete(job_id: uuid.UUID, owner: str = Depends(account)):
    return await forward("DELETE", f"/jobs/{job_id}", {"owner": owner})


def project(event):
    with database() as cursor:
        cursor.execute(
            """INSERT INTO gateway.collection_item(job_id, status, revision)
               SELECT id, %s, %s FROM ingestion.job WHERE id=%s
               ON CONFLICT (job_id) DO UPDATE SET status=excluded.status, revision=excluded.revision
               WHERE gateway.collection_item.revision < excluded.revision""",
            (event["status"], event["revision"], event["job_id"]),
        )
        if cursor.rowcount:
            log(cursor, "gateway", f"Status projected: {event['status']}", event["job_id"])


@app.on_event("startup")
def start():
    tokens = json.loads(os.environ["APP_TOKENS"])
    if not tokens or any(not isinstance(token, str) or len(token) < 24 for token in tokens.values()):
        raise ValueError("Configure a distinct access token of at least 24 characters for each account")
    if len(set(tokens.values())) != len(tokens):
        raise ValueError("Access tokens must be distinct")
    threading.Thread(target=consume, args=("gateway", project), daemon=True).start()
