# Blueprint — Portable Ollama

## Problem

Multiple local projects (e.g. Job Search Engine, Multi Agent Tester and Result Consolidator) need a local LLM inference server. Installing and re-pulling models separately per project/machine wastes disk space and setup time, and ties the model cache to one PC.

## Goal

A single Ollama instance whose entire state (models, config) lives on the `F:` drive, so it can be:
1. Started with one script on any Docker-capable machine.
2. Shared across every project that needs local inference, via the standard Ollama HTTP API.
3. Moved to a different computer without re-downloading models.

## Approach

Reused the structural idea from [local-hermes-portable](https://github.com/techjarves/local-hermes-portable) — a self-contained project folder with a launcher script per OS that isolates all state inside the folder — but swapped the "portable Python runtime" mechanism for a Docker container, since:

* Ollama already ships an official Docker image (`ollama/ollama`), so no custom runtime bootstrap is needed.
* Docker's bind-mount model maps directly onto "portable data lives on the drive" — mount `models/` from the drive into the container's `/root/.ollama`.
* Docker Desktop already exists on most dev machines (unlike a from-scratch Python/Node bootstrap), so the "first run per machine" cost is lower than Hermes's ~600MB runtime download.

## Non-goals

* Bundling Docker Engine itself onto the drive — not feasible; Docker requires OS-level drivers/hypervisor (WSL2, containerd, etc.).
* AMD ROCm auto-detection — supported via manual `.env` + compose edit (documented in README), not automated, since ROCm device passthrough is Linux-specific and less common in this user's environment.

## Key design decisions

| Decision | Why |
| :--- | :--- |
| Base compose file is CPU-only; GPU is a compose *override* file | Lets the same base file run identically on a machine with no GPU, avoiding a container that fails to start when `nvidia-smi` isn't present |
| Launcher auto-detects GPU via `nvidia-smi` on PATH | Zero-configuration — matches Hermes's "auto-configured acceleration" feature |
| `.env` drives all tunables (port, model dir, default model) | Single place to change config without touching compose files, and Docker Compose reads `.env` natively |
| Container name pinned (`portable-ollama`) | Lets the launcher menu use `docker exec <name> ollama ...` reliably |
| `models/` bind-mounted (not a Docker named volume) | Named volumes live in Docker's internal storage area (not guaranteed to be on `F:`); a bind mount guarantees the data physically sits on the drive |
