import unittest

from common.store import AUDIO
from fixtures import TRANSCRIPT, write_wav
from integration import query, seeded_job
from src.entrypoints.worker import handle


class TranscriptionIntegrationTests(unittest.TestCase):
    def test_worker_normalizes_audio_and_commits_handoff(self):
        with seeded_job("queued") as job_id:
            wav = AUDIO / f"{job_id}.wav"
            try:
                write_wav(wav)
                handle({"job_id": job_id})
                handle({"job_id": job_id})
                self.assertEqual(
                    query("SELECT original_text FROM transcription.transcript WHERE job_id = %s", (job_id,)),
                    [(TRANSCRIPT,)],
                )
                self.assertEqual(
                    query("SELECT status FROM ingestion.job WHERE id = %s", (job_id,)),
                    [("simplifying",)],
                )
                self.assertEqual(
                    query("SELECT routing_key FROM ingestion.outbox WHERE job_id = %s ORDER BY id", (job_id,)),
                    [("job.status",), ("job.status",), ("transcript.ready",)],
                )
            finally:
                wav.unlink(missing_ok=True)
