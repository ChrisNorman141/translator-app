# Shared backend Python code

The `common` package is bundled into each backend image. It provides RabbitMQ transport, job storage helpers, structured logging, and the shared worker runner. Verify changes through the [backend test suites](../../tests/README.md).

The [messaging code](common/messaging.py) documents the publish and acknowledgement boundaries. The [worker runner](common/worker.py) documents the shared inference lock and the database checks that protect against redelivery and late results.
