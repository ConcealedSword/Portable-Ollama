# Version / Stage Report — Portable Ollama

## v0.1 — Initial scaffold (2026-08-09 SGT)

**What:** Created the full portable-Ollama project structure from scratch.

**Contents:**
* `docker-compose.yml` (base, CPU) + `docker-compose.gpu.yml` (NVIDIA override)
* `launch.bat` (Windows) and `launch.sh` (macOS/Linux) — docker preflight checks, GPU auto-detect, up/wait/menu (pull, list, chat, remove, restart, logs, stop)
* `.env` — port, models dir, keep-alive, image tag, container name, default model
* `models/` — bind-mount target for Ollama's data dir (empty at creation)
* `README.md` — usage, connection instructions for other projects, moving-machines guide
* `documents/` — blueprint, tech spec, architecture (with mermaid diagrams), AI-concepts primer, this version report

**Why:** User wanted a portable, plug-and-play local LLM server on the `F:` drive, modeled after `local-hermes-portable`'s "everything lives in the folder" pattern, but using Docker (Ollama has an official image, avoiding a custom runtime bootstrap).

**Not yet done / left for later:**
* AMD ROCm path is documented but not automated.

## v0.2 — Fixed Windows launcher crash + port collision with native Ollama (2026-08-09 SGT)

**What:**
1. `launch.bat` had LF-only line endings, which caused `cmd.exe` to lose track of a later label ("The system cannot find the batch label specified - menu_logs"). Converted to CRLF.
2. Menu option `[6] View logs` was printing raw `docker logs` output straight to `cmd.exe`'s console; Ollama's pull-progress bars use ANSI cursor-control codes that can crash the classic Windows console when printed unfiltered. Now strips escape codes via PowerShell before printing, and appends (not overwrites) `logs/ollama.log` with an SGT timestamp separator per visit so history persists across sessions. Added a bounded `json-file` logging driver (50MB × 3 files) to `docker-compose.yml`.
3. **Port collision with a pre-existing native Ollama.exe install on the same machine** (used by an unrelated project): both defaulted to port 11434. On Docker Desktop for Windows, `host.docker.internal` from inside another container resolves to whichever process owns the port on the real Windows host stack — which was the native app, not this container — while `localhost:11434` from the host/WSL side correctly hit this container. Job Search Engine's backend, calling via `host.docker.internal:11434`, was silently hitting the native server (which didn't have `llama3.2:latest`) and getting a 404 that surfaced in the browser as a misleading CORS error. Moved this project's host-side port to **11500** (`.env`, `docker-compose.yml` fallback, both launchers) to remove the ambiguity, and updated `F:\Documents\Job Search Engine\data\config.json`'s `ollama_host` to `http://host.docker.internal:11500`.

**Verified:** reproduced the exact failing call from inside `jobsearchengine-backend-1` via a direct `httpx` request — `/api/tags` and `/api/chat` with `llama3.2:latest` both now succeed (chat: 200 OK, ~0.6s once the model is warm).

**Not yet done / left for later:**
* AMD ROCm path is documented but not automated.
* If more projects connect to this portable Ollama in the future and any of them also assumes port 11434 by default, they'll need the same `host.docker.internal:11500` treatment — check each project's `ollama_host`/equivalent config rather than assuming the default.
