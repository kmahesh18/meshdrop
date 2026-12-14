#!/usr/bin/env bash
set -euo pipefail

export PATH="$HOME/development/flutter/bin:$PATH"
ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT_DIR"

echo "=== Format Check ==="
dart format --output=none --set-exit-if-changed .

echo "=== Static Analysis ==="
flutter analyze

echo "=== Automated Tests ==="
flutter test --reporter expanded
