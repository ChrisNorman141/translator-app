# Software requirements and traceability

The [product requirements](product-requirements-document.md) define MVP scope. These identifiers map that scope to the current software boundaries and planned verification. Acceptance evidence is recorded when the checks run.

| ID | Requirement | Verification |
| --- | --- | --- |
| SW-01 | Android and Windows users can submit WAV files to their private collection and access it using the same account. | App acceptance on both platforms and two-account access check. |
| SW-02 | The pipeline generates an English transcript and a plain-English rewrite with noun, adjective and adverb highlights. | Automated pipeline smoke plus a human review of known speech with real models. |
| SW-03 | The backend polls FTP, imports ready WAVs and deduplicates registered shared filenames. | Real FTP readiness, repeat poll and re-import checks. |
| SW-04 | The app shows persisted processing stages and completed results and recovers its view after reconnecting. | App walkthrough covering normal completion, failure and interrupted refresh. |
| SW-05 | Account ownership constrains private access and deletion. Authenticated accounts can access and delete shared items. | Two-account collection, detail, playback and deletion checks. |
| SW-06 | The target Nano displays the result within five minutes of a representative two-minute WAV being ready on FTP. | Target benchmark defined in the performance specification. |

See the [functional specification](../functional-and-performance/functional-specification.md), [performance specification](../functional-and-performance/performance-specification.md) and [verification plan](../verification-and-validation/verification-plan.md).
