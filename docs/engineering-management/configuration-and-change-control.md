# Configuration and change control

Track source, Compose definitions, environment templates, dependency versions, database migrations and documentation in Git. Store deployment values and model assets separately. Record the deployed Git revision, client build, model binaries and weights with release evidence.

Review proposed changes against the PRD, affected contracts and data ownership. Use an issue for implementation and a change request for a proposed change to agreed scope or acceptance criteria. Record decisions with their rationale and update the relevant specifications in the implementation commit.

Validate Compose configuration before deployment. Apply database changes through versioned migrations and check legacy data and recovery where relevant. Preserve published interface behaviour or plan a coordinated migration with affected consumers.

See the [configuration guide](../../README.md#configuration) and [database migration procedure](../../infra/postgresql/README.md#apply-migrations).
