# Software development plan

Deliver the English WAV workflow on Android and Windows with a containerised backend on the target 4 GB NVIDIA Nano. Use the product requirements to scope changes and the software architecture to identify the owning component.

For each change, capture the acceptance criteria, affected interfaces and migration implications in the issue tracker. Keep implementation, checks and component documentation in one commit. Update the architecture diagrams for changes to placement, dependencies, messages, lifecycle or data relationships.

| Responsibility | Expected work |
| --- | --- |
| Product | Confirm scope, acceptance criteria and any proposed change to the MVP. |
| Engineering | Review component boundaries, contracts, data ownership and recovery. |
| Verification | Select affected tests and capture evidence for the release checks. |
| Deployment operator | Provision the Nano, models, TLS, accounts and FTP settings. |

Review delivery and technical risks when a change affects a milestone, the available hardware or an external dependency. Record identified risks in the appropriate register and link mitigation work in the issue tracker. Review the release checklist before handing over a build.

See the [schedule](../schedule/delivery-plan.md), [verification plan](../verification-and-validation/verification-plan.md) and [release checklist](../release-and-deployment/release-checklist.md).
