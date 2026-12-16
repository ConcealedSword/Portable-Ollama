#!/bin/bash
# ============================================================================
#  Portable Ollama - Docker Launcher (macOS / Linux)
# ============================================================================
#  ./launch.sh
#  Models, config, and logs stay inside this folder so the whole thing can be
#  moved to another machine and reused without re-downloading.
#
#  Requirement: Docker (or Docker Desktop) must already be installed and
#  running on the host machine. On Linux with an NVIDIA GPU, the NVIDIA
#  Container Toolkit is also required for GPU acceleration.
# ============================================================================

set -e

PORTABLE_ROOT="$(cd "$(dirname "$0")" && pwd)"
cd "$PORTABLE_ROOT"

LOG_DIR="$PORTABLE_ROOT/documents/logs"
mkdir -p "$LOG_DIR"
LOG_FILE="$LOG_DIR/project_log.md"
MODELS_FILE="$PORTABLE_ROOT/documents/current_models.md"

log() {
    local ts
    ts=$(TZ=Asia/Singapore date "+%Y-%m-%d %H:%M:%S")
    echo "- ${ts} SGT - $1" >> "$LOG_FILE"
}

# ---------------------------------------------------------------------------
# documents/current_models.md is the source of truth for "what models should
# be installed". These helpers keep it in sync with the launcher's pull/remove
# actions, and let startup auto-install anything listed but missing.
# ---------------------------------------------------------------------------
init_models_file() {
    if [ ! -f "$MODELS_FILE" ]; then
        {
            echo "# Current Models"
            echo ""
            echo "This file tracks which Ollama models should be installed in this portable instance."
            echo "Whenever a model is pulled or removed via the launcher (option [1]/[4] in the menu),"
            echo "this list is updated automatically -- you should not need to edit it by hand."
            echo ""
            echo "On every startup, the launcher reads this list and automatically pulls any model that"
            echo "is listed here but not yet present in \`models/\`. This means the list is the source of"
            echo "truth for \"what should be installed\" -- if you move this folder to a new machine (or"
            echo "someone deletes a blob in \`models/\` by hand), running the launcher again will restore"
            echo "everything listed below."
            echo ""
            echo "## Installed Models"
            echo ""
            [ -n "$DEFAULT_MODEL" ] && echo "- $DEFAULT_MODEL"
        } > "$MODELS_FILE"
    fi
}

add_model_to_file() {
    local model="$1"
    [ -f "$MODELS_FILE" ] || init_models_file
    grep -Fxq "- $model" "$MODELS_FILE" && return
    echo "- $model" >> "$MODELS_FILE"
}

remove_model_from_file() {
    local model="$1"
    [ -f "$MODELS_FILE" ] || return
    grep -Fxv "- $model" "$MODELS_FILE" > "$MODELS_FILE.tmp" && mv "$MODELS_FILE.tmp" "$MODELS_FILE"
}

sync_models() {
    [ -f "$MODELS_FILE" ] || return
    local installed model found name
    installed=$(docker exec "$OLLAMA_CONTAINER_NAME" ollama list 2>/dev/null | awk 'NR>1 {print $1}')
    while IFS= read -r rawline; do
        model="${rawline#- }"
        [ -z "$model" ] && continue
        found=0
        for name in $installed; do
            if [ "$name" = "$model" ] || [ "$name" = "${model}:latest" ]; then
                found=1
                break
            fi
        done
        if [ "$found" = "0" ]; then
            echo -e "${CYAN}Installing missing model from documents/current_models.md: ${model} ...${RESET}"
            if docker exec "$OLLAMA_CONTAINER_NAME" ollama pull "$model"; then
                log "Auto-installed missing model $model (per documents/current_models.md)"
            fi
        fi
    done < <(grep '^- ' "$MODELS_FILE")
}

# Load .env for display purposes (docker compose reads it directly too)
OLLAMA_PORT="11500"
OLLAMA_CONTAINER_NAME="portable-ollama"
DEFAULT_MODEL=""
if [ -f "$PORTABLE_ROOT/.env" ]; then
    set -a
    # shellcheck disable=SC1091
    source "$PORTABLE_ROOT/.env"
    set +a
fi

RESET='\033[0m'; BOLD='\033[1m'; DIM='\033[2m'
CYAN='\033[36m'; BRIGHT_CYAN='\033[96m'
GREEN='\033[32m'; BRIGHT_GREEN='\033[92m'
YELLOW='\033[33m'; BRIGHT_YELLOW='\033[93m'
RED='\033[31m'; BRIGHT_RED='\033[91m'
WHITE='\033[37m'; BRIGHT_WHITE='\033[97m'; GRAY='\033[90m'

# ---------------------------------------------------------------------------
# Pre-flight: Docker must be installed and reachable
# ---------------------------------------------------------------------------
if ! command -v docker >/dev/null 2>&1; then
    echo -e "${BRIGHT_RED}[ERROR]${RESET} Docker was not found on this computer."
    echo "        Install Docker Desktop / Docker Engine first: https://www.docker.com/products/docker-desktop"
    exit 1
fi

if ! docker info >/dev/null 2>&1; then
    echo -e "${BRIGHT_YELLOW}[WARN]${RESET} Docker is installed but the daemon is not responding."
    echo "       Start Docker (Desktop or the docker service) and re-run this script."
    exit 1
fi

# ---------------------------------------------------------------------------
# GPU detection (NVIDIA only - AMD ROCm requires a different image tag,
# see README for manual instructions)
# ---------------------------------------------------------------------------
COMPOSE_FILES=(-f docker-compose.yml)
GPU_MODE="CPU"
if command -v nvidia-smi >/dev/null 2>&1; then
    COMPOSE_FILES+=(-f docker-compose.gpu.yml)
    GPU_MODE="NVIDIA GPU"
