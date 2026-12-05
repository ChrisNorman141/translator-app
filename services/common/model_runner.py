# Adapters for locally provisioned CPU-compatible whisper.cpp and llama.cpp builds.
import subprocess
import sys
from pathlib import Path

MODELS = Path("/models")


def transcribe(audio, output):
    prefix = Path(output).with_suffix("")
    subprocess.run(
        [str(MODELS / "whisper-cli"), "-m", str(MODELS / "speech.bin"),
         "-l", "en", "-f", audio, "-otxt", "-of", str(prefix)],
        check=True,
    )


def simplify(prompt, output):
    output = Path(output)
    with output.open("w", encoding="utf-8") as result:
        subprocess.run(
            [str(MODELS / "llama-cli"), "-m", str(MODELS / "language.gguf"),
             "-f", prompt, "-n", "1536", "-c", "4096", "--no-display-prompt",
             "--simple-io", "--no-conversation",
             "--grammar-file", "/app/result.gbnf"],
            check=True, stdout=result,
        )
    # Some llama-cli versions append a console marker after the generated JSON.
    text = output.read_text(encoding="utf-8").rstrip()
    if text.endswith(" [end of text]"):
        output.write_text(text.removesuffix(" [end of text]"), encoding="utf-8")


if __name__ == "__main__":
    stage, source, destination = sys.argv[1:]
    {"transcribe": transcribe, "simplify": simplify}[stage](source, destination)
