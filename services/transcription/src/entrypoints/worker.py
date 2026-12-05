from common.messaging import consume
from common.worker import process
from src.application.transcription import transcribe
from src.infrastructure.repository import save_transcript


def handle(event):
    process(
        "transcription", event, ("queued", "transcribing"),
        transcribe, save_transcript, active_status="transcribing",
    )


if __name__ == "__main__":
    consume("transcription", handle)
