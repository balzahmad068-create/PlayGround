#!/usr/bin/env bash
set -euo pipefail

PROJECT_DIR="$(cd "$(dirname "$0")" && pwd)"
cd "$PROJECT_DIR"

start_time=$(date +%s)
echo "[start] build static output"
/usr/bin/time -p mkdir -p "$PROJECT_DIR/dist"
/usr/bin/time -p cp -f "$PROJECT_DIR/index.html" "$PROJECT_DIR/dist/index.html"
/usr/bin/time -p cp -f "$PROJECT_DIR/game.js" "$PROJECT_DIR/dist/game.js"

WEB_DIR="${OPENCODE_WEB_DIR:-/home/runner/work/_temp/omgithub-web}"
/usr/bin/time -p mkdir -p "$WEB_DIR"
printf '{"project":"%s","directory":"%s"}\n' "$PROJECT_DIR" "$PROJECT_DIR/dist" > "$WEB_DIR/deployment-output.json"

PORT="${PORT:-3000}"
echo "[start] serving $PROJECT_DIR/dist on 127.0.0.1:$PORT"
/usr/bin/time -p python3 -m http.server "$PORT" --bind 0.0.0.0 --directory "$PROJECT_DIR/dist"
