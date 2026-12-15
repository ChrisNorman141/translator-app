import json
import os
import unittest
from unittest.mock import patch

from fastapi.testclient import TestClient

from src.domain.projection import project
from src.entrypoints.api import app
from integration import seeded_job


class GatewayIntegrationTests(unittest.TestCase):
    def test_projection_ignores_stale_events_and_owner_controls_visibility(self):
        client = TestClient(app)
        tokens = json.loads(os.environ["APP_TOKENS"])
        headers = {"Authorization": f"Bearer {tokens['pipeline-test']}"}
        with seeded_job("complete") as visible, seeded_job("queued", owner="other-user") as private:
            with patch("src.domain.projection.publish") as publish:
                project({"job_id": visible, "status": "complete", "revision": 10})
                project({"job_id": visible, "status": "queued", "revision": 9})
                publish.assert_called_once_with("pipeline-test")
            response = client.get("/jobs", headers=headers)
            self.assertEqual(response.status_code, 200)
            self.assertEqual([(job["id"], job["revision"]) for job in response.json()], [(visible, 10)])
            self.assertEqual(client.get(f"/jobs/{private}", headers=headers).status_code, 404)
