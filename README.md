# TIDAL Max — Electron Wrapper

An Electron desktop wrapper for the TIDAL web player (`https://listen.tidal.com`) configured for **Max quality** (HiRes FLAC up to 24-bit / 192 kHz).

*Vibe coded using Gemini Hydrogen.*

## Why Standard Electron Doesn't Support TIDAL Max

1. **Widevine CDM**: TIDAL encrypts HiFi/Max FLAC streams using Widevine DRM (EME). Stock Electron does not include Widevine CDM, so this project uses **castLabs Electron for Content Security (ECS)** (`v45.5.0+wvcus`) and waits for `components.whenReady()` before loading TIDAL.
2. **Chrome User-Agent**: TIDAL disables **Max** quality when it detects an `Electron/...` user agent. This wrapper presents a matching desktop Chrome `User-Agent` header while keeping `listen.tidal.com` and OAuth login popups working inside the app.
3. **192 kHz Output Sample Rate**: Chromium defaults to resampling audio to 48 kHz. By default, this app sets `--audio-output-sample-rate=192000` (with `AudioServiceOutOfProcess` disabled so Chromium honors the flag). You can switch rates from the tray or **Audio -> Output Sample Rate** menu.

## How It Works

### 1. Startup & High-Res Audio Pipeline (`src/main.js`, `src/config.js`)
1. **Dependencies (`package.json`, `package-lock.json`):** Uses castLabs' Widevine-enabled Electron release (`v45.5.0+wvcus`) instead of stock Electron.
2. **Pre-ready setup:**
   - Loads saved settings (`sampleRate`, `minimizeToTray`, `windowBounds`) from `userData/config.json` via `loadConfig()`.
   - Enables global renderer sandboxing (`app.enableSandbox()`).
   - Configures Chromium switches: `--audio-output-sample-rate=192000` (with `AudioServiceOutOfProcess` disabled), `--ozone-platform-hint=auto` on Linux (unless overridden on the CLI), and `--autoplay-policy=no-user-gesture-required`.
   - Validates saved `windowBounds` against connected displays (`isBoundsVisibleOnAnyDisplay`) so disconnecting a monitor never restores the window off-screen.
   - Sets `app.userAgentFallback` to a matching desktop Chrome `User-Agent` and acquires a single-instance lock (`app.requestSingleInstanceLock()`).
3. **Widevine CDM initialization:** Before opening the window, `initializeWidevine()` runs `components.start()` and awaits `components.whenReady()` so Widevine CDM is ready for encrypted FLAC playback.

### 2. Security Boundaries (`src/security.js`)
- **Origin & header policies (`configureSessionSecurity`):**
  - Allows only `mediaKeySystem` (EME/Widevine DRM) and only for `isTidalOrigin()` (`https://tidal.com` and `https://*.tidal.com`, rejecting embedded credentials and non-standard ports); all other permissions (`media` camera/mic, notifications, clipboard, fullscreen, WebUSB/HID/Bluetooth, and `getDisplayMedia` screen capture) are denied.
  - Overrides the `User-Agent` header specifically on `https://tidal.com/*` and `https://*.tidal.com/*`.
- **Window & navigation guards (`attachWebContentsGuards`):**
  - Attached via `app.on('web-contents-created', ...)` so both the main window and auth popups enforce `contextIsolation: true`, `nodeIntegration: false`, `sandbox: true`, `webviewTag: false`, and `will-attach-webview` blocking.
  - Guards top-level `will-navigate`, `will-redirect`, and `setWindowOpenHandler` to keep only allowlisted HTTPS URLs in-app (`isAllowedInAppUrl()`) and open external `http:`/`https:` links without credentials in the default browser (`openExternalSafe()`).
  - Strictly rejects invalid TLS certificates via the `certificate-error` handler in `src/main.js`.

### 3. UI, Tray, & Playback Controls (`src/menus.js`, `src/preload.js`)
- `createMenuController()` builds the app menu and system tray icon for switching **Output Sample Rate** (saved atomically with `0o600` permissions via `saveConfig()`, dropping `--sample-rate` on relaunch so the new setting applies), inspecting **Audio & DRM Diagnostics**, and controlling playback (tray clicks restore minimized windows).
- Playback commands send `player:command` IPC messages to the sandboxed `src/preload.js`, which clicks TIDAL's `[data-test="pause"|"play"|"next"|"previous"]` buttons.
- `backgroundThrottling: false` prevents audio timer throttling when minimized to the tray.

