import subprocess
from pathlib import Path

MODELS = Path("/models")


def run_whisper(audio, output):
    # whisper-cli appends .txt to its output prefix. Removing the suffix here
    # keeps its generated path aligned with the worker's output contract.
    prefix = Path(output).with_suffix("")
    subprocess.run(
        [str(MODELS / "whisper-cli"), "-m", str(MODELS / "speech.bin"),
         "-l", "en", "-f", audio, "-otxt", "-of", str(prefix)],
        check=True,
    )
