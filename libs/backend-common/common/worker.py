import fcntl
import json
import logging
import os
import subprocess
import tempfile
from pathlib import Path

from common.operational_log import event as log_event
from common.store import AUDIO, database, log, status


def run_model(variable, **paths):
    command = json.loads(os.environ[variable])
    subprocess.run(
        [argument.format(**paths) for argument in command],
        check=True,
        timeout=int(os.getenv("MODEL_TIMEOUT_SECONDS", "300")),
        stdout=subprocess.DEVNULL,
    )


def process(namespace, event, allowed_statuses, operation, save, active_status=None):
    job_id = event["job_id"]
    # One hardware inference slot shared by both containers.
    with (AUDIO / "inference.lock").open("a") as lock:
        fcntl.flock(lock, fcntl.LOCK_EX)
        with database() as cursor:
            cursor.execute("SELECT status FROM ingestion.job WHERE id=%s FOR UPDATE", (job_id,))
            row = cursor.fetchone()
            if not row or row["status"] not in allowed_statuses:
                return
            if active_status is not None:
                status(cursor, job_id, active_status)
        try:
            with tempfile.TemporaryDirectory() as folder:
                result = operation(job_id, Path(folder))
        except Exception as error:
            with database() as cursor:
                cursor.execute("SELECT 1 FROM ingestion.job WHERE id=%s FOR UPDATE", (job_id,))
                if cursor.fetchone():
                    status(cursor, job_id, "failed", f"Processing failed in {namespace}")
                    log(cursor, namespace, type(error).__name__, job_id)
            log_event(namespace.replace("_", "-"), "stage_failed", level=logging.ERROR,
                      job_id=job_id, error=type(error).__name__)
            return
        with database() as cursor:
            cursor.execute("SELECT 1 FROM ingestion.job WHERE id=%s FOR UPDATE", (job_id,))
            if not cursor.fetchone():
                return
            save(cursor, job_id, *result)
            log(cursor, namespace, "Stage completed", job_id)
        log_event(namespace.replace("_", "-"), "stage_completed", job_id=job_id)
