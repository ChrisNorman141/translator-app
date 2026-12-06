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
    # The worker selects an argument vector from configuration so tests can
    # substitute a deterministic model command using the same file interface.
    command = json.loads(os.environ[variable])
    subprocess.run(
        [argument.format(**paths) for argument in command],
        check=True,
        timeout=int(os.getenv("MODEL_TIMEOUT_SECONDS", "300")),
        stdout=subprocess.DEVNULL,
    )


def process(namespace, event, allowed_statuses, operation, save, active_status=None):
    job_id = event["job_id"]
    # Both containers share one inference slot on the Nano. Keep the lock
    # through the status check, model run, and result commit to serialize claims.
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
            # Release the database row lock during inference so authorized
            # deletion can proceed while the model is running.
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
            # Deletion can commit while inference runs. Recheck under lock so
            # a late result cannot recreate output for a removed job.
            cursor.execute("SELECT 1 FROM ingestion.job WHERE id=%s FOR UPDATE", (job_id,))
            if not cursor.fetchone():
                return
            save(cursor, job_id, *result)
            log(cursor, namespace, "Stage completed", job_id)
        log_event(namespace.replace("_", "-"), "stage_completed", job_id=job_id)
