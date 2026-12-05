from common.messaging import consume
from common.worker import process
from src.application.simplification import simplify
from src.infrastructure.repository import save_result


def handle(event):
    process("text_processing", event, ("simplifying",), simplify, save_result)


if __name__ == "__main__":
    consume("text_processing", handle)
