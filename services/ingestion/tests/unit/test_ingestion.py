import tempfile
import unittest
from pathlib import Path
from unittest.mock import patch

from fastapi.testclient import TestClient

from src.application import recordings
from src.entrypoints import api as ingestion


class IngestionTests(unittest.TestCase):
    def test_mutations_require_the_internal_key(self):
        client = TestClient(ingestion.app)
        upload_url = "/jobs?filename=sample.wav&owner=alice"
        delete_url = "/jobs/48df7e77-0a58-4c48-a245-f175a840b645?owner=alice"
        with patch.dict("os.environ", {"INGESTION_KEY": "test-ingestion-key"}):
            for send, url in ((client.post, upload_url), (client.delete, delete_url)):
                with self.subTest(url=url):
                    self.assertEqual(send(url).status_code, 422)
                    rejected = send(url, headers={"X-Internal-Key": "wrong-key"})
                    self.assertEqual(rejected.status_code, 403)

    def test_valid_wave_is_registered_and_queued(self):
        with tempfile.TemporaryDirectory() as directory:
            audio = Path(directory)
            staged = audio / "upload.wav"
            header = b"RIFF\x00\x00\x00\x00WAVE"
            staged.write_bytes(header)
            with (
                patch.object(recordings, "AUDIO", audio),
                patch.object(recordings, "database") as database,
                patch.object(recordings, "emit") as emit,
            ):
                cursor = database.return_value.__enter__.return_value
                cursor.fetchone.return_value = {"id": "registered"}
                job_id = recordings.register(staged, "sample.wav", "alice")

            self.assertEqual((audio / f"{job_id}.wav").read_bytes(), header)
            self.assertFalse(staged.exists())
            self.assertEqual(cursor.execute.call_args_list[0].args[1], (job_id, "sample.wav", "alice"))
            self.assertEqual([call.args[2] for call in emit.call_args_list], ["job.status", "audio.ready"])

    def test_invalid_header_is_rejected_before_registration(self):
        with tempfile.TemporaryDirectory() as directory:
            staged = Path(directory) / "upload.wav"
            staged.write_bytes(b"not a wave")
            with patch.object(recordings, "database") as database:
                with self.assertRaisesRegex(ValueError, "valid WAV"):
                    recordings.register(staged, "sample.wav", "alice")
                database.assert_not_called()
