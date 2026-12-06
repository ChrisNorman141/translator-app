import subprocess
from pathlib import Path

MODELS = Path("/models")


def run_llama(prompt, output):
    output = Path(output)
    # Constrain stdout to the JSON shape the worker parses and keep interactive
    # output and prompt echo out of the result file.
    with output.open("w", encoding="utf-8") as result:
        subprocess.run(
            [str(MODELS / "llama-cli"), "-m", str(MODELS / "language.gguf"),
             "-f", prompt, "-n", "1536", "-c", "4096", "--no-display-prompt",
             "--simple-io", "--no-conversation",
             "--grammar-file", str(Path(__file__).with_name("result.gbnf"))],
            check=True, stdout=result,
        )
    # Some llama-cli versions append a console marker after the generated JSON.
    text = output.read_text(encoding="utf-8").rstrip()
    if text.endswith(" [end of text]"):
        output.write_text(text.removesuffix(" [end of text]"), encoding="utf-8")
