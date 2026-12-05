#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
ELECTRON_BIN="$ROOT_DIR/node_modules/.bin/electron"

if [[ ! -x "$ELECTRON_BIN" ]]; then
  echo "Error: Electron binary not found at $ELECTRON_BIN" >&2
  echo "Run 'npm install' inside $ROOT_DIR first." >&2
  exit 1
fi

# Restrict forwarded flags so desktop invocations cannot inject arbitrary Chromium switches.
SAFE_ARGS=()
for arg in "$@"; do
  case "$arg" in
    --sample-rate=default|--sample-rate=44100|--sample-rate=48000|--sample-rate=88200|--sample-rate=96000|--sample-rate=176400|--sample-rate=192000)
      SAFE_ARGS+=("$arg")
      ;;
    --ozone-platform-hint=auto|--ozone-platform-hint=wayland|--ozone-platform-hint=x11)
      SAFE_ARGS+=("$arg")
      ;;
    --opengl)
      SAFE_ARGS+=("--use-gl=angle" "--use-angle=gl")
      ;;
    --use-gl=angle|--use-angle=gl|--use-angle=gl-egl)
      SAFE_ARGS+=("$arg")
      ;;
    *)
      echo "Error: Unsupported argument: $arg" >&2
      exit 2
      ;;
  esac
done

exec env -u ELECTRON_RUN_AS_NODE -u CHROME_DESKTOP "$ELECTRON_BIN" "$ROOT_DIR" ${SAFE_ARGS[@]+"${SAFE_ARGS[@]}"}
