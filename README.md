# Portable Ollama

A Docker-based, drive-portable Ollama server — inspired by [local-hermes-portable](https://github.com/techjarves/local-hermes-portable)'s "everything lives in the folder" design, adapted to run Ollama in a container instead of bootstrapping a Python runtime.

The idea: pulled models, config, and logs all live under this folder (`F:\Documents\Local Ollama`). Plug the drive into any computer that has Docker installed, run the launcher, and every project on that machine — like [Job Search Engine](../Job%20Search%20Engine) — can immediately hit `http://localhost:11500` without re-downloading models.

> **Port 11500, not 11434:** deliberately not Ollama's usual default — see [Why not port 11434?](#why-not-port-11434) below if you already have a native Ollama install on this machine.

## What's portable vs. what isn't

| Component | Portable? | Notes |
| :--- | :--- | :--- |
| Model weights, manifests | ✅ Yes | Stored in `models/`, bind-mounted into the container |
| Config (`.env`, compose files) | ✅ Yes | Plain text, travels with the drive |
| Logs | ✅ Yes | `documents/logs/project_log.md` |
| **Docker Engine itself** | ❌ No | Must be installed on each host (Docker Desktop on Windows/macOS, or Docker Engine on Linux) — same constraint Hermes has for OS-level utilities like `curl`/`tar` |
| GPU drivers | ❌ No | NVIDIA drivers + Container Toolkit must exist on the host for GPU acceleration |

This mirrors Hermes: it doesn't bundle Python/Node onto the drive from nothing either — it downloads a portable interpreter on first run per-machine. Here, "first run per machine" just means "make sure Docker is installed," and everything downstream (models, config) is fully portable.

## Requirements

* **Docker Desktop** (Windows/macOS) or **Docker Engine + Compose plugin** (Linux) — [docker.com](https://www.docker.com/products/docker-desktop)
* Optional, for GPU acceleration:
  * **NVIDIA GPU** with current drivers. Docker Desktop (Windows/macOS) has built-in GPU passthrough; on Linux install the [NVIDIA Container Toolkit](https://docs.nvidia.com/datacenter/cloud-native/container-toolkit/latest/install-guide.html).
  * AMD/ROCm is not auto-detected by the launcher; see [Advanced: AMD GPUs](#advanced-amd-gpus) below.

## Getting started

### Windows
Double-click `launch.bat`, or run it from a terminal:
```powershell
.\launch.bat
```

### macOS / Linux
```bash
chmod +x launch.sh
./launch.sh
```

**What it does on every run:**
1. Checks Docker is installed and the daemon is running (fails fast with instructions if not).
2. Detects an NVIDIA GPU (`nvidia-smi`) and layers `docker-compose.gpu.yml` on top of the base compose file if found; otherwise runs CPU-only.
3. `docker compose up -d` — starts (or resumes) the `portable-ollama` container.
4. Waits for the API to respond on `http://localhost:11500`.
5. Syncs models against [`documents/current_models.md`](documents/current_models.md) — auto-pulls any model listed there that isn't installed yet. On the very first run (no models file yet), the file is seeded from `DEFAULT_MODEL` in `.env`.
6. Drops you into a menu: pull/list/chat/remove models, restart, view logs, stop.

**Keeping `current_models.md` in sync:** pulling a model via option `[1]` or removing one via option `[4]` automatically adds/removes it from `documents/current_models.md`. You normally never need to edit that file by hand — it exists so that moving this folder to a new machine, or restoring a deleted model blob, is just "run the launcher again."

The container is left running when you exit the menu — stop it explicitly with option `[7]`, or run `stop.bat` / `stop.sh` directly from a terminal (no menu, no prompts) when you're done.

## Connecting other projects

Any project on the same machine can talk to the portable Ollama server the same way it would talk to a normal local Ollama install — it's the same API:

```
http://localhost:11500
```

**Job Search Engine** (`backend/app`) example — point its AI service at this endpoint instead of installing Ollama separately:

```python
OLLAMA_BASE_URL = "http://localhost:11500"
```

If the *other* project's backend also runs inside its own Docker container, use `http://host.docker.internal:11500` instead of `localhost` (works on Docker Desktop for Windows/macOS; on Linux, add `extra_hosts: ["host.docker.internal:host-gateway"]` to that project's compose file).

## Why not port 11434?

11434 is Ollama's own conventional default — which is exactly the problem if you also have a native Ollama.exe/app installed on the same machine (this user does, for a separate project). On Docker Desktop for Windows/macOS, `host.docker.internal` from *inside* a container resolves to whichever process actually owns that port on the real host network stack — not necessarily this container. If a native Ollama install grabbed 11434 first, another container's `host.docker.internal:11434` calls silently land on the *native* server instead of the portable one, even though `localhost:11434` from the host/WSL side correctly reaches the portable container. Same port number, two different servers, depending on which side of the container boundary you're calling from — a genuinely confusing failure mode (it surfaces as random 404s for models that "should" exist).

Running the portable server on 11500 sidesteps the ambiguity entirely: nothing else on the host claims that port, so every caller — host, WSL, or another container via `host.docker.internal` — reaches the same, correct server.

## Folder architecture

```
Local Ollama/
├── launch.bat / launch.sh       # Platform launchers (start + interactive menu)
├── stop.bat / stop.sh           # Stop the container directly, no menu
├── docker-compose.yml           # Base service definition (CPU)
├── docker-compose.gpu.yml       # GPU override, merged in when NVIDIA GPU detected
├── .env                         # Port, model dir, default model, container name
├── scripts/
│   └── manage_models.ps1        # Windows helper: reads/writes current_models.md, runs sync pulls
├── models/                      # Bind-mounted Ollama data dir (weights, manifests) - portable
├── logs/                        # Ollama container's own stdout/stderr (see below)
│   └── ollama.log
└── documents/                   # Project documentation (see below)
    ├── current_models.md        # Source of truth for "what models should be installed"
    └── logs/project_log.md      # Launcher's own action log (start/stop/pull events, SGT)
```

## Where are the logs?

Two different logs, for two different things:

| Log | Location | Contains |
| :--- | :--- | :--- |
| Container output | `logs/ollama.log` | Ollama server's own stdout/stderr - model load messages, request errors, crashes |
| Launcher activity | `documents/logs/project_log.md` | What *you* did and when (SGT) - launcher started, model pulled, container stopped |

`logs/ollama.log` is **appended to** (not overwritten) every time you pick **`[6] View logs`** in the launcher menu — each visit adds a timestamped `===== ... SGT =====` separator followed by the container's full output at that point, so history accumulates across sessions instead of being lost. It's not continuously streamed to disk in the background — re-run option `[6]` any time you want a fresh snapshot appended. For a live tail without going through the menu:
```
docker logs -f portable-ollama
```

On Windows, the launcher menu strips ANSI escape codes before printing the tail to the console — `docker logs`'s raw output contains cursor-control sequences (from Ollama's pull-progress bars) that can crash `cmd.exe`'s console if printed unfiltered. The exported `logs/ollama.log` file still contains the raw bytes; open it in Notepad/VS Code if you need the original formatting.

## Advanced: AMD GPUs

The launcher only auto-detects NVIDIA. For AMD on Linux, swap the image tag in `.env`:
```
OLLAMA_IMAGE_TAG=rocm
```
and pass through the render/kfd devices manually by adding to `docker-compose.yml`:
```yaml
    devices:
      - /dev/kfd
      - /dev/dri
```

## Advanced options (`.env`)

| Variable | Default | Purpose |
| :--- | :--- | :--- |
| `OLLAMA_PORT` | `11500` | Host port the API is exposed on (deliberately not 11434 - see [Why not port 11434?](#why-not-port-11434)) |
| `OLLAMA_MODELS_DIR` | `./models` | Where model data is stored (bind mount source) |
| `OLLAMA_KEEP_ALIVE` | `24h` | How long a model stays loaded in memory when idle |
| `OLLAMA_IMAGE_TAG` | `latest` | Docker image tag (`latest`, `rocm`, or a pinned version) |
| `OLLAMA_CONTAINER_NAME` | `portable-ollama` | Container name used by the launcher's exec/logs/stop commands |
| `DEFAULT_MODEL` | `llama3.2` | Only used to seed `documents/current_models.md` the very first time that file doesn't exist yet; leave blank to skip. After that, edit `current_models.md` (or use the pull/remove menu options) to control what's installed |

## Moving to a new computer

1. Stop the container on the old machine (`launch.bat`/`launch.sh` → option `[7]`, or unplug after a clean stop).
2. Move/copy the whole `Local Ollama` folder (including `models/`) to the new drive location.
3. Install Docker Desktop on the new machine if it isn't already.
4. Run the launcher — it picks up the existing models with no re-download.
