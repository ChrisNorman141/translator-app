# Repository working agreements

## Monorepo and documentation

- Keep end-user applications in `apps/`, backend services in `services/`, and shared deployment and container configuration in `infra/`. Keep high-level design documentation at the root or in `docs/`, with links from the root `README.md`.
- Maintain a root `README.md` covering the product, repository map, device architecture, prerequisites, and how to run the system. Link to the PRD, design, and component documentation.
- Give every app, service, and infrastructure container its own `README.md`. Describe its responsibility, owner of its data, dependencies, configuration, local run and verification steps, and operational behaviour where applicable. Document externally sourced containers such as RabbitMQ and PostgreSQL alongside their configuration.
- Document every change in the same commit as the implementation or configuration it affects. Update the nearest component README or linked documentation, and update the high-level docs when system behaviour, deployment, or component boundaries change.
- Use Mermaid for architecture and workflow diagrams. Create or update the relevant Mermaid diagrams when a change affects device placement, dependencies, message flow, job lifecycle, or data relationships.
- Give each backend service a `docs/` directory, a Compose definition under `build/`, layers directly under `src/`, independent suites under `tests/unit/` and `tests/integration/`, and a component README. Keep cross-service tests and the full pipeline smoke test in the root `tests/` directory.

## Naming conventions

| Area | Convention |
| --- | --- |
| Component directories, Docker services and images | Lowercase kebab-case, such as `text-processing` |
| Python packages, modules, functions and variables | `snake_case`; classes use `PascalCase`; constants use `UPPER_SNAKE_CASE` |
| Dart packages and source filenames | `lower_snake_case`; types use `UpperCamelCase`; members and constants use `lowerCamelCase` |
| PostgreSQL schemas, tables and columns | `snake_case`; schema names match the owning service, such as `text_processing` |
| RabbitMQ routing keys | Lowercase dot-separated names that describe the event, such as `transcription.completed` |
| Environment variables | `UPPER_SNAKE_CASE` with a component prefix when needed |

Use the same component name across code, configuration, logs and diagrams, adapted to the local naming convention. Preserve established public identifiers unless the change includes a migration.

## Git commits

- Finish each completed change with a Git commit. Group implementation, verification changes and corresponding documentation in the same commit.
- Inspect the staged diff and run relevant checks before committing. Stage only files that belong to the change.
- Write a clear, imperative commit subject that names the outcome, for example `docs: define monorepo working agreements` or `fix(ingestion): retry interrupted FTP downloads`.
