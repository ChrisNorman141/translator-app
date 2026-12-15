import json
import os
import unittest

from fastapi.testclient import TestClient

from common.store import database
from src.data_access.repository import recipients, set_device
from src.domain.projection import project
from src.entrypoints.api import app
from integration import seeded_job


class GatewayIntegrationTests(unittest.TestCase):
    def test_private_and_shared_push_recipients(self):
        for owner in ("alice", "bob"):
            set_device(owner, "fcm", owner, True)
            self.addCleanup(set_device, owner, "fcm", owner, False)
        with seeded_job("complete", owner="alice") as private, seeded_job("complete", owner=None) as shared:
            with database() as cursor:
                self.assertEqual([d["owner_id"] for d in recipients(cursor, private)], ["alice"])
                self.assertEqual({d["owner_id"] for d in recipients(cursor, shared)}, {"alice", "bob"})

    def test_projection_ignores_stale_events_and_owner_controls_visibility(self):
        client = TestClient(app)
        tokens = json.loads(os.environ["APP_TOKENS"])
        headers = {"Authorization": f"Bearer {tokens['pipeline-test']}"}
        with seeded_job("complete") as visible, seeded_job("queued", owner="other-user") as private:
            project({"job_id": visible, "status": "complete", "revision": 10})
            project({"job_id": visible, "status": "queued", "revision": 9})
            response = client.get("/jobs", headers=headers)
            self.assertEqual(response.status_code, 200)
            self.assertEqual([(job["id"], job["revision"]) for job in response.json()], [(visible, 10)])
            self.assertEqual(client.get(f"/jobs/{private}", headers=headers).status_code, 404)
