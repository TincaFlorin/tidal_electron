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
- `scripts/launch.sh` — Safe launcher that unsets `ELECTRON_RUN_AS_NODE` and `CHROME_DESKTOP` and validates CLI flags against an allowlist.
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
   - Keep the CLI argument allowlist in `scripts/launch.sh` and `flatpak/tidal-electron.sh`, and never add `--no-sandbox` as a default.
   - Keep `CHROME_DESKTOP` unset before invoking `zypak-wrapper` or Electron (`flatpak/tidal-electron.sh`, `scripts/launch.sh`); setting it triggers GIO's `g_desktop_app_info_new()` inside Electron 45's zygote, spawning a `gmain` thread that trips Chromium's `IsSingleThreaded()` check (`GPU process launch failed: error_code=1002`). Set the desktop name via `app.setDesktopName()` after `app.whenReady()` in `src/main.js` instead.
4. **Minimal Dependencies:** Avoid adding heavy or deprecated build/packaging dependencies (such as `electron-builder`) unless explicitly requested.

## Verification Commands

```bash
node --check src/*.js
bash -n scripts/*.sh flatpak/tidal-electron.sh
python3 -c "import json; json.load(open('package.json'))"
npm audit
```

## Audit & Patch Log

### 2026-12-06
- **`src/security.js`**: Fixed `setPermissionRequestHandler` empty `details.requestingUrl` fallback bug and required both `requestingUrl` and top-level `webContents.getURL()` to satisfy `isTidalOrigin()`; cleared `preload: undefined` in `setWindowOpenHandler`'s `overrideBrowserWindowOptions.webPreferences` so auth popups do not inherit `src/preload.js`; separated `will-redirect` from `will-navigate` so blocked top-level HTTP redirects do not invoke `openExternalSafe()`.
- **`src/menus.js`**: Guarded `sendPlayerCommand()` with `isTidalOrigin(win.webContents.getURL())`; added `showMessageBox()` helper to omit the parent window argument when hidden/destroyed instead of passing `undefined`.
- **`src/main.js`**: Deleted `process.env.TIDAL_SAMPLE_RATE` before `app.relaunch()` in `quitApp(true)`, tightened `--ozone-platform-hint` relaunch forwarding to `auto`/`wayland`/`x11`, and gated `show` on `!(config.startMinimized && menuController.hasTray())` so the app never starts hidden without a tray icon.
- **`src/config.js`**: Normalized string inputs (`trim().toLowerCase()`) in `sanitizeSampleRate()`; hardened `saveConfig()` against pre-existing `.tmp` symlinks by writing to randomized PID/random-hex temp paths with `flag: 'wx'` and mode `0o600`.
- **`scripts/reinstall.sh`, `scripts/install-desktop.sh`, `scripts/publish-flatpak-repo.sh`**: Added `! -L "$SANDBOX_BIN"` before `sudo chown`/`chmod` on `chrome-sandbox`; escaped `%` as `%%` in `install-desktop.sh`'s `Exec=` line; validated `BUNDLE_VERSION`, `REPO_URL`, and `HOMEPAGE_URL` in `publish-flatpak-repo.sh`.
