import subprocess
from pathlib import Path

from common.messaging import consume
from common.store import AUDIO, emit, status
from common.worker import process, run_model

MODELS = Path("/models")


def transcribe(job_id, directory):
    source = AUDIO / f"{job_id}.wav"
    pcm = directory / "pcm.wav"
    output = directory / "transcript.txt"
    subprocess.run(
        ["ffmpeg", "-nostdin", "-loglevel", "error", "-i", str(source),
         "-ar", "16000", "-ac", "1", "-c:a", "pcm_s16le", str(pcm)],
        check=True, timeout=120,
    )
    run_model("TRANSCRIPTION_COMMAND", audio=pcm, output=output)
    text = output.read_text(encoding="utf-8").strip()
    if not text:
        raise ValueError("No speech was transcribed")
    return (text,)


def save_transcript(cursor, job_id, text):
    cursor.execute("INSERT INTO transcription.transcript VALUES (%s, %s)", (job_id, text))
    status(cursor, job_id, "simplifying")
    emit(cursor, job_id, "transcript.ready")


def handle(event):
    process(
        "transcription", event, ("queued", "transcribing"),
        transcribe, save_transcript, active_status="transcribing",
    )


def run_whisper(audio, output):
    prefix = Path(output).with_suffix("")
    subprocess.run(
        [str(MODELS / "whisper-cli"), "-m", str(MODELS / "speech.bin"),
         "-l", "en", "-f", audio, "-otxt", "-of", str(prefix)],
        check=True,
    )


if __name__ == "__main__":
    consume("transcription", handle)
