from common.operational_log import event as log_event
from common.store import database, log
from src.data_access.repository import job_owner, update_projection
from src.adapters.events import publish


def project(event):
    with database() as cursor:
        if not update_projection(cursor, event):
            return
        log(cursor, "gateway", f"Status projected: {event['status']}", event["job_id"])
        job = job_owner(cursor, event["job_id"])
    if job is not None:
        publish(job["owner_id"])
    log_event("gateway", "status_projected", job_id=event["job_id"], status=event["status"])
