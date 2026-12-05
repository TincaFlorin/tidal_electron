# TIDAL Max — Electron Wrapper

A minimal, security-hardened Electron wrapper for the TIDAL web player (`https://listen.tidal.com`) supporting **Max quality** (HiRes FLAC up to 24-bit / 192 kHz) on Linux.

*Vibe coded using Gemini Hydrogen.*

---

## Option 1: Install via Flatpak (Recommended)

No Node.js or manual `chrome-sandbox` setup required — Zypak handles sandboxing inside Flatpak automatically.

### 1. Add the Flatpak Repositories & Install (`x86_64`, GPG-Signed)

```bash
# Add Flathub (provides the Freedesktop 26.08 runtime)
flatpak remote-add --user --if-not-exists flathub https://dl.flathub.org/repo/flathub.flatpakrepo

# Add the TIDAL Max Flatpak repo from GitHub
flatpak remote-add --user --if-not-exists tidal-electron https://tincaflorin.github.io/tidal_electron/tidal-electron.flatpakrepo

# Install and run
flatpak install --user tidal-electron io.github.TincaFlorin.TidalElectron
flatpak run io.github.TincaFlorin.TidalElectron
```

**Alternative one-command install (`.flatpakref`):**

```bash
flatpak install --user https://tincaflorin.github.io/tidal_electron/io.github.TincaFlorin.TidalElectron.flatpakref
```

**Or download a `.flatpak` bundle from [GitHub Releases](https://github.com/TincaFlorin/tidal_electron/releases):**

```bash
sha256sum -c SHA256SUMS.txt
flatpak install --user tidal-electron-<tag>-x86_64.flatpak
```

### Flatpak Commands

```bash
# Run with OpenGL (ANGLE GL backend) or custom sample rate
flatpak run io.github.TincaFlorin.TidalElectron --opengl
flatpak run io.github.TincaFlorin.TidalElectron --sample-rate=96000

# Update
flatpak update --user io.github.TincaFlorin.TidalElectron

# Uninstall (add --delete-data to wipe saved session/config)
flatpak uninstall --user io.github.TincaFlorin.TidalElectron
flatpak remote-delete --user tidal-electron
```

---

## Option 2: Install from Source (Node.js)

**Prerequisites:** Node.js `>= 22.12.0`, `npm`, and `git` (e.g. `sudo apt install nodejs npm git`).

```bash
git clone https://github.com/TincaFlorin/tidal_electron.git
cd tidal_electron
npm install
sudo chown root:root node_modules/electron/dist/chrome-sandbox
sudo chmod 4755 node_modules/electron/dist/chrome-sandbox
npm start
```

> **Note:** The `chown`/`chmod` commands are required on Ubuntu 24.04+ (`kernel.apparmor_restrict_unprivileged_userns = 1`) so Chromium's sandbox stays enabled. On first launch, castLabs Electron downloads Widevine CDM automatically (internet required).

### Source Helper Commands

- **Desktop launcher:** `./scripts/install-desktop.sh` (add `--opengl` to launch with OpenGL)
- **CLI overrides:** `./scripts/launch.sh --opengl` or `./scripts/launch.sh --sample-rate=96000` (or `default`)
- **Clean reinstall:** `npm run reinstall` (supports `-- --desktop`, `-- --opengl`, `-- --no-sandbox-fix`)
- **Uninstall:** `npm run uninstall` (add `-- --purge` to also delete `~/.config/tidal-electron` and PipeWire config)
- **Local Flatpak build:** `./scripts/build-flatpak.sh --install` or `./scripts/build-flatpak.sh --bundle` (requires `flatpak-builder`)

---

## Unlock High-Res Sample Rates on PipeWire (Linux)

PipeWire resamples streams to 48 kHz by default. To unlock dynamic rate switching up to 192 kHz for compatible DACs:

```bash
./scripts/configure-pipewire.sh
```

This writes `~/.config/pipewire/pipewire.conf.d/99-tidal-hires.conf` (`44100` through `192000` Hz) and restarts user PipeWire services.

## Verifying Max Quality

1. Open **TIDAL Max** and sign in.
2. In TIDAL **Settings -> Streaming -> Sound**, choose **Max**.
3. Open **File -> Audio & DRM Diagnostics** (or right-click the tray icon) to verify:
   - **Widevine CDM:** `Ready`
   - **Active Sample Rate:** `192 kHz (Max)` (changeable under **Audio -> Output Sample Rate**)
   - **User-Agent:** Desktop `Chrome/...` (no `Electron`)

---

## How It Works & Security

- **Widevine DRM (`castLabs ECS`):** Uses `castlabs/electron-releases` (`v45.5.0+wvcus`) and waits for `components.whenReady()` before opening `https://listen.tidal.com`.
- **Hi-Res Audio (`src/main.js`, `src/config.js`):** Sets `--audio-output-sample-rate=192000` (with `AudioServiceOutOfProcess` disabled so Chromium honors it), auto-selects Wayland/X11 (`--ozone-platform-hint=auto`), validates multi-monitor bounds, and stores settings atomically (`0o600`).
- **Hardened Electron Boundaries (`src/security.js`, `src/preload.js`):**
  - Enforces `app.enableSandbox()`, `contextIsolation: true`, `nodeIntegration: false`, `sandbox: true`, `webviewTag: false`, and strict TLS certificate validation.
  - Grants **only** `mediaKeySystem` (Widevine EME) strictly to `https://*.tidal.com`; camera/mic, notifications, clipboard, fullscreen, WebUSB/HID/Bluetooth, and screen capture are all denied.
  - Guards all windows and auth popups (`web-contents-created`) to HTTPS-only allowlisted URLs, opens external links safely via `openExternalSafe()`, and restricts CLI arguments in `scripts/launch.sh` and `flatpak/tidal-electron.sh`.
- **Minimal Flatpak Sandbox (`flatpak/`):** Grants only Wayland/fallback-X11, DRI GPU, network, PulseAudio/PipeWire, KDE tray (`StatusNotifierWatcher`), and MPRIS media controls — with no host filesystem access.
