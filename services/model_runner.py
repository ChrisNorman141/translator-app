"""CLI used by existing TRANSCRIPTION_COMMAND and SIMPLIFICATION_COMMAND settings."""
import sys


if __name__ == "__main__":
    stage, source, destination = sys.argv[1:]
    if stage == "transcribe":
        from src.infrastructure.whisper import run_whisper

        run_whisper(source, destination)
    elif stage == "simplify":
        from src.infrastructure.llama import run_llama

        run_llama(source, destination)
    else:
        raise ValueError(f"Unknown model stage: {stage}")
