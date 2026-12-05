from common.operational_log import event as log_event
from common.store import database, log
from src.infrastructure.repository import update_projection


def project(event):
    with database() as cursor:
        if not update_projection(cursor, event):
            return
        log(cursor, "gateway", f"Status projected: {event['status']}", event["job_id"])
    log_event("gateway", "status_projected", job_id=event["job_id"], status=event["status"])
