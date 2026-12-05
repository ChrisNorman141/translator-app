import json
import tempfile
import unittest
from contextlib import contextmanager
from pathlib import Path
from unittest.mock import Mock, patch

from fastapi.testclient import TestClient

from gateway import api as gateway
from ingestion import api as ingestion, recordings
from text_processing import worker as text_processing
from transcription import worker as transcription


class GatewayTests(unittest.TestCase):
    def test_list_passes_authenticated_account_to_query(self):
        token = "unit-test-token-for-alice"
        with patch.dict("os.environ", {"APP_TOKENS": json.dumps({"alice": token})}):
            with patch.object(gateway, "database") as database:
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
                patch.object(gateway, "database") as database,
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


class TranscriptionTests(unittest.TestCase):
    def test_normalized_audio_is_passed_to_model_and_transcript_trimmed(self):
        def write_transcript(command, *, audio, output):
            self.assertEqual(command, "TRANSCRIPTION_COMMAND")
            self.assertEqual(audio.name, "pcm.wav")
            output.write_text("  The cat sleeps.\n", encoding="utf-8")

        with tempfile.TemporaryDirectory() as directory:
            with (
                patch.object(transcription.subprocess, "run") as ffmpeg,
                patch.object(transcription, "run_model", side_effect=write_transcript),
            ):
                transcript = transcription.transcribe("test-job", Path(directory))

        self.assertEqual(transcript, ("The cat sleeps.",))
        command = ffmpeg.call_args.args[0]
        self.assertEqual(command[0], "ffmpeg")
        self.assertEqual(command[command.index("-ar") + 1], "16000")
        self.assertEqual(command[command.index("-ac") + 1], "1")


class TextProcessingTests(unittest.TestCase):
    def test_model_tags_map_to_utf16_highlight_offsets(self):
        @contextmanager
        def transcript_database():
            cursor = Mock()
            cursor.fetchone.return_value = {"original_text": "The cat sleeps."}
            yield cursor

        def write_result(command, *, prompt, output):
            self.assertEqual(command, "SIMPLIFICATION_COMMAND")
            self.assertIn("The cat sleeps.", prompt.read_text(encoding="utf-8"))
            result = {"text": "🐈 Cat sleeps.", "tags": {"nouns": ["cat"]}}
            output.write_text(json.dumps(result), encoding="utf-8")

        with tempfile.TemporaryDirectory() as directory:
            with (
                patch.object(text_processing, "database", transcript_database),
                patch.object(text_processing, "run_model", side_effect=write_result),
            ):
                text, highlights = text_processing.simplify("test-job", Path(directory))

        self.assertEqual(text, "🐈 Cat sleeps.")
        self.assertEqual(highlights.adapted, [{"start": 3, "end": 6, "kind": "nouns"}])
