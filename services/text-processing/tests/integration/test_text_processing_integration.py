import unittest

from fixtures import HIGHLIGHTS, REWRITE, TRANSCRIPT
from integration import query, seeded_job
from src.entrypoints.worker import handle


class TextProcessingIntegrationTests(unittest.TestCase):
    def test_worker_persists_result_and_completes_job(self):
        with seeded_job("simplifying") as job_id:
            query("INSERT INTO transcription.transcript VALUES (%s, %s)", (job_id, TRANSCRIPT))
            handle({"job_id": job_id})
            self.assertEqual(
                query("SELECT simplified_text, highlights FROM text_processing.result WHERE job_id = %s", (job_id,)),
                [(REWRITE, HIGHLIGHTS)],
            )
            self.assertEqual(query("SELECT status FROM ingestion.job WHERE id = %s", (job_id,)), [("complete",)])
