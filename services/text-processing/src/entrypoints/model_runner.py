"""Run the text-processing model from a configured worker command."""
import sys

from src.adapters.llama import run_llama


if __name__ == "__main__":
    stage, source, destination = sys.argv[1:]
    if stage != "simplify":
        raise ValueError(f"Unknown text-processing model stage: {stage}")
    run_llama(source, destination)
