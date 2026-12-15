# Backend image build

The shared Dockerfile builds the Gateway, Ingestion, Transcription, and Text Processing images. Each service's Compose definition selects its source through the `SERVICE` build argument. The image also installs the shared Python dependencies and bundles the backend library. The database and broker own runtime data, and model files are mounted by the worker definitions.

Run `docker compose build <service>` from the repository root to build a service. Use the [backend test runner](../../tests/README.md) to verify the images and pipeline.

The VS Code Start override installs debugpy using INSTALL_DEBUGPY=1 and publishes loopback ports 5678 through 5681. Only use this override for local development. Stop the containers with `docker compose down` after debugging. Normal builds omit debugpy.

The runtime requires no cloud messaging libraries. Build the images before moving to a disconnected LAN.
