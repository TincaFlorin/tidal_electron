// Main Electron entry point — vibe coded using Gemini Hydrogen.
const path = require('path');
const { app, BrowserWindow, components, nativeImage, session } = require('electron');
const { loadConfig, saveConfig, sanitizeSampleRate } = require('./config');
const {
  TIDAL_URL,
  SECURE_WEB_PREFERENCES,
  buildChromeUserAgent,
  configureSessionSecurity,
  attachWebContentsGuards,
} = require('./security');
const { createMenuController } = require('./menus');

const ICON_PATH = path.join(__dirname, '..', 'assets', 'icon.png');
const CHROME_USER_AGENT = buildChromeUserAgent();

let mainWindow = null;
let isQuitting = false;
let widevineStatus = { supported: false, ready: false, details: 'Pending initialization' };

const config = loadConfig(app);
const activeSampleRate = resolveActiveSampleRate(config.sampleRate);

/**
 * Resolve optional CLI/env sample-rate override, falling back to saved config.
 */
function resolveActiveSampleRate(configuredRate) {
  const arg = process.argv.find((a) => a.startsWith('--sample-rate='));
  if (arg) {
    return sanitizeSampleRate(arg.slice('--sample-rate='.length));
  }
  if (process.env.TIDAL_SAMPLE_RATE !== undefined) {
    return sanitizeSampleRate(process.env.TIDAL_SAMPLE_RATE);
  }
  return configuredRate;
}

/**
 * Configure Chromium startup switches for high-resolution audio, autoplay, and Wayland.
 */
function configureCommandLineSwitches() {
  if (!config.hardwareAcceleration) {
    app.disableHardwareAcceleration();
  }

  // Autoplay ensures uninterrupted album/queue transitions without repeated clicks.
  app.commandLine.appendSwitch('autoplay-policy', 'no-user-gesture-required');

  if (process.platform === 'linux') {
    // Prefer native Wayland when WAYLAND_DISPLAY is active, falling back to X11.
    app.commandLine.appendSwitch('ozone-platform-hint', 'auto');
  }

  if (activeSampleRate !== null) {
    // AudioServiceOutOfProcess must be disabled so Chromium honors --audio-output-sample-rate.
    app.commandLine.appendSwitch('audio-output-sample-rate', String(activeSampleRate));
    const existingDisable = app.commandLine.getSwitchValue('disable-features');
    const features = existingDisable ? existingDisable.split(',').filter(Boolean) : [];
    if (!features.includes('AudioServiceOutOfProcess')) {
      features.push('AudioServiceOutOfProcess');
    }
    app.commandLine.appendSwitch('disable-features', features.join(','));
  }

  app.userAgentFallback = CHROME_USER_AGENT;
}

/**
 * Initialize castLabs Widevine CDM component before opening the TIDAL web player.
 */
async function initializeWidevine() {
  if (!components || typeof components.whenReady !== 'function') {
    widevineStatus = {
      supported: false,
      ready: false,
      details: 'castLabs ECS components API unavailable',
    };
    console.warn(
      'Widevine CDM API (`electron.components`) is missing. Install castLabs Electron (+wvcus) to enable Max/HiFi DRM playback.'
    );
    return;
  }

  try {
    if (typeof components.start === 'function') {
      components.start();
    }
    await components.whenReady();
    const status = typeof components.status === 'function' ? components.status() : {};
    widevineStatus = { supported: true, ready: true, details: status };
    console.log('Widevine CDM ready:', JSON.stringify(status));
  } catch (err) {
    widevineStatus = { supported: true, ready: false, error: err.message };
    console.error('Widevine CDM initialization failed:', err);
  }
}

function showMainWindow() {
  if (!mainWindow || mainWindow.isDestroyed()) {
    return;
  }
  if (mainWindow.isMinimized()) {
    mainWindow.restore();
  }
  mainWindow.show();
  mainWindow.focus();
}

