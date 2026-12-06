# Private WAV walkthrough

Follow a representative English speech WAV from submission to retrieval. This is an illustrative walkthrough of the checks in the [real-model smoke script](../smoke-backend.ps1).

1. **Start at the gateway.** A health request checks database connectivity. An authenticated upload submits the WAV and receives a job UUID when ingestion registers it. Use that UUID to follow the same recording through the rest of the walkthrough.
2. **Follow the handoffs.** Ingestion registers the private job and queues the first event in the outbox. Transcription produces the original text and triggers text processing. Text processing produces the plain-English rewrite and highlight spans. The collection revision reflects the gateway's handling of status events. Use the [topology](../../infra/rabbitmq/docs/topology.mmd) and [job state diagram](../../docs/system/job-state.mmd) to trace the handoffs and transitions.
3. **Retrieve the result.** The script polls detail and collection endpoints until both report completion and the collection has a revision. It checks that the upload is private, the filename matches, both text fields are populated and any highlight spans have valid bounds and kinds. The app presents the stored result through its own collection and detail views.
4. **Remove the test recording.** The script requests deletion and verifies the UUID disappears from the collection.

The [automated smoke suite](../README.md) uses deterministic model commands to check pipeline wiring. The [real-model run](../README.md#smoke-test-with-real-models) exercises inference and checks the structure of the returned result. Assessment of transcript and rewrite quality, expected highlights, app behavior and FTP import belongs to the [target acceptance checks](../../docs/system/system-architecture.md#server-acceptance-evidence).
