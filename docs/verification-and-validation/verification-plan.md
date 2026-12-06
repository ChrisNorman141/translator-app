# Verification and validation plan

| Level | Procedure | Expected evidence |
| --- | --- | --- |
| Component | Run service unit tests and Flutter analysis and tests. | Checks pass for the changed components. |
| Integration | Run migration and service integration suites and the pipeline smoke test. | Schema upgrades and RabbitMQ handoffs complete, and stored results and deletion match expectations. |
| Real inference | Run the real-model smoke test with known English speech. Review the transcript, rewrite and highlight spans in the app. | The meaning is preserved and the expected parts of speech are highlighted. |
| Device and access | Exercise both platforms with two accounts. Interrupt a refresh, reconnect and submit a recording that fails processing. | Ownership rules hold, the view catches up and the failure is visible. |
| FTP and target benchmark | Exercise partial and final uploads, repeat polling, shared deletion and re-import. Benchmark the complete path on the Nano. | The file registers when ready, deduplicates while registered, re-imports under a new ID after deletion and meets the agreed target. |

Record the revision, deployment configuration, fixtures, outcomes and links to evidence. Treat automated smoke results and Nano acceptance as separate checks. See the [test commands](../../tests/README.md), [requirement mappings](../requirements/software-requirements.md) and [Nano acceptance procedure](../system/system-architecture.md#server-acceptance-evidence).
