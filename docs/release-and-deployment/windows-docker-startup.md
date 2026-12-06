# Docker startup troubleshooting on Windows

Run the checks from the same PowerShell or VS Code terminal you will use for Compose. Start Docker Desktop and wait for the engine to be ready.

## Docker or its credential helper is missing

If PowerShell cannot find `docker`, or a build fails with `docker-credential-desktop: executable file not found in %PATH%`, check the installed executables. For the per-user Docker Desktop install:

```powershell
$dockerBin = Join-Path $env:LOCALAPPDATA 'Programs\DockerDesktop\resources\bin'
Test-Path (Join-Path $dockerBin 'docker.exe')
Test-Path (Join-Path $dockerBin 'docker-credential-desktop.exe')
```

For an all-users install, check `C:\Program Files\Docker\Docker\resources\bin` instead. If both checks return `True`, add the directory to your **user Path** through **Edit environment variables for your account**. Keep your existing entries. Restart PowerShell or close and reopen VS Code so it starts with the updated PATH.

To also fix the current terminal immediately, set `$dockerBin` to the verified directory and run:

```powershell
$env:Path = "$dockerBin;$env:Path"
Get-Command docker,docker-credential-desktop
docker version
docker compose version
docker compose build --pull
```

The error can appear on the Dockerfile's `FROM` line because Docker reads registry credentials while resolving the base image. Keep the credential store configured. [Docker credential helper documentation](https://docs.docker.com/reference/cli/docker/login/#credential-stores)

On Windows, the repository's **Start Audio Translator backend** task runs a PowerShell launcher that searches PATH and the standard Docker Desktop install directories for both Docker and its credential helper. It prints the selected directory and adds it to the launcher process's PATH before starting Compose. Use this task from **Tasks: Run Task** in the VS Code Command Palette. Tasks supplied by extensions use their own environment. For a custom Docker Desktop install location, add its `resources\bin` directory to your Windows user Path.

## Compose appears to hang on “Attaching to…”

`docker compose up` stays attached to logs. From a second terminal in the repository root, check the actual state:

```powershell
docker compose ps -a
docker compose logs --tail 50
```

If services are running, check `Invoke-RestMethod http://127.0.0.1:8000/health` with the default local settings. Use `docker compose up -d --wait --wait-timeout 120` for startup that returns to the shell. If a service exits or is unhealthy, check its logs with `docker compose logs --tail 50 SERVICE`.

If every service stays in `Created` without logs, try starting a standalone container:

```powershell
docker run --rm --network none python:3.11-slim-bookworm python --version
```

If that also stalls before printing a version, restart Docker Desktop when it is safe to interrupt other containers, then retry the standalone test. If it still stalls, reboot Windows and test again before retrying Compose. If the standalone test succeeds, return to the Compose status and service logs to identify the project-specific failure.

[Return to the startup instructions](../../README.md#local-full-stack-development-on-windows)
