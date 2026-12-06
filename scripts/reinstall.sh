#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
DESKTOP_FILE="${XDG_DATA_HOME:-$HOME/.local/share}/applications/tidal-electron.desktop"

INSTALL_DESKTOP=false
USE_OPENGL=false
FIX_SANDBOX=true

for arg in "$@"; do
  case "$arg" in
    --desktop)
      INSTALL_DESKTOP=true
      ;;
    --opengl)
      INSTALL_DESKTOP=true
      USE_OPENGL=true
      ;;
    --no-sandbox-fix)
      FIX_SANDBOX=false
      ;;
    -h|--help)
      cat <<'EOF'
Usage: ./scripts/reinstall.sh [options]

Cleanly removes node_modules, reinstalls dependencies from package-lock.json,
re-applies Linux chrome-sandbox permissions if needed, and refreshes an existing
desktop entry.

Options:
  --desktop         Also install/refresh the desktop application entry
  --opengl          Enable OpenGL (--opengl) in the installed desktop entry
  --no-sandbox-fix  Skip sudo chown/chmod on chrome-sandbox
  -h, --help        Show this help message
EOF
      exit 0
      ;;
    *)
      echo "Error: Unknown option: $arg" >&2
      exit 2
      ;;
  esac
done

if ! command -v npm >/dev/null 2>&1; then
  echo "Error: npm is not installed or not in PATH." >&2
  exit 1
fi

cd "$ROOT_DIR"

echo "Removing existing node_modules..."
rm -rf "$ROOT_DIR/node_modules"

if [[ -f "$ROOT_DIR/package-lock.json" ]]; then
  echo "Installing dependencies from package-lock.json (npm ci)..."
  npm ci
else
  echo "Installing dependencies (npm install)..."
  npm install
fi

# Trigger Electron binary extraction if install.js deferred download until first run.
ELECTRON_BIN="$ROOT_DIR/node_modules/electron/dist/electron"
if [[ ! -x "$ELECTRON_BIN" && -f "$ROOT_DIR/node_modules/electron/install.js" ]]; then
  echo "Downloading castLabs Electron binary..."
  node "$ROOT_DIR/node_modules/electron/install.js"
fi

SANDBOX_BIN="$ROOT_DIR/node_modules/electron/dist/chrome-sandbox"
if [[ "$FIX_SANDBOX" == true && "$(uname -s)" == "Linux" && ! -L "$SANDBOX_BIN" && -f "$SANDBOX_BIN" ]]; then
  USERNS_RESTRICTED=0
  if [[ -r /proc/sys/kernel/apparmor_restrict_unprivileged_userns ]]; then
    USERNS_RESTRICTED="$(cat /proc/sys/kernel/apparmor_restrict_unprivileged_userns)"
  fi

  if [[ "$USERNS_RESTRICTED" == "1" ]]; then
    CURRENT_META="$(stat -c '%u:%g %a' "$SANDBOX_BIN" 2>/dev/null || true)"
    if [[ "$CURRENT_META" != "0:0 4755" ]]; then
      echo "Configuring chrome-sandbox permissions (requires sudo)..."
      sudo chown root:root "$SANDBOX_BIN"
      sudo chmod 4755 "$SANDBOX_BIN"
    fi
  fi
fi

if [[ "$INSTALL_DESKTOP" == true || -f "$DESKTOP_FILE" ]]; then
  DESKTOP_ARGS=()
  if [[ "$USE_OPENGL" == true ]] || ([[ -f "$DESKTOP_FILE" ]] && grep -qE '^Exec=.*--opengl([[:space:]]|$)' "$DESKTOP_FILE"); then
    DESKTOP_ARGS+=("--opengl")
  fi
  "$ROOT_DIR/scripts/install-desktop.sh" ${DESKTOP_ARGS[@]+"${DESKTOP_ARGS[@]}"}
fi

echo "Reinstall complete. Start with: npm start"
