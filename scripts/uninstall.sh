#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
DESKTOP_FILE="${XDG_DATA_HOME:-$HOME/.local/share}/applications/tidal-electron.desktop"
CONFIG_DIR="${XDG_CONFIG_HOME:-$HOME/.config}/tidal-electron"
CACHE_DIR="${XDG_CACHE_HOME:-$HOME/.cache}/tidal-electron"
PIPEWIRE_CONF="${XDG_CONFIG_HOME:-$HOME/.config}/pipewire/pipewire.conf.d/99-tidal-hires.conf"

PURGE=false

for arg in "$@"; do
  case "$arg" in
    --purge)
      PURGE=true
      ;;
    -h|--help)
      cat <<'EOF'
Usage: ./scripts/uninstall.sh [options]

Removes installed node_modules and the desktop application entry.

Options:
  --purge     Also remove app config/session data, cache, and PipeWire hi-res config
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

if [[ -f "$DESKTOP_FILE" ]]; then
  rm -f "$DESKTOP_FILE"
  echo "Removed desktop entry: $DESKTOP_FILE"
fi

if [[ -d "$ROOT_DIR/node_modules" ]]; then
  rm -rf "$ROOT_DIR/node_modules"
  echo "Removed node_modules: $ROOT_DIR/node_modules"
fi

if [[ "$PURGE" == true ]]; then
  if [[ -d "$CONFIG_DIR" ]]; then
    rm -rf "$CONFIG_DIR"
    echo "Removed app config/session data: $CONFIG_DIR"
  fi
  if [[ -d "$CACHE_DIR" ]]; then
    rm -rf "$CACHE_DIR"
    echo "Removed app cache: $CACHE_DIR"
  fi
  if [[ -f "$PIPEWIRE_CONF" ]]; then
    rm -f "$PIPEWIRE_CONF"
    echo "Removed PipeWire hi-res config: $PIPEWIRE_CONF"
    if command -v systemctl >/dev/null 2>&1; then
      systemctl --user restart pipewire.service pipewire-pulse.service wireplumber.service || true
    fi
  fi
fi

echo "Uninstall complete."
