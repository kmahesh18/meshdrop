#!/usr/bin/env bash
set -euo pipefail

export ANDROID_HOME="${ANDROID_HOME:-$HOME/Android/Sdk}"
export ANDROID_SDK_ROOT="${ANDROID_SDK_ROOT:-$ANDROID_HOME}"
export PATH="$HOME/development/flutter/bin:$ANDROID_HOME/platform-tools:$PATH"

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT_DIR"

DEVICE_ID="${1:-${ANDROID_DEVICE_ID:-}}"
if [ -z "$DEVICE_ID" ]; then
  DEVICE_ID="$(adb devices | awk 'NR>1 && $2=="device" {print $1; exit}')"
fi

if [ -z "$DEVICE_ID" ]; then
  echo "Error: No connected Android device found. Pass a device ID as arg 1 or set ANDROID_DEVICE_ID." >&2
  exit 1
fi

shift || true
exec flutter run -d "$DEVICE_ID" "$@"
