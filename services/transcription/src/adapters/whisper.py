import subprocess
from pathlib import Path

MODELS = Path("/models")


def run_whisper(audio, output):
    prefix = Path(output).with_suffix("")
    subprocess.run(
        [str(MODELS / "whisper-cli"), "-m", str(MODELS / "speech.bin"),
         "-l", "en", "-f", audio, "-otxt", "-of", str(prefix)],
        check=True,
    )
