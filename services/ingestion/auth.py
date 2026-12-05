import os
import secrets

from fastapi import Header, HTTPException


def require_internal_key(x_internal_key: str = Header()):
    if not x_internal_key or not secrets.compare_digest(x_internal_key, os.environ["INGESTION_KEY"]):
        raise HTTPException(403, "Access denied")
