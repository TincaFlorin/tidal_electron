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

# Use Flatpak's shared per-app runtime directory for TMPDIR so Chromium's
# SingletonSocket and Zypak helper processes share the same temp path.
if [[ -n "${XDG_RUNTIME_DIR:-}" && -n "${FLATPAK_ID:-}" ]]; then
  export TMPDIR="${XDG_RUNTIME_DIR}/app/${FLATPAK_ID}"
  mkdir -p "$TMPDIR"
fi

# Unset CHROME_DESKTOP before launching Zypak: with CHROME_DESKTOP set in the
# environment, Electron 45's zygote calls g_desktop_app_info_new(), which spawns
# a GIO gmain thread and trips Chromium's IsSingleThreaded() zygote CHECK.
# src/main.js sets the desktop name safely in the browser process after ready.
exec env -u ELECTRON_RUN_AS_NODE -u CHROME_DESKTOP zypak-wrapper /app/lib/tidal-electron/electron ${SAFE_ARGS[@]+"${SAFE_ARGS[@]}"}
