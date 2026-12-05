import json
import sys
import wave
from pathlib import Path

TRANSCRIPT = "The cat sleeps quietly."
REWRITE = "The cat sleeps."
HIGHLIGHTS = [{"start": 4, "end": 7, "kind": "nouns"}]


def write_wav(path):
    with wave.open(str(path), "wb") as audio:
        audio.setparams((1, 2, 16000, 0, "NONE", "not compressed"))
        audio.writeframes(b"\x00\x00" * 1600)


if __name__ == "__main__":
    match sys.argv[1:]:
        case ["wav", path]:
            write_wav(path)
        case ["transcribe", source, output]:
            with wave.open(source) as audio:
                assert (audio.getnchannels(), audio.getframerate(), audio.getsampwidth()) == (1, 16000, 2)
                assert audio.getnframes() > 0
            Path(output).write_text(TRANSCRIPT, encoding="utf-8")
        case ["simplify", source, output]:
            assert Path(source).read_text(encoding="utf-8").endswith(TRANSCRIPT)
            Path(output).write_text(json.dumps({"text": REWRITE, "tags": {"nouns": ["cat"]}}), encoding="utf-8")
        case _:
            raise ValueError("Unknown fixture command")
