#!/usr/bin/env bash
set -euo pipefail

# Flatpak entrypoint using Zypak to bridge Chromium's sandbox with Flatpak Bubblewrap.
# Enforces the same CLI flag allowlist as scripts/launch.sh.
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

export CHROME_DESKTOP="io.github.TincaFlorin.TidalElectron.desktop"
exec env -u ELECTRON_RUN_AS_NODE zypak-wrapper /app/lib/tidal-electron/electron ${SAFE_ARGS[@]+"${SAFE_ARGS[@]}"}
