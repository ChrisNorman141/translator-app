# Delivery plan

The following sequence uses acceptance gates. Dates and owners have yet to be agreed.

| Milestone | Depends on | Exit evidence |
| --- | --- | --- |
| Verify development stack | Working Compose and Flutter toolchains | Gateway health, automated backend suites and Flutter checks. |
| Verify real-model workflow | Compatible model binaries and weights, test audio and account | Private WAV completes and the client displays the transcript, rewrite and highlights. |
| Verify target integration | Nano deployment, trusted TLS, Android and Windows clients, access to the FTP producer | Both clients connect. Private isolation, shared visibility, FTP readiness and re-import pass. |
| Verify Nano performance | Target integration and representative two-minute WAV | Timed FTP readiness to visible result with model and peak memory evidence. |
| Approve release and handover | Acceptance evidence and deployment recovery plan | Release checklist signed off by the project owners and operating procedures available. |

Track Nano provisioning, model compatibility and FTP producer access together because each can block target acceptance. When dates are assigned, compare progress against these dependencies and revise the schedule before making a release commitment.

See the [verification plan](../verification-and-validation/verification-plan.md).