fi

log "Launcher started (GPU_MODE=${GPU_MODE})"

echo -e "${CYAN}Starting portable Ollama (${GPU_MODE}) ...${RESET}"
docker compose "${COMPOSE_FILES[@]}" up -d

echo -e "${CYAN}Waiting for Ollama to become ready on port ${OLLAMA_PORT} ...${RESET}"
READY=0
for _ in $(seq 1 30); do
    if curl -s -o /dev/null -w '%{http_code}' "http://localhost:${OLLAMA_PORT}/" 2>/dev/null | grep -q 200; then
        READY=1
        break
    fi
    sleep 1
done
if [ "$READY" = "1" ]; then
    echo -e "${BRIGHT_GREEN}[OK]${RESET} Ollama is up at http://localhost:${OLLAMA_PORT}"
    log "Ollama ready on port ${OLLAMA_PORT}"
else
    echo -e "${BRIGHT_YELLOW}[WARN]${RESET} Ollama did not respond within 30s. Check logs via option [6] below."
    log "Ollama did not respond within 30s"
fi

# Auto-install any model listed in documents/current_models.md but not yet
# present (first run seeds the file from DEFAULT_MODEL if it doesn't exist).
init_models_file
echo -e "${CYAN}Checking documents/current_models.md for missing models ...${RESET}"
sync_models

show_menu() {
    echo ""
    echo -e "${BRIGHT_CYAN}----------------------------------------------------------------${RESET}"
    echo -e "${BOLD}${BRIGHT_WHITE}                  PORTABLE OLLAMA LAUNCHER${RESET}"
    echo -e "${DIM}${GRAY}              Docker-based, models stored on this drive${RESET}"
    echo -e "${BRIGHT_CYAN}----------------------------------------------------------------${RESET}"
    echo ""
    echo -e " ${DIM}Endpoint${RESET}  ${WHITE}http://localhost:${OLLAMA_PORT}${RESET}"
    echo -e " ${DIM}Mode${RESET}      ${WHITE}${GPU_MODE}${RESET}"
    echo ""
    echo -e "${BRIGHT_CYAN}----------------------------------------------------------------${RESET}"
    echo ""
    echo -e "  ${BRIGHT_YELLOW}[1]${RESET}  ${WHITE}Pull a model${RESET}"
    echo -e "  ${BRIGHT_YELLOW}[2]${RESET}  ${WHITE}List installed models${RESET}"
    echo -e "  ${BRIGHT_YELLOW}[3]${RESET}  ${WHITE}Chat with a model (terminal)${RESET}"
    echo -e "  ${BRIGHT_YELLOW}[4]${RESET}  ${WHITE}Remove a model${RESET}"
    echo -e "  ${BRIGHT_YELLOW}[5]${RESET}  ${WHITE}Restart container${RESET}"
    echo -e "  ${BRIGHT_YELLOW}[6]${RESET}  ${WHITE}View logs${RESET}"
    echo -e "  ${BRIGHT_YELLOW}[7]${RESET}  ${WHITE}Stop container${RESET}"
    echo -e "  ${BRIGHT_YELLOW}[8]${RESET}  ${GRAY}Exit${RESET}"
    echo ""
    echo -e "${BRIGHT_CYAN}----------------------------------------------------------------${RESET}"
    echo ""
    read -r -p "$(echo -e "${BRIGHT_CYAN}Select option: ${RESET}")" choice
    case "$choice" in
        1) menu_pull ;;
        2) menu_list ;;
        3) menu_chat ;;
        4) menu_remove ;;
        5) menu_restart ;;
        6) menu_logs ;;
        7) menu_stop ;;
        8) menu_exit ;;
        *) show_menu ;;
    esac
}

menu_pull() {
    read -r -p "Model to pull (e.g. llama3.2, qwen2.5, mistral): " model
    if [ -n "$model" ] && docker exec "$OLLAMA_CONTAINER_NAME" ollama pull "$model"; then
        log "Pulled model $model"
        add_model_to_file "$model"
    fi
    show_menu
}
menu_list() {
    docker exec "$OLLAMA_CONTAINER_NAME" ollama list
    show_menu
}
menu_chat() {
    read -r -p "Model to chat with: " model
    [ -n "$model" ] && docker exec -it "$OLLAMA_CONTAINER_NAME" ollama run "$model"
    show_menu
}
menu_remove() {
    read -r -p "Model to remove: " model
    if [ -n "$model" ] && docker exec "$OLLAMA_CONTAINER_NAME" ollama rm "$model"; then
        log "Removed model $model"
        remove_model_from_file "$model"
    fi
    show_menu
}
menu_restart() {
    docker compose "${COMPOSE_FILES[@]}" restart
    log "Container restarted"
    show_menu
}
menu_logs() {
    mkdir -p "$PORTABLE_ROOT/logs"
    echo "===== $(TZ=Asia/Singapore date '+%Y-%m-%d %H:%M:%S') SGT =====" >> "$PORTABLE_ROOT/logs/ollama.log"
    docker logs "$OLLAMA_CONTAINER_NAME" >> "$PORTABLE_ROOT/logs/ollama.log" 2>&1
    echo -e "${CYAN}Container log appended to logs/ollama.log (full history kept across runs)${RESET}"
    docker logs --tail 50 "$OLLAMA_CONTAINER_NAME"
    show_menu
}
menu_stop() {
    docker compose "${COMPOSE_FILES[@]}" down
    log "Container stopped"
    show_menu
}
menu_exit() {
    echo -e "${GRAY}Container keeps running in the background. Use option [7] to stop it.${RESET}"
    echo -e "${GRAY}Goodbye!${RESET}"
    exit 0
}

show_menu
