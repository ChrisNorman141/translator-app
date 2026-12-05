"""CLI used by existing TRANSCRIPTION_COMMAND and SIMPLIFICATION_COMMAND settings."""
import sys

from text_processing.worker import run_llama
from transcription.worker import run_whisper


if __name__ == "__main__":
    stage, source, destination = sys.argv[1:]
    {"transcribe": run_whisper, "simplify": run_llama}[stage](source, destination)