### 4. Helper Scripts (`scripts/` & `flatpak/`)
- `scripts/launch.sh`: Unsets `ELECTRON_RUN_AS_NODE` and validates allowlisted flags (`--sample-rate=...`, `--ozone-platform-hint=...`, `--opengl`, `--use-gl=angle`, `--use-angle=gl|gl-egl`) before launching Electron.
- `scripts/install-desktop.sh`: Installs `~/.local/share/applications/tidal-electron.desktop` (accepts `--opengl` to enable ANGLE OpenGL in the launcher).
- `scripts/configure-pipewire.sh`: Writes `~/.config/pipewire/pipewire.conf.d/99-tidal-hires.conf` to unlock PipeWire sample rates up to `192000` Hz.
- `scripts/reinstall.sh` / `scripts/uninstall.sh`: Clean `npm ci` reinstall (plus `chrome-sandbox` permissions) and uninstall/purge workflows.
- `flatpak/` & `scripts/build-flatpak.sh`: Optional Flatpak manifest (`io.github.TincaFlorin.TidalElectron`) using `org.electronjs.Electron2.BaseApp//26.08` and Zypak so Chromium's sandbox runs cleanly inside Flatpak without needing `sudo chown`/`chmod` on `chrome-sandbox`.
- `.github/workflows/flatpak-repo.yml` & `scripts/publish-flatpak-repo.sh`: Builds and GPG-signs the `x86_64` Flatpak OSTree repository on GitHub Actions, publishes it to GitHub Pages (`tidal-electron.flatpakrepo` / `.flatpakref`), and attaches `.flatpak` bundles + `SHA256SUMS.txt` on `v*` tag releases.

## Prerequisites

- **Node.js (>= 22.12.0) & npm** (e.g. `sudo apt install nodejs npm` on Ubuntu).
- **Git** (required by `npm install` to fetch `castlabs/electron-releases`).

## Install & Run

```bash
cd tidal_electron
npm install
sudo chown root:root node_modules/electron/dist/chrome-sandbox
sudo chmod 4755 node_modules/electron/dist/chrome-sandbox
npm start
```

> **Notes:**
> - On Ubuntu 24.04+ (`kernel.apparmor_restrict_unprivileged_userns = 1`), the `chown` / `chmod` commands on `chrome-sandbox` are required so Chromium's sandbox can run without disabling sandboxing (re-run them if `npm install` later updates or replaces `node_modules/electron`).
> - On first launch, castLabs ECS downloads and verifies the Widevine CDM runtime component automatically. Ensure you have internet access on the first run.

### Reinstall

To perform a clean reinstall (removes `node_modules`, runs `npm ci`, re-applies `chrome-sandbox` permissions on restricted Ubuntu kernels, and refreshes an existing desktop entry):

```bash
npm run reinstall
```

Pass `-- --desktop` to also install the `.desktop` entry if it does not exist yet, `-- --opengl` to install and enable OpenGL in the desktop entry, or `-- --no-sandbox-fix` to skip the `sudo` `chrome-sandbox` step.

### Uninstall

To remove `node_modules` and the desktop launcher entry:

```bash
npm run uninstall
```

Pass `-- --purge` to also delete saved TIDAL session/config data (`~/.config/tidal-electron`), cache, and `~/.config/pipewire/pipewire.conf.d/99-tidal-hires.conf`.

### Optional: Flatpak Installation

