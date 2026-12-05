#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
APPS_DIR="${XDG_DATA_HOME:-$HOME/.local/share}/applications"
DESKTOP_FILE="$APPS_DIR/tidal-electron.desktop"

if [[ "$ROOT_DIR" =~ [\"\`\$\\[:cntrl:]] ]]; then
  echo "Error: Repository path contains unsafe characters for a .desktop Exec entry: $ROOT_DIR" >&2
  exit 1
fi

mkdir -p "$APPS_DIR"

cat > "$DESKTOP_FILE" <<EOF
[Desktop Entry]
Name=TIDAL Max
Comment=TIDAL Web Player with Widevine DRM & Hi-Res Audio
Exec="$ROOT_DIR/scripts/launch.sh"
Icon=$ROOT_DIR/assets/icon.png
Terminal=false
Type=Application
Categories=AudioVideo;Audio;Music;Player;
StartupWMClass=tidal-electron
EOF

chmod 644 "$DESKTOP_FILE"
chmod +x "$ROOT_DIR/scripts/launch.sh"
echo "Installed desktop entry at: $DESKTOP_FILE"
