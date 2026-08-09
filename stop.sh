#!/bin/bash
# ============================================================================
#  Portable Ollama - Stop (macOS / Linux)
# ============================================================================
#  Stops and removes the portable-ollama container without going through
#  the launcher menu. Models on disk are untouched either way.
# ============================================================================

set -e

PORTABLE_ROOT="$(cd "$(dirname "$0")" && pwd)"
cd "$PORTABLE_ROOT"

LOG_DIR="$PORTABLE_ROOT/documents/logs"
mkdir -p "$LOG_DIR"
LOG_FILE="$LOG_DIR/project_log.md"

log() {
    local ts
    ts=$(TZ=Asia/Singapore date "+%Y-%m-%d %H:%M:%S")
    echo "- ${ts} SGT - $1" >> "$LOG_FILE"
}

if ! command -v docker >/dev/null 2>&1; then
    echo "[ERROR] Docker was not found on this computer."
    exit 1
fi

echo ""
echo "Stopping portable Ollama ..."
docker compose -f docker-compose.yml down

log "Container stopped (via stop.sh)"
echo ""
echo "[OK] Portable Ollama stopped. Models on disk are untouched."
