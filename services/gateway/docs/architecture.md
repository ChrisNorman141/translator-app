# Gateway API architecture

[Mermaid source](architecture.mmd)

The app refreshes the collection over HTTP. The list uses the job’s canonical status and the revision from the asynchronous projection. OpenAPI is available at `/openapi.json`. Routes include `GET /health`, `GET /jobs`, `GET /jobs/{id}`, `GET /jobs/{id}/audio`, `POST /jobs?filename=example.wav` with a raw WAV body, and `DELETE /jobs/{id}`. Missing, inaccessible, or unavailable audio returns 404.

See the [service README](../README.md) for configuration, Docker deployment and verification.
