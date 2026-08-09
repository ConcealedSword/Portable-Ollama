# Tech Spec — Portable Ollama

## Stack

| Layer | Technology | Version / Tag |
| :--- | :--- | :--- |
| Container runtime | Docker Engine / Docker Desktop | Compose v2 (`docker compose`) |
| Inference server | Ollama (official image) | `ollama/ollama:latest` (pinnable via `.env`) |
| GPU acceleration | NVIDIA Container Toolkit / Docker Desktop GPU support | Compose `deploy.resources.reservations.devices` (driver: `nvidia`) |
| Orchestration | Docker Compose | Base file + GPU override file, merged with `-f a.yml -f b.yml` |
| Launcher | Batch script (Windows), Bash script (macOS/Linux) | No external runtime dependency beyond `docker`, `curl` |

## API surface

Ollama exposes a REST API on the mapped port (default `11500` — not Ollama's usual `11434`; see the port-collision note under Networking):

* `POST /api/generate` — one-shot completion
* `POST /api/chat` — chat-style completion
* `POST /v1/chat/completions` — OpenAI-compatible endpoint (useful for SDKs/tools expecting OpenAI's shape, e.g. LangChain, or Hermes Portable's "Custom endpoint" setup)
* `GET /api/tags` — list installed models

Full reference: https://github.com/ollama/ollama/blob/main/docs/api.md

## Data layout on disk

```
models/                     <- bind-mounted to /root/.ollama in the container
├── id_ed25519               (Ollama's server keypair)
├── id_ed25519.pub
└── models/
    ├── blobs/               <- actual model weight files (content-addressed)
    └── manifests/           <- model name -> blob mapping
```

Because this is a bind mount (not a Docker named volume), the files are directly readable/movable on the host filesystem — this is what makes the setup portable across machines.

## Networking

* Container publishes `11500:11434` on the host (host:container — Ollama itself always listens on 11434 *inside* the container; only the host-side mapping was moved), bound to all interfaces inside the container (`OLLAMA_HOST=0.0.0.0`) so it's reachable from:
  * The host machine directly (`localhost:11500`)
  * Other containers on the same host, via `host.docker.internal:11500`
  * Other devices on the LAN, via the host's LAN IP (useful for remote setups, same pattern Hermes documents for its "remote Ollama host" use case)

* **Port collision discovered in practice (2026-08-09):** a native Ollama.exe install on the same Windows machine also binds 11434. `host.docker.internal`, resolved from *inside* another container, hits whichever process owns the port on the actual Windows host network stack — which was the native app, not this container — while `localhost:11434` from the host/WSL side correctly hit this container. Two different servers reachable under the same port number depending on caller. Moving the host-side mapping to 11500 removes the ambiguity for every caller. See `documents/logs/project_log.md` (2026-08-09 13:10 SGT) for the full diagnosis.

## Health & lifecycle

* `healthcheck` in `docker-compose.yml` runs `ollama list` every 10s inside the container to report container health via `docker ps`.
* `restart: unless-stopped` — container survives Docker Desktop/daemon restarts, but stays down if the user explicitly stops it.
* Launcher polls `GET /` over HTTP (30 × 1s) after `docker compose up -d` before declaring the server ready, mirroring Hermes's "wait-server" behavior.

## Resource tuning (via `.env` / compose)

| Concern | Mechanism |
| :--- | :--- |
| GPU layer offload | Native to Ollama's own model loader — no manual layer count needed (unlike llama.cpp's `LLAMA_GPU_LAYERS`); Ollama auto-offloads to whatever GPU the container can see |
| Idle unload | `OLLAMA_KEEP_ALIVE` env var passed into the container |
| Context length | Set per-request or via `Modelfile` `PARAMETER num_ctx`; not a global launcher setting for Ollama (differs from llama.cpp's global `--ctx-size`) |
