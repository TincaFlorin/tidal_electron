#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
APPS_DIR="${XDG_DATA_HOME:-$HOME/.local/share}/applications"
DESKTOP_FILE="$APPS_DIR/tidal-electron.desktop"

USE_OPENGL=false

for arg in "$@"; do
  case "$arg" in
    --opengl)
      USE_OPENGL=true
      ;;
    -h|--help)
      cat <<'EOF'
Usage: ./scripts/install-desktop.sh [options]

Installs the TIDAL Max desktop launcher entry into ~/.local/share/applications/.

Options:
  --opengl    Configure the desktop entry to launch with ANGLE OpenGL (--opengl)
  -h, --help  Show this help message
EOF
      exit 0
      ;;
    *)
      echo "Error: Unknown option: $arg" >&2
      exit 2
      ;;
  esac
done

if [[ "$ROOT_DIR" =~ [\"\`\$\\[:cntrl:]] ]]; then
  echo "Error: Repository path contains unsafe characters for a .desktop Exec entry: $ROOT_DIR" >&2
  exit 1
fi

SAFE_ROOT_EXEC="${ROOT_DIR//%/%%}"
EXEC_LINE="\"$SAFE_ROOT_EXEC/scripts/launch.sh\""
if [[ "$USE_OPENGL" == true ]]; then
  EXEC_LINE="$EXEC_LINE --opengl"
fi

mkdir -p "$APPS_DIR"

cat > "$DESKTOP_FILE" <<EOF
[Desktop Entry]
Name=TIDAL Max
Comment=TIDAL Web Player with Widevine DRM & Hi-Res Audio
Exec=$EXEC_LINE
Icon=$ROOT_DIR/assets/icon.png
Terminal=false
Type=Application
Categories=AudioVideo;Audio;Music;Player;
StartupWMClass=tidal-electron
EOF

chmod 644 "$DESKTOP_FILE"
chmod +x "$ROOT_DIR/scripts/launch.sh"
if [[ "$USE_OPENGL" == true ]]; then
  echo "Installed desktop entry (OpenGL enabled) at: $DESKTOP_FILE"
else
  echo "Installed desktop entry at: $DESKTOP_FILE"
fi
