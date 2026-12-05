# AGENTS.md

> Vibe coded using Gemini Hydrogen.

Instructions and architectural invariants for coding agents working in this repository.

## Project Overview

This repository is a minimal, security-hardened Electron wrapper around the TIDAL web player (`https://listen.tidal.com`) built to support **Max quality** (HiRes FLAC up to 24-bit / 192 kHz) on Linux.

## Repository Layout

- `src/main.js` — Application lifecycle, Chromium startup switches, Widevine CDM initialization, single-instance lock, and `BrowserWindow` management.
- `src/security.js` — Chrome `User-Agent` construction, HTTPS-only URL allowlists (`isTidalOrigin`, `isAllowedInAppUrl`), safe external URL launcher (`openExternalSafe`), session permission handlers, and global `web-contents-created` navigation/webview guards.
- `src/menus.js` — Application menu, system tray menu, output sample-rate selector, and **Audio & DRM Diagnostics** dialog.
- `src/config.js` — JSON config loader/sanitizer and atomic writer (`0o600`) stored under Electron `userData`.
- `src/preload.js` — Isolated, sandboxed preload script mapping tray/menu `player:command` IPC events to TIDAL DOM playback controls.
- `scripts/launch.sh` — Safe launcher that unsets `ELECTRON_RUN_AS_NODE` and validates CLI flags against an allowlist.
- `scripts/install-desktop.sh` — Installs `~/.local/share/applications/tidal-electron.desktop`.
- `scripts/configure-pipewire.sh` — Writes `~/.config/pipewire/pipewire.conf.d/99-tidal-hires.conf` to unlock sample rates up to `192000` Hz.
- `scripts/reinstall.sh` / `scripts/uninstall.sh` — Clean dependency reinstall (`npm ci` + `chrome-sandbox` permissions) and uninstall/purge scripts.
- `flatpak/` & `scripts/build-flatpak.sh` — Optional Flatpak manifest (`io.github.TincaFlorin.TidalElectron`), Zypak wrapper (`flatpak/tidal-electron.sh`), desktop/AppStream metadata, and user build/bundle helper.
- `.github/workflows/flatpak-repo.yml` & `scripts/publish-flatpak-repo.sh` — GitHub Actions workflow and GPG-signed OSTree repository builder deploying to GitHub Pages (`tidal-electron.flatpakrepo` / `.flatpakref`) and attaching `.flatpak` bundles on `v*` tag releases.

## Critical Invariants (Do Not Break)

1. **Widevine DRM (`castLabs ECS`):** Keep `electron` pinned to `castlabs/electron-releases` (`+wvcus`) in `package.json` and await `components.whenReady()` in `src/main.js` before creating the window. Stock Electron lacks Widevine CDM.
2. **Audio Quality Flags:** Keep `--audio-output-sample-rate` paired with disabling `AudioServiceOutOfProcess` when a custom sample rate is configured; otherwise Chromium silently resamples audio back to 48 kHz.
3. **Security Boundaries:**
   - Keep `contextIsolation: true`, `nodeIntegration: false`, `sandbox: true`, and `webviewTag: false`.
   - Keep `isAllowedInAppUrl()` and `isTidalOrigin()` restricted to `https:` (never allow `http:` in-app).
   - Keep `openExternalSafe()` restricted to `http:`/`https:` without embedded credentials.
   - Keep `ALLOWED_PERMISSIONS` in `src/security.js` restricted strictly to `mediaKeySystem`.
   - Keep `attachWebContentsGuards()` attached via `app.on('web-contents-created', ...)` so auth popups inherit `will-navigate`, `will-redirect` (reading Electron 45's `details.url` / `details.isMainFrame`), `will-attach-webview`, and `setWindowOpenHandler` guards.
   - Keep `quitApp(true)` dropping `--sample-rate=...` on relaunch (while preserving `--ozone-platform-hint=...` and OpenGL flags) so saved sample-rate changes take effect.
   - Do not expose privileged Node/diagnostic IPC channels to remote origins in `src/preload.js`.
   - Keep the CLI argument allowlist in `scripts/launch.sh` and never add `--no-sandbox` as a default.
4. **Minimal Dependencies:** Avoid adding heavy or deprecated build/packaging dependencies (such as `electron-builder`) unless explicitly requested.

## Verification Commands

```bash
node --check src/*.js
bash -n scripts/*.sh
python3 -c "import json; json.load(open('package.json'))"
npm audit
```
