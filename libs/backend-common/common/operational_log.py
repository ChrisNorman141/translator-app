import json
import logging

logger = logging.getLogger("translator")
logger.setLevel(logging.INFO)
logger.addHandler(logging.StreamHandler())
logger.propagate = False


def event(service, name, *, level=logging.INFO, **fields):
    payload = {"service": service, "event": name, "severity": logging.getLevelName(level), **fields}
    logger.log(level, json.dumps(payload))
