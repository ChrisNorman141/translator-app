import tempfile
import unittest
from pathlib import Path
from unittest.mock import patch

from src.application import transcription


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
