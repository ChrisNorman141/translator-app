# Security design

Treat the client, FTP producer and backend host as separate trust boundaries. Remote clients use trusted TLS and a provisioned bearer token. The gateway maps the token to an account and checks visibility for reads, playback and deletion. Shared FTP results can be viewed and deleted by any authenticated account. Internal mutation calls use a separate key.

| Threat | Control and verification |
| --- | --- |
| Cross-account reads or deletion | Verify collection filtering and direct detail, playback and deletion requests with two accounts. |
| Credential exposure | Keep tokens, database passwords and TLS keys in deployment configuration. Verify remote TLS and limit broker and database access to the backend. |
| Partial or unsuitable input | Require the FTP producer's final-name convention, validate WAV headers and exercise decode failure. |
| Excess database access | Use service-scoped roles and verify migration and service integration checks. |
| Shared content removal | Confirm the intended shared deletion policy and test the re-import behaviour with the source file still present. |

Review the FTP transport and network placement before enabling production imports. Confirm permitted access to recordings and deployment secrets with the operator.

See the [system boundaries](system-architecture.md#external-interfaces-and-ownership), [gateway configuration](../../services/gateway/README.md) and [recovery runbook](../operations-and-support/operations-runbook.md).
