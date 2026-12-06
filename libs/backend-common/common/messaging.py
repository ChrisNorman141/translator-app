import json
import logging
import os
import time

import pika

from common.operational_log import event
from common.store import database

ROUTES = {
    "transcription": "audio.ready",
    "text_processing": "transcript.ready",
    "gateway": "job.status",
}


def connect():
    params = pika.URLParameters(os.environ["RABBITMQ_URL"])
    params.heartbeat = 0
    params.blocked_connection_timeout = 10
    connection = pika.BlockingConnection(params)
    channel = connection.channel()
    channel.exchange_declare("translator", "direct", durable=True)
    for queue, key in ROUTES.items():
        channel.queue_declare(queue, durable=True)
        channel.queue_bind(queue, "translator", key)
    return connection, channel


def dispatch():
    connection, channel = connect()
    try:
        # Clear a row only after the broker confirms publication. A later
        # database rollback can cause a repeat delivery, so consumers check state.
        channel.confirm_delivery()
        with database() as cursor:
            cursor.execute("SELECT * FROM ingestion.outbox ORDER BY id LIMIT 25 FOR UPDATE")
            for item in cursor.fetchall():
                body = dict(item["args"], job_id=str(item["job_id"]), revision=item["id"])
                channel.basic_publish(
                    "translator", item["routing_key"], json.dumps(body),
                    pika.BasicProperties(delivery_mode=2), mandatory=True,
                )
                cursor.execute("DELETE FROM ingestion.outbox WHERE id=%s", (item["id"],))
    finally:
        connection.close()


def consume(queue, handler):
    while True:
        connection = None
        try:
            connection, channel = connect()
            while True:
                delivery, _, body = channel.basic_get(queue, auto_ack=False)
                if delivery is None:
                    connection.sleep(1)
                    continue
                # Acknowledge after the handler commits. Closing a connection
                # on failure leaves the delivery available for another attempt.
                handler(json.loads(body))
                channel.basic_ack(delivery.delivery_tag)
        except Exception as error:
            event(queue.replace("_", "-"), "consumer_retry", level=logging.WARNING, error=type(error).__name__)
            time.sleep(2)
        finally:
            if connection is not None and connection.is_open:
                connection.close()
