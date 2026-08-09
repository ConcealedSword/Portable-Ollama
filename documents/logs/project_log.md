# Project Log — Portable Ollama

Timestamps in SGT (Singapore Time, UTC+8).

- 2026-08-09 10:34 SGT - Project created: Docker-based portable Ollama scaffolded at `F:\Documents\Local Ollama`, modeled after `local-hermes-portable`'s folder-portability pattern. Base + GPU-override compose files, Windows/Unix launchers, `.env` config, README, and `documents/` (blueprint, tech spec, architecture, AI-concepts, version report) written. Not yet run end-to-end on this machine.
- 2026-08-09 12:17:44 SGT - Launcher started (GPU_MODE=NVIDIA GPU)
- 2026-08-09 12:20:38 SGT - Ollama ready on port 11434
- 2026-08-09 12:22:35 SGT - Auto-pulled default model llama3.2
- 2026-08-09 12:23 SGT - Added root-level `logs/` folder for Ollama container output (distinct from this launcher-activity log). Menu option [6] View logs now exports `docker logs <container>` to `logs/ollama.log` in both launch.bat and launch.sh. Updated README and .gitignore accordingly.
- 2026-08-09 12:38 SGT - Fixed cmd.exe crash on menu option [6]: raw docker logs output contains ANSI escape sequences (from Ollama's pull-progress bars) that could crash the classic Windows console when printed unfiltered. launch.bat now strips escape codes via PowerShell before printing the tail. Also changed logs/ollama.log from overwrite to append (with SGT timestamp separators) in both launch.bat and launch.sh so log history persists across sessions, and added a bounded json-file logging driver (50m x 3 files) to docker-compose.yml so Docker's own internal log copy doesn't grow unbounded.
- 2026-08-09 12:29:39 SGT - Pulled model mistral:7b-instruct
- 2026-08-09 12:32:00 SGT - Launcher started (GPU_MODE=NVIDIA GPU)
- 2026-08-09 12:32:01 SGT - Ollama ready on port 11434
- 2026-08-09 12:38:37 SGT - Launcher started (GPU_MODE=NVIDIA GPU)
- 2026-08-09 12:38:41 SGT - Ollama ready on port 11434
- 2026-08-09 12:39:05 SGT - Launcher started (GPU_MODE=NVIDIA GPU)
- 2026-08-09 12:39:05 SGT - Ollama ready on port 11434
- 2026-08-09 12:52 SGT - Fixed "The system cannot find the batch label specified - menu_logs" error: launch.bat had been written with LF-only line endings instead of Windows-native CRLF. cmd.exe's batch parser can lose track of line/label boundaries in LF-only files, which explains why it broke specifically on a later label (menu_logs) while earlier labels worked. Converted the whole file to CRLF; no logic changes.
- 2026-08-09 13:02:50 SGT - Launcher started (GPU_MODE=NVIDIA GPU)
- 2026-08-09 13:02:50 SGT - Ollama ready on port 11434
- 2026-08-09 13:10 SGT - Diagnosed Job Search Engine's "500/CORS" error on qa/regenerate-answer: root cause was a port collision, not CORS. Both the portable container and the user's pre-existing native Ollama.exe install default to port 11434. On Docker Desktop for Windows, `host.docker.internal` from inside a container resolves to whichever process owns the port on the actual Windows host - which turned out to be the native app (with older models: gemma3:4b, an older qwen2.5-coder:7b), not this container, so requests for llama3.2:latest (only pulled into the portable container) 404'd against the wrong server. The CORS error was a red herring: the 500 was thrown before CORS middleware could attach headers.
  Fix: moved the portable Ollama off 11434 entirely onto 11500 (updated .env, docker-compose.yml fallback default, launch.bat, launch.sh) so there is no ambiguity between the two servers. Recreated the container on the new port and updated `F:\Documents\Job Search Engine\data\config.json` ollama_host to `http://host.docker.internal:11500`. Verified end-to-end via a direct httpx call from inside jobsearchengine-backend-1: /api/tags and /api/chat with llama3.2:latest both now return correctly (chat: 200 OK, ~0.6s once warm).
- 2026-08-09 13:20 SGT - Added `stop.bat` / `stop.sh` for a direct, non-interactive way to stop the container (`docker compose down`) without going through the launcher menu. Written CRLF from the start for the .bat (per the earlier menu_logs label lesson). Updated README's folder tree and getting-started section accordingly.
- 2026-08-09 14:17:08 SGT - Launcher started (GPU_MODE=NVIDIA GPU)
- 2026-08-09 14:20:19 SGT - Ollama ready on port 11500
- 2026-08-09 14:33:21 SGT - Container stopped (via stop.bat)
