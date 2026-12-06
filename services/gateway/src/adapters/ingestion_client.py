import os

import httpx
from fastapi import HTTPException, Response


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
