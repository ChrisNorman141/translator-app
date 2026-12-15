import json
import unittest
from unittest.mock import patch

from fastapi.testclient import TestClient

from src.adapters import push
from src.domain import projection
from src.entrypoints.api import app

TOKEN = "a-long-test-token-for-alice"
CHANNEL = "https://db5.notify.windows.com/?token=test"


@patch.dict("os.environ", {"APP_TOKENS": json.dumps({"alice": TOKEN})})
class PushTests(unittest.TestCase):
    def test_registration_requires_account_and_rejects_non_wns_hosts(self):
        client = TestClient(app)
        body = {"platform": "wns", "endpoint": CHANNEL, "enabled": False}
        self.assertEqual(client.put("/device", json=body).status_code, 401)
        client.headers["Authorization"] = "Bearer " + TOKEN
        with patch("src.data_access.repository.set_device") as save:
            self.assertEqual(client.put("/device", json=body).status_code, 200)
            save.assert_called_once_with("alice", "wns", CHANNEL, False)
            body["endpoint"] = "https://db5.notify.windows.com.example.com/"
            self.assertEqual(client.put("/device", json=body).status_code, 400)

    def test_send_only_after_new_completion(self):
        with patch.object(projection, "database"), patch.object(projection, "log"), \
             patch.object(projection, "update_projection", side_effect=[True, True, False]), \
             patch.object(projection, "recipients", return_value=["device"]) as recipients, \
             patch.object(projection._delivery, "submit") as submit:
            for status in ["queued", "complete", "complete"]:
                projection.project({"job_id": "sample", "status": status})
            recipients.assert_called_once()
            submit.assert_called_once_with(push.notify, ["device"])

    def test_expired_channels_removed_and_revoked_accounts_skipped(self):
        with patch.object(push, "configured", return_value=True), \
             patch.object(push, "send_wns", return_value=False) as send, \
             patch.object(push, "set_device") as remove:
            push.notify([{"owner_id": name, "platform": "wns", "endpoint": CHANNEL}
                         for name in ("alice", "revoked")])
            send.assert_called_once_with(CHANNEL)
            remove.assert_called_once_with("alice", "wns", CHANNEL, False)
