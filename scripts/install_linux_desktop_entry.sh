#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
APP_BIN="$ROOT_DIR/build/linux/x64/release/bundle/meshdrop"
if [ ! -x "$APP_BIN" ]; then
  APP_BIN="$ROOT_DIR/build/linux/x64/debug/bundle/meshdrop"
fi

if [ ! -x "$APP_BIN" ]; then
  echo "Error: MeshDrop Linux binary not found. Run 'flutter build linux --release' first." >&2
  exit 1
fi

ICON_DIR="$HOME/.local/share/icons/hicolor/scalable/apps"
APP_DIR="$HOME/.local/share/applications"
mkdir -p "$ICON_DIR" "$APP_DIR"

cp "$ROOT_DIR/assets/icons/meshdrop.svg" "$ICON_DIR/meshdrop.svg"

cat > "$APP_DIR/meshdrop.desktop" <<EOF
[Desktop Entry]
Version=1.0
Type=Application
Name=MeshDrop
Comment=Local-first secure file transfer and device connectivity
Exec=$APP_BIN
Icon=meshdrop
Terminal=false
Categories=Network;Utility;FileTransfer;
StartupWMClass=meshdrop
EOF

chmod +x "$APP_DIR/meshdrop.desktop"
update-desktop-database "$APP_DIR" 2>/dev/null || true
gtk-update-icon-cache -f "$HOME/.local/share/icons/hicolor" 2>/dev/null || true

echo "Installed MeshDrop desktop launcher:"
echo "  Desktop entry: $APP_DIR/meshdrop.desktop"
echo "  Icon:          $ICON_DIR/meshdrop.svg"
echo "  Executable:    $APP_BIN"
