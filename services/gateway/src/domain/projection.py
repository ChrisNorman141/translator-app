from concurrent.futures import ThreadPoolExecutor

from common.operational_log import event as log_event
from common.store import database, log
from src.data_access.repository import recipients, update_projection
from src.adapters.push import notify


_delivery = ThreadPoolExecutor(max_workers=2)


def project(event):
    with database() as cursor:
        if not update_projection(cursor, event):
            return
        log(cursor, "gateway", f"Status projected: {event['status']}", event["job_id"])
        devices = recipients(cursor, event["job_id"]) if event["status"] == "complete" else []
    if devices:
        _delivery.submit(notify, devices)
    log_event("gateway", "status_projected", job_id=event["job_id"], status=event["status"])
