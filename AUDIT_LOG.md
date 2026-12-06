# Audit & Patch Log

> Always review this log before making changes so previously fixed bugs and security hardening are preserved.

## 2026-12-06
- **`src/security.js`**: Fixed `setPermissionRequestHandler` empty `details.requestingUrl` fallback bug and required both `requestingUrl` and top-level `webContents.getURL()` to satisfy `isTidalOrigin()`; cleared `preload: undefined` in `setWindowOpenHandler`'s `overrideBrowserWindowOptions.webPreferences` so auth popups do not inherit `src/preload.js`; separated `will-redirect` from `will-navigate` so blocked top-level HTTP redirects do not invoke `openExternalSafe()`.
- **`src/menus.js`**: Guarded `sendPlayerCommand()` with `isTidalOrigin(win.webContents.getURL())`; added `showMessageBox()` helper to omit the parent window argument when hidden/destroyed instead of passing `undefined`.
- **`src/main.js`**: Deleted `process.env.TIDAL_SAMPLE_RATE` before `app.relaunch()` in `quitApp(true)`, tightened `--ozone-platform-hint` relaunch forwarding to `auto`/`wayland`/`x11`, and gated `show` on `!(config.startMinimized && menuController.hasTray())` so the app never starts hidden without a tray icon.
- **`src/config.js`**: Normalized string inputs (`trim().toLowerCase()`) in `sanitizeSampleRate()`; hardened `saveConfig()` against pre-existing `.tmp` symlinks by writing to randomized PID/random-hex temp paths with `flag: 'wx'` and mode `0o600`.
- **`scripts/reinstall.sh`, `scripts/install-desktop.sh`, `scripts/publish-flatpak-repo.sh`**: Added `! -L "$SANDBOX_BIN"` before `sudo chown`/`chmod` on `chrome-sandbox`; escaped `%` as `%%` in `install-desktop.sh`'s `Exec=` line; validated `BUNDLE_VERSION`, `REPO_URL`, and `HOMEPAGE_URL` in `publish-flatpak-repo.sh`.

### Reported Errors & Regressions
- **`scripts/publish-flatpak-repo.sh` (2026-12-06 — GitHub Actions Ubuntu 24.04 / Bash 5.2)**:
  - **Error**: `scripts/publish-flatpak-repo.sh: line 35: syntax error in conditional expression: unexpected token '<>'` on `[[ ! "$REPO_URL" =~ ^https://[^[:space:]\"\'<>]+$ ]]` (accepted by local Bash 5.3, rejected by Bash 5.2 which tokenizes `<>` as a redirection operator inside `[[ ... =~ ... ]]`).
  - **Fix / Guardrail**: Store regex patterns containing metacharacters (`<`, `>`, quotes, spaces) in shell variables (`BUNDLE_VERSION_RE`, `HTTPS_URL_RE`) and match unquoted (`[[ ! "$REPO_URL" =~ $HTTPS_URL_RE ]]`), and execute validation paths in tests rather than relying only on `bash -n`.
