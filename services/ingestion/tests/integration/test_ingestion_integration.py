import os
import tempfile
import unittest
from pathlib import Path

from fastapi.testclient import TestClient

from common.store import AUDIO
from fixtures import write_wav
from src.entrypoints.api import app
from integration import query


class IngestionIntegrationTests(unittest.TestCase):
    def test_upload_commits_wav_and_outbox_then_delete_cascades(self):
        client = TestClient(app)
        headers = {"X-Internal-Key": os.environ["INGESTION_KEY"]}
        with tempfile.TemporaryDirectory() as directory:
            wav = Path(directory) / "sample.wav"
            write_wav(wav)
            body = wav.read_bytes()
        url = "/jobs?filename=sample.wav&owner=alice&upload_id=995016e2-26c9-4048-ab1f-b30464e3d19a"
        response = client.post(url, headers=headers, content=body)
        self.assertEqual(response.status_code, 201)
        job_id = response.json()["id"]
        stored = AUDIO / f"{job_id}.wav"
        try:
            self.assertEqual(client.post(url, headers=headers, content=body).json()["id"], job_id)
            self.assertEqual(stored.read_bytes(), body)
            self.assertEqual(
                query("SELECT routing_key FROM ingestion.outbox WHERE job_id = %s ORDER BY id", (job_id,)),
                [("job.status",), ("audio.ready",)],
            )
            self.assertEqual(client.delete(f"/jobs/{job_id}?owner=bob", headers=headers).status_code, 404)
            self.assertEqual(client.delete(f"/jobs/{job_id}?owner=alice", headers=headers).status_code, 204)
            self.assertFalse(stored.exists())
            self.assertEqual(query("SELECT id FROM ingestion.outbox WHERE job_id = %s", (job_id,)), [])
        finally:
            query("DELETE FROM ingestion.job WHERE id = %s", (job_id,))
            stored.unlink(missing_ok=True)
