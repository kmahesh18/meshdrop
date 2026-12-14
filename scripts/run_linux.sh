#!/usr/bin/env bash
set -euo pipefail

export PATH="$HOME/development/flutter/bin:$PATH"
ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT_DIR"

exec flutter run -d linux "$@"