If you prefer a pre-built, sandboxed Flatpak installation (no Node.js, `node_modules`, or `sudo chown/chmod chrome-sandbox` step required — Zypak bridges Chromium's sandbox into Flatpak):

#### Option A: Install from the GitHub Flatpak Repository (`x86_64`, GPG-Signed)

Add Flathub (for the `org.freedesktop.Platform//26.08` runtime) and the signed `tidal-electron` Flatpak repository hosted on GitHub Pages:

```bash
flatpak remote-add --user --if-not-exists flathub https://dl.flathub.org/repo/flathub.flatpakrepo
flatpak remote-add --user --if-not-exists tidal-electron https://tincaflorin.github.io/tidal_electron/tidal-electron.flatpakrepo
flatpak install --user tidal-electron io.github.TincaFlorin.TidalElectron
```

Or install in one command using the `.flatpakref` descriptor:

```bash
flatpak install --user https://tincaflorin.github.io/tidal_electron/io.github.TincaFlorin.TidalElectron.flatpakref
```

Update later with:

```bash
flatpak update --user io.github.TincaFlorin.TidalElectron
```

#### Option B: Download a Pre-Built `.flatpak` Bundle from GitHub Releases

Tagged releases (`v*`) attach `tidal-electron-<tag>-x86_64.flatpak` and `SHA256SUMS.txt` to [GitHub Releases](https://github.com/TincaFlorin/tidal_electron/releases):

```bash
sha256sum -c SHA256SUMS.txt
flatpak install --user tidal-electron-v1.0.0-x86_64.flatpak
```

#### Option C: Build the Flatpak Locally

Requires `flatpak` and `flatpak-builder` (e.g. `sudo apt install flatpak flatpak-builder` on Ubuntu):

```bash
# Build and install directly into your user Flatpak installation:
./scripts/build-flatpak.sh --install
# or export a standalone bundle to dist/tidal-electron.flatpak:
./scripts/build-flatpak.sh --bundle
```

*(Also available via `npm run flatpak:install` and `npm run flatpak:bundle`.)*

#### Run & Configure the Flatpak

```bash
flatpak run io.github.TincaFlorin.TidalElectron
# with OpenGL (ANGLE GL backend):
flatpak run io.github.TincaFlorin.TidalElectron --opengl
# with a one-off sample rate override:
flatpak run io.github.TincaFlorin.TidalElectron --sample-rate=96000
```

> **Sandbox Permissions:** The Flatpak manifest (`flatpak/io.github.TincaFlorin.TidalElectron.yml`) grants only `--share=ipc`, `--socket=wayland`, `--socket=fallback-x11`, `--device=dri`, `--share=network`, `--socket=pulseaudio`, `--talk-name=org.kde.StatusNotifierWatcher` (tray), and `--own-name=org.mpris.MediaPlayer2.chromium.*` (media keys) — with no host filesystem access. App config and Widevine CDM live isolated under `~/.var/app/io.github.TincaFlorin.TidalElectron/`.

#### Uninstall the Flatpak

```bash
flatpak uninstall --user io.github.TincaFlorin.TidalElectron
# to also remove saved session/config data:
flatpak uninstall --user --delete-data io.github.TincaFlorin.TidalElectron
# optional: remove the Flatpak repository remote:
flatpak remote-delete --user tidal-electron
```

#### Maintainer Setup: Publishing the GPG-Signed GitHub Flatpak Repo

The workflow [.github/workflows/flatpak-repo.yml](.github/workflows/flatpak-repo.yml) runs on pushes to `main`, `v*` tags, and manual dispatch (`workflow_dispatch`). To enable it once on GitHub:

1. **Generate a dedicated GPG signing key** (recommended: separate from your personal key):
   ```bash
   gpg --batch --passphrase '' --quick-generate-key "TIDAL Electron Flatpak Signing <noreply@github.com>" rsa4096 sign never
   gpg --list-secret-keys --keyid-format LONG "TIDAL Electron Flatpak Signing"
   gpg --armor --export-secret-keys "<KEY_ID>"
   ```
   *(If you prefer a passphrase-protected key, omit `--passphrase ''` and also add `GPG_PASSPHRASE` below.)*
2. **Add GitHub Actions secrets** under **Settings -> Secrets and variables -> Actions**:
   - `GPG_PRIVATE_KEY`: Paste the full ASCII-armored private key output (`-----BEGIN PGP PRIVATE KEY BLOCK-----` ... `-----END PGP PRIVATE KEY BLOCK-----`).
   - `GPG_PASSPHRASE` *(optional)*: Set only if your signing key has a passphrase.
3. **Enable GitHub Pages** under **Settings -> Pages**:
   - Set **Build and deployment -> Source** to **GitHub Actions**.
4. **Trigger the workflow** by pushing to `main`, pushing a tag (`git tag v1.0.0 && git push origin v1.0.0` to also create a GitHub Release with `.flatpak` + `SHA256SUMS.txt`), or running **Build and Publish Flatpak Repo** manually from the **Actions** tab.

### Optional: Add Desktop Launcher Entry

```bash
./scripts/install-desktop.sh
# or with OpenGL (ANGLE GL backend) enabled:
./scripts/install-desktop.sh --opengl
```

This creates `~/.local/share/applications/tidal-electron.desktop` so you can launch **TIDAL Max** from your KDE/desktop application menu.

### Optional: Unlock High-Res Sample Rates in PipeWire (Linux)

Even when Chromium outputs 96 kHz or 192 kHz audio, PipeWire's default configuration resamples all streams to 48 kHz. To allow dynamic rate switching up to 192 kHz for compatible DACs:

```bash
./scripts/configure-pipewire.sh
```

This writes `~/.config/pipewire/pipewire.conf.d/99-tidal-hires.conf` and restarts user PipeWire services.

## Verifying Max Quality

1. Open **TIDAL Max** and sign in.
2. In TIDAL web settings (**Settings -> Streaming -> Sound**), select **Max**.
3. Open **File -> Audio & DRM Diagnostics** (or right-click the system tray icon -> **Audio & DRM Diagnostics**) to confirm:
   - **Widevine CDM**: `Ready`
   - **Active Sample Rate**: `192 kHz (Max)` (or your chosen rate)
   - **User-Agent**: `Chrome/...` (no `Electron`)

## CLI Overrides

Override the configured sample rate or GPU backend for a single launch:

```bash
./scripts/launch.sh --sample-rate=96000
# or use system default:
./scripts/launch.sh --sample-rate=default
# run with OpenGL (ANGLE GL backend):
./scripts/launch.sh --opengl
# or via npm start:
npm start -- --use-gl=angle --use-angle=gl
```
