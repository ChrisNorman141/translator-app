import json
import tempfile
import unittest
from pathlib import Path
from unittest.mock import patch

from fastapi.testclient import TestClient

from src.entrypoints import api as gateway
from src.infrastructure import repository


class GatewayTests(unittest.TestCase):
    def test_list_passes_authenticated_account_to_query(self):
        token = "unit-test-token-for-alice"
        with patch.dict("os.environ", {"APP_TOKENS": json.dumps({"alice": token})}):
            with patch.object(repository, "database") as database:
                cursor = database.return_value.__enter__.return_value
                cursor.fetchall.return_value = []
                client = TestClient(gateway.app)
                rejected = client.get("/jobs")
                response = client.get("/jobs", headers={"Authorization": f"Bearer {token}"})

        self.assertEqual(rejected.status_code, 401)
        self.assertEqual(response.status_code, 200)
        self.assertEqual(response.json(), [])
        cursor.execute.assert_called_once()
        self.assertEqual(cursor.execute.call_args.args[1], ("alice",))

    def test_audio_stream_requires_a_visible_job(self):
        job_id = "48df7e77-0a58-4c48-a245-f175a840b645"
        url = f"/jobs/{job_id}/audio"
        token = "unit-test-token-for-alice"
        headers = {"Authorization": f"Bearer {token}"}
        wav = b"RIFF\x00\x00\x00\x00WAVE"
        with tempfile.TemporaryDirectory() as directory:
            audio = Path(directory)
            (audio / f"{job_id}.wav").write_bytes(wav)
            with (
                patch.dict("os.environ", {"APP_TOKENS": json.dumps({"alice": token})}),
                patch.object(gateway, "AUDIO", audio),
                patch.object(repository, "database") as database,
            ):
                cursor = database.return_value.__enter__.return_value
                cursor.fetchone.side_effect = [None, {"?column?": 1}]
                client = TestClient(gateway.app)
                self.assertEqual(client.get(url).status_code, 401)
                self.assertEqual(client.get(url, headers=headers).status_code, 404)
                response = client.get(url, headers=headers)

        self.assertEqual(response.status_code, 200)
        self.assertEqual(response.headers["content-type"], "audio/wav")
        self.assertEqual(response.headers["cache-control"], "no-store")
        self.assertEqual(response.content, wav)
        for query in cursor.execute.call_args_list:
            self.assertIn("owner_id IS NULL OR owner_id=%s", query.args[0])
            self.assertEqual(query.args[1], (job_id, "alice"))
