"""Best-effort native alerts. Never log channel URLs, credentials or job data."""
import json
import logging
import os
import re

import httpx

from src.data_access.repository import set_device

TITLE = "Audio Translator"
BODY = "A recording is ready to review."


def valid_endpoint(platform, endpoint):
    if platform == "wns":
        return bool(re.fullmatch(r"https://[a-zA-Z0-9.-]+[.]notify[.]windows[.]com/[^\s#]+", endpoint))
    return platform == "fcm" and bool(re.fullmatch(r"[A-Za-z0-9_:-]{20,2048}", endpoint))


def configured(platform):
    if platform == "wns":
        return bool(os.getenv("WNS_PACKAGE_SID") and os.getenv("WNS_CLIENT_SECRET"))
    return os.path.isfile(os.getenv("FCM_CREDENTIALS", ""))


def send_fcm(endpoint):
    from google.auth.transport.requests import Request
    from google.oauth2.service_account import Credentials

    credentials = Credentials.from_service_account_file(
        os.environ["FCM_CREDENTIALS"],
        scopes=["https://www.googleapis.com/auth/firebase.messaging"],
    )
    credentials.refresh(Request())
    response = httpx.post(
        f"https://fcm.googleapis.com/v1/projects/{credentials.project_id}/messages:send",
        headers={"Authorization": f"Bearer {credentials.token}"},
        json={"message": {"token": endpoint, "notification": {"title": TITLE, "body": BODY}}},
    )
    if response.status_code == 404 and any(
        item.get("errorCode") == "UNREGISTERED"
        for item in response.json().get("error", {}).get("details", [])
    ):
        return False
    response.raise_for_status()
    return True


def send_wns(endpoint):
    token = httpx.post("https://login.live.com/accesstoken.srf", data={
        "grant_type": "client_credentials", "scope": "notify.windows.com",
        "client_id": os.environ["WNS_PACKAGE_SID"],
        "client_secret": os.environ["WNS_CLIENT_SECRET"],
    })
    token.raise_for_status()
    response = httpx.post(endpoint, headers={
        "Authorization": "Bearer " + token.json()["access_token"],
        "Content-Type": "text/xml", "X-WNS-Type": "wns/toast",
    }, content=(
        '<toast><visual><binding template="ToastGeneric">'
        f'<text>{TITLE}</text><text>{BODY}</text></binding></visual></toast>'
    ))
    if response.status_code in (404, 410):
        return False
    response.raise_for_status()
    return True


def notify(devices):
    for device in devices:
        platform, endpoint = device["platform"], device["endpoint"]
        if device["owner_id"] not in json.loads(os.environ["APP_TOKENS"]):
            continue
        if not configured(platform) or not valid_endpoint(platform, endpoint):
            continue
        try:
            active = send_fcm(endpoint) if platform == "fcm" else send_wns(endpoint)
            if not active:
                set_device(device["owner_id"], platform, endpoint, False)
        except Exception:
            logging.warning("Completion notification failed for %s", platform)
