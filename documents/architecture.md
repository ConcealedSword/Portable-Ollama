# Architecture — Portable Ollama

## Component diagram

```mermaid
graph TD
    U[User double-clicks launch.bat / launch.sh] --> P{Docker installed & running?}
    P -- No --> X[Print install instructions, exit]
    P -- Yes --> G{nvidia-smi on PATH?}
    G -- Yes --> C1[docker compose -f docker-compose.yml -f docker-compose.gpu.yml up -d]
    G -- No --> C2[docker compose -f docker-compose.yml up -d]
    C1 --> W[Wait for GET http://localhost:11500/]
    C2 --> W
    W --> M{models/ empty AND DEFAULT_MODEL set?}
    M -- Yes --> D[docker exec portable-ollama ollama pull DEFAULT_MODEL]
    M -- No --> N[Show launcher menu]
    D --> N
    N --> Menu[Pull / List / Chat / Remove / Restart / Logs / Stop]
```

## Runtime topology

```mermaid
graph LR
    subgraph "F:\ drive (portable)"
        Models[models/ - weights, manifests]
        Env[.env config]
        Logs[documents/logs/project_log.md]
    end

    subgraph "Docker container: portable-ollama"
        Server[ollama serve process]
    end

    subgraph "Host machine"
        Docker[Docker Engine]
        Port["localhost:11500"]
        Native["native Ollama.exe (11434, separate install)"]
    end

    subgraph "Consumers"
        JSE[Job Search Engine backend]
        MAT[Multi Agent Tester]
        Other[Any HTTP client / OpenAI-compatible SDK]
    end

    Models -- bind mount --> Server
    Env -- read by --> Docker
    Docker -- runs --> Server
    Server -- publishes --> Port
    Port --> JSE
    Port --> MAT
    Port --> Other
    Docker -. appends .-> Logs
```

## Port choice: why 11500, deliberately kept apart from Native's 11434

The diagram above shows both servers explicitly because they coexist on this machine in practice — a native Ollama.exe install (used by other, unrelated projects) already occupies 11434. On Docker Desktop for Windows, `host.docker.internal` resolved from *inside* a container reaches whichever process owns the port on the real Windows host stack, not necessarily this container — so a second container calling `host.docker.internal:11434` would silently hit the native server instead of the portable one, while `localhost:11434` from the host/WSL side would still correctly hit the container. Same port, two different answers depending on the caller's vantage point. Publishing this container on 11500 instead removes the ambiguity for everyone.

## Why a bind mount, not a named volume

A Docker named volume's backing files live under Docker's own storage location (typically inside the Docker Desktop VM on Windows/macOS, not literally on `F:`). A bind mount (`./models:/root/.ollama`) points the container directly at a real folder on the host filesystem — so the actual bytes are on the `F:` drive, satisfying "move the drive, keep the models."

## Comparison to Hermes Portable's isolation model

| Concern | Hermes Portable | Portable Ollama |
| :--- | :--- | :--- |
| Isolate runtime from host | Downloads Python/Node into `.cache/runtimes/<platform>` | Uses a Docker container — isolation is the container boundary itself |
| Isolate data from host | Sets `HERMES_HOME` env var to `data/` | Bind-mounts `models/` into the container's data dir |
| First-run cost | ~600MB runtime download per platform/arch | Docker image pull (~1-2GB), one-time per machine (cached by Docker after that) |
| Cross-machine portability | Copy folder, runtimes re-fetch per new platform/arch if `.cache` deleted | Copy folder, Docker re-pulls the (small, shared) image if not cached; models are already there |
