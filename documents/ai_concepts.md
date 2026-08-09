# AI Concepts — Portable Ollama

Concepts relevant to understanding what this project actually runs, for a non-ML audience.

## Quantization / GGUF

Model weights are shipped in quantized form (e.g. Q4_K_M) rather than full 16/32-bit precision. This shrinks a model from tens of GB to a few GB and lets it run on consumer hardware, at a small cost to output quality. Ollama's model library defaults to sensible quantization levels per model — no manual quant selection is needed, unlike raw llama.cpp usage.

## Context window

The maximum number of tokens (roughly, word-pieces) a model can "see" at once, spanning both the prompt and its own reply. Larger context windows let a project (e.g. Job Search Engine feeding in a full resume + job description) fit more input at once, but cost more memory per request.

## GPU offloading

Running matrix multiplications on a GPU rather than the CPU speeds up inference by an order of magnitude or more. Ollama auto-detects and uses whatever compatible GPU the container can see — no manual "number of layers to offload" tuning is required (this differs from raw llama.cpp setups like Hermes Portable's, which expose `LLAMA_GPU_LAYERS` explicitly).

## Idle unloading (`OLLAMA_KEEP_ALIVE`)

Loaded models consume RAM/VRAM even when not actively generating. Ollama automatically evicts a model from memory after a period of inactivity (default 5 minutes upstream; this project sets it to 24h via `.env` so a model stays warm across a work session instead of reloading on every request).

## Why "local" matters here

Running inference locally (vs. calling a hosted API) means: no per-token cost, no data leaving the machine, and no dependency on internet access — relevant for a job-search tool that processes personal resumes and career data.
