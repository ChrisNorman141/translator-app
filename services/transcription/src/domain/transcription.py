import subprocess

from common.store import AUDIO
from common.worker import run_model


def transcribe(job_id, directory):
    source = AUDIO / f"{job_id}.wav"
    pcm = directory / "pcm.wav"
    output = directory / "transcript.txt"
    # Normalize the upload to the model's mono 16 kHz PCM input without
    # changing the original recording available for playback.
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
