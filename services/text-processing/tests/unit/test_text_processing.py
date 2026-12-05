import json
import tempfile
import unittest
from pathlib import Path
from unittest.mock import patch

from src.application import simplification


class TextProcessingTests(unittest.TestCase):
    def test_model_tags_map_to_utf16_highlight_offsets(self):
        def write_result(command, *, prompt, output):
            self.assertEqual(command, "SIMPLIFICATION_COMMAND")
            self.assertIn("The cat sleeps.", prompt.read_text(encoding="utf-8"))
            result = {"text": "🐈 Cat sleeps.", "tags": {"nouns": ["cat"]}}
            output.write_text(json.dumps(result), encoding="utf-8")

        with tempfile.TemporaryDirectory() as directory:
            with (
                patch.object(simplification, "load_transcript", return_value="The cat sleeps."),
                patch.object(simplification, "run_model", side_effect=write_result),
            ):
                text, highlights = simplification.simplify("test-job", Path(directory))

        self.assertEqual(text, "🐈 Cat sleeps.")
        self.assertEqual(highlights, [{"start": 3, "end": 6, "kind": "nouns"}])
