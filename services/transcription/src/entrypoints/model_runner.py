"""Run the transcription model from a configured worker command."""
import sys

from src.adapters.whisper import run_whisper


if __name__ == "__main__":
    stage, source, destination = sys.argv[1:]
    if stage != "transcribe":
        raise ValueError(f"Unknown transcription model stage: {stage}")
    run_whisper(source, destination)
