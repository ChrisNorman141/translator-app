# Release and deployment checklist

- Identify the Git revision, Android and Windows builds, backend image versions, and model binaries and weights.
- Review interface compatibility, migration steps, test results and target acceptance evidence.
- Validate the Compose configuration and confirm the Nano has required storage, model files, TLS material and account configuration.
- Back up an existing database and preserve managed recordings before a deployment that changes stored data. Confirm the recovery procedure fits the release.
- Deploy using the root Nano procedure. Confirm migrations, gateway health, client access and a representative upload. Enable FTP after checking the producer readiness contract.
- If deployment fails, inspect Compose and migration logs. Revert to the previous compatible build when the stored schema supports it. Use the documented database recovery procedure if reverting requires restoring state.
- Record the deployed revision and update release notes with user-visible changes and operator actions.

See [Nano deployment](../../README.md#run-on-the-nano), [database migrations and recovery](../../infra/postgresql/README.md#apply-migrations) and the [operations runbook](../operations-and-support/operations-runbook.md).
