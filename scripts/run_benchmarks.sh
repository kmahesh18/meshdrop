#!/usr/bin/env bash
set -euo pipefail

export PATH="$HOME/development/flutter/bin:$PATH"
ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT_DIR"

echo "=== Running Loopback TLS + SHA-256 Streaming Benchmark ==="
flutter test test/core/networking/two_peer_integration_test.dart \
  --plain-name "streams 25 MB file over loopback TLS" \
  --reporter expanded
