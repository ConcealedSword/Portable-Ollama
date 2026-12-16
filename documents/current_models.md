
# Current Models

This file tracks which Ollama models should be installed in this portable instance.
Whenever a model is pulled or removed via the launcher (option [1]/[4] in the menu),
this list is updated automatically — you should not need to edit it by hand.

On every startup, the launcher reads this list and automatically pulls any model that
is listed here but not yet present in `models/`. This means the list is the source of
truth for "what should be installed" — if you move this folder to a new machine (or
someone deletes a blob in `models/` by hand), running the launcher again will restore
everything listed below.

## Installed Models

- llama3.2
- qwen2.5
- mistral:7b
- codestral:22b
- nomic-embed-text:v1.5
- bge-m3
- minicpm-v
- gemma4:12b
- hf.co/unsloth/Qwen3.8-27B-GGUF:UD-Q3_K_XL