function quitApp(relaunch) {
  isQuitting = true;
  if (relaunch) {
    const safeArgs = process.argv.slice(1).filter((arg) => {
      if (/^--(sample-rate|ozone-platform-hint)=[A-Za-z0-9_-]+$/.test(arg)) {
        return true;
      }
      return arg === '--use-gl=angle' || arg === '--use-angle=gl' || arg === '--use-angle=gl-egl';
    });
    const relaunchArgs = app.isPackaged ? safeArgs : [app.getAppPath(), ...safeArgs];
    app.relaunch({ args: relaunchArgs });
    app.exit(0);
    return;
  }
  app.quit();
}

const menuController = createMenuController({
  iconPath: ICON_PATH,
  config,
  activeSampleRate,
  chromeUserAgent: CHROME_USER_AGENT,
  getMainWindow: () => mainWindow,
  getWidevineStatus: () => widevineStatus,
  onShowWindow: showMainWindow,
  onQuit: quitApp,
});

function createMainWindow() {
  const bounds = config.windowBounds || {};
  const icon = nativeImage.createFromPath(ICON_PATH);

  mainWindow = new BrowserWindow({
    x: bounds.x,
    y: bounds.y,
    width: bounds.width || 1280,
    height: bounds.height || 840,
    minWidth: 800,
    minHeight: 600,
    title: 'TIDAL Max',
    icon: icon.isEmpty() ? undefined : icon,
    backgroundColor: '#121212',
    autoHideMenuBar: true,
    show: !config.startMinimized,
    webPreferences: {
      ...SECURE_WEB_PREFERENCES,
      preload: path.join(__dirname, 'preload.js'),
      // Prevent Chromium from throttling audio timers when minimized to tray.
      backgroundThrottling: false,
    },
  });

  // Debounce bounds persistence so dragging/resizing does not thrash disk I/O.
  let saveBoundsTimer = null;
  const scheduleBoundsSave = () => {
    if (saveBoundsTimer) {
      clearTimeout(saveBoundsTimer);
    }
    saveBoundsTimer = setTimeout(() => {
      if (!mainWindow || mainWindow.isDestroyed() || mainWindow.isMaximized()) {
        return;
      }
      config.windowBounds = mainWindow.getBounds();
      saveConfig(app, config);
    }, 300);
  };

  mainWindow.on('resize', scheduleBoundsSave);
  mainWindow.on('move', scheduleBoundsSave);

  mainWindow.on('close', (event) => {
    if (config.minimizeToTray && !isQuitting && menuController.hasTray()) {
      event.preventDefault();
      mainWindow.hide();
    }
  });

  mainWindow.on('closed', () => {
    if (saveBoundsTimer) {
      clearTimeout(saveBoundsTimer);
      saveBoundsTimer = null;
    }
    mainWindow = null;
  });

  mainWindow.loadURL(TIDAL_URL, { userAgent: CHROME_USER_AGENT });
}

// Enforce Chromium renderer sandboxing globally before app readiness.
app.enableSandbox();
configureCommandLineSwitches();

// Enforce single instance so desktop launcher invocations focus the active player.
if (!app.requestSingleInstanceLock()) {
  app.quit();
} else {
  app.on('second-instance', showMainWindow);

  // Never bypass TLS certificate validation errors.
  app.on('certificate-error', (event, _webContents, _url, _error, _certificate, callback) => {
    event.preventDefault();
    callback(false);
  });

  // Guard every WebContents (main window and auth popups) before any URL loads.
  app.on('web-contents-created', (_event, contents) => {
    attachWebContentsGuards(contents, CHROME_USER_AGENT);
  });

  app.whenReady().then(async () => {
    await initializeWidevine();
    configureSessionSecurity(session.defaultSession, CHROME_USER_AGENT);
    menuController.createTray();
    createMainWindow();
    menuController.refresh();

    app.on('activate', () => {
      if (BrowserWindow.getAllWindows().length === 0) {
        createMainWindow();
      } else {
        showMainWindow();
      }
    });
  });

  app.on('before-quit', () => {
    isQuitting = true;
  });

  app.on('window-all-closed', () => {
    if (process.platform !== 'darwin') {
      app.quit();
    }
  });
}
