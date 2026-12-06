from common.messaging import consume
from common.worker import process
from src.domain.transcription import transcribe
from src.data_access.repository import save_transcript


def handle(event):
    process(
        "transcription", event, ("queued", "transcribing"),
        transcribe, save_transcript, active_status="transcribing",
    )


if __name__ == "__main__":
    consume("transcription", handle)
