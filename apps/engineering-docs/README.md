# Engineering docs preview

This MkDocs app renders the engineering assurance document and its linked repository documentation. The Markdown and Mermaid sources belong to their respective components. The app reads the checkout through a read-only mount and publishes an ephemeral preview on loopback. It runs independently of the translator backend.

```mermaid
flowchart LR
    Repo["Repository Markdown and Mermaid"] -->|"Read-only mount"| MkDocs["MkDocs container"]
    Browser["Browser on development host"] -->|"HTTP on 127.0.0.1:8001"| MkDocs
```

## Run

Use Docker Desktop in Linux-container mode with Docker Compose. For the launch profile, open the repository root in VS Code and have Microsoft Edge installed. Material loads the Mermaid runtime from unpkg in the browser.

Select **Audio Translator: Engineering Docs** in **Run and Debug** and press **F5**. VS Code waits for the container's HTTP health check, then opens the stakeholder page. Stopping the debug session stops the preview.

To run it from the repository root without VS Code, use these commands.

```powershell
docker compose -f apps/engineering-docs/compose.yaml up --build --wait
docker compose -f apps/engineering-docs/compose.yaml logs --tail 50
```

Open the [engineering assurance preview](http://127.0.0.1:8001/docs/review/engineering-assurance/). Verify that the system context diagram renders inline and that the Flutter and service architecture links open within the preview. Edit a Markdown or Mermaid source and the preview rebuilds. Rebuild the image after changing the MkDocs configuration, hook, or dependencies.

Stop the standalone preview with `docker compose -f apps/engineering-docs/compose.yaml stop`.

## Site inputs

The MkDocs hook exposes the root guides, component READMEs and documentation trees at their repository-relative paths. It includes supported source and deployment files linked from those pages. Live reload watches the documentation directories and existing READMEs. The stakeholder page uses `<!-- mermaid: repository/path.mmd -->` comments to insert diagrams at build time. The ordinary Markdown links provide access to those same Mermaid files in repository views.

MkDocs discovers the sidebar pages automatically. Under Apps, Infra, Libs and Services, each component's `docs/` pages appear alongside its README. Tests use the same layout. Any subfolders inside a component's `docs/` remain grouped in the sidebar, and links use the original repository paths. The top-level Docs section retains the project categories.
