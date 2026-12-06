import json
import os
import secrets

from fastapi import Depends, HTTPException
from fastapi.security import HTTPAuthorizationCredentials, HTTPBearer

bearer = HTTPBearer(auto_error=False)


def account(credentials: HTTPAuthorizationCredentials | None = Depends(bearer)):
    if credentials:
        # Return the configured account name for visibility checks. The
        # bearer token itself stays outside job records.
        for name, token in json.loads(os.environ["APP_TOKENS"]).items():
            if secrets.compare_digest(credentials.credentials.encode(), token.encode()):
                return name
    raise HTTPException(401, "Invalid access token")


def configured_tokens():
    tokens = json.loads(os.environ["APP_TOKENS"])
    if not tokens or any(not isinstance(token, str) or len(token) < 24 for token in tokens.values()):
        raise ValueError("Configure a distinct access token of at least 24 characters for each account")
    if len(set(tokens.values())) != len(tokens):
        raise ValueError("Access tokens must be distinct")
