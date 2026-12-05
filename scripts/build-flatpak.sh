#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
APP_ID="io.github.TincaFlorin.TidalElectron"
MANIFEST="$ROOT_DIR/flatpak/${APP_ID}.yml"
BUILD_DIR="$ROOT_DIR/flatpak-build"
REPO_DIR="$ROOT_DIR/flatpak-repo"
STATE_DIR="$ROOT_DIR/.flatpak-builder"
BUNDLE_FILE="$ROOT_DIR/dist/tidal-electron.flatpak"
RUNTIME_BRANCH="26.08"

DO_INSTALL=false
DO_BUNDLE=false
INSTALL_DEPS=true

for arg in "$@"; do
  case "$arg" in
    --install)
      DO_INSTALL=true
      ;;
    --bundle)
      DO_BUNDLE=true
      ;;
    --no-deps)
      INSTALL_DEPS=false
      ;;
    -h|--help)
      cat <<'EOF'
Usage: ./scripts/build-flatpak.sh [options]

Builds TIDAL Max as an optional Flatpak using flatpak-builder and Zypak.

Options:
  --install   Build and install into the user Flatpak installation (default)
  --bundle    Export a standalone bundle to dist/tidal-electron.flatpak
  --no-deps   Skip installing Flathub Platform/SDK/Electron2.BaseApp prerequisites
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

if [[ "$DO_INSTALL" == false && "$DO_BUNDLE" == false ]]; then
  DO_INSTALL=true
fi

for cmd in flatpak flatpak-builder; do
  if ! command -v "$cmd" >/dev/null 2>&1; then
    echo "Error: '$cmd' is not installed. Install flatpak and flatpak-builder first." >&2
    exit 1
  fi
done

if [[ "$INSTALL_DEPS" == true ]]; then
  echo "Ensuring Flathub user remote and runtime ${RUNTIME_BRANCH} dependencies..."
  flatpak remote-add --user --if-not-exists flathub https://dl.flathub.org/repo/flathub.flatpakrepo
  flatpak install --user --noninteractive -y flathub \
    "org.freedesktop.Platform//${RUNTIME_BRANCH}" \
    "org.freedesktop.Sdk//${RUNTIME_BRANCH}" \
    "org.electronjs.Electron2.BaseApp//${RUNTIME_BRANCH}"
fi

BUILDER_ARGS=(
  --user
  --force-clean
  --default-branch=stable
  --state-dir="$STATE_DIR"
)

if [[ "$DO_BUNDLE" == true ]]; then
  mkdir -p "$ROOT_DIR/dist"
  BUILDER_ARGS+=(--repo="$REPO_DIR")
fi

if [[ "$DO_INSTALL" == true ]]; then
  BUILDER_ARGS+=(--install)
fi

echo "Building Flatpak from $MANIFEST..."
flatpak-builder "${BUILDER_ARGS[@]}" "$BUILD_DIR" "$MANIFEST"

if [[ "$DO_BUNDLE" == true ]]; then
  echo "Exporting Flatpak bundle to $BUNDLE_FILE..."
  flatpak build-bundle "$REPO_DIR" "$BUNDLE_FILE" "$APP_ID" stable \
    --runtime-repo=https://dl.flathub.org/repo/flathub.flatpakrepo
  echo "Bundle created: $BUNDLE_FILE"
  echo "Install with: flatpak install --user $BUNDLE_FILE"
fi

if [[ "$DO_INSTALL" == true ]]; then
  echo "Installed Flatpak: $APP_ID"
  echo "Run with: flatpak run $APP_ID"
fi
