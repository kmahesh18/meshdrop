#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
DEVICE_ID="${1:-${ANDROID_DEVICE_ID:-}}"

if ! command -v tmux >/dev/null 2>&1; then
  echo "tmux not installed; launch scripts/run_linux.sh and scripts/run_android.sh in separate terminals." >&2
  exit 1
fi

tmux kill-session -t meshdrop-linux 2>/dev/null || true
tmux kill-session -t meshdrop-android 2>/dev/null || true

tmux new-session -d -s meshdrop-linux "$ROOT_DIR/scripts/run_linux.sh"
tmux new-session -d -s meshdrop-android "$ROOT_DIR/scripts/run_android.sh $DEVICE_ID"

echo "Started tmux sessions: meshdrop-linux and meshdrop-android"
echo "Attach with: tmux attach -t meshdrop-linux  OR  tmux attach -t meshdrop-android"
