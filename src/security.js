// Session, URL, and WebContents security guards — vibe coded using Gemini Hydrogen.
const { shell } = require('electron');

const TIDAL_URL = 'https://listen.tidal.com';

const AUTH_HOSTS = new Set([
  'listen.tidal.com',
  'login.tidal.com',
  'auth.tidal.com',
  'tidal.com',
  'www.tidal.com',
  'accounts.google.com',
  'appleid.apple.com',
  'www.facebook.com',
  'm.facebook.com',
]);

// Only Widevine EME ('mediaKeySystem') is required for encrypted HiFi/Max audio playback.
// Camera/mic ('media'), notifications, clipboard, fullscreen, and device APIs stay denied.
const ALLOWED_PERMISSIONS = new Set(['mediaKeySystem']);

const SECURE_WEB_PREFERENCES = {
  contextIsolation: true,
  nodeIntegration: false,
  nodeIntegrationInWorker: false,
  nodeIntegrationInSubFrames: false,
  sandbox: true,
  webviewTag: false,
  webSecurity: true,
  allowRunningInsecureContent: false,
  navigateOnDragDrop: false,
  spellcheck: false,
  plugins: false,
};

/**
 * Build a desktop Chrome User-Agent matching the host platform and Chromium version.
 */
function buildChromeUserAgent() {
  const chromeVersion = process.versions.chrome || '156.0.0.0';
  const platformTokens = {
    win32: 'Windows NT 10.0; Win64; x64',
    darwin: 'Macintosh; Intel Mac OS X 10_15_7',
  };
  const platformToken = platformTokens[process.platform] || 'X11; Linux x86_64';
  return `Mozilla/5.0 (${platformToken}) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/${chromeVersion} Safari/537.36`;
}

function hasValidHttpsEndpoint(parsed) {
  return (
    parsed.protocol === 'https:' &&
    !parsed.username &&
    !parsed.password &&
    !parsed.port
  );
}

/**
 * Return true only for clean HTTPS URLs belonging to tidal.com or its subdomains.
 */
function isTidalOrigin(rawUrl) {
  try {
    const parsed = new URL(rawUrl);
    if (!hasValidHttpsEndpoint(parsed)) {
      return false;
    }
    return parsed.hostname === 'tidal.com' || parsed.hostname.endsWith('.tidal.com');
  } catch {
    return false;
  }
}

/**
 * Return true for clean HTTPS URLs allowed inside the application or auth popups.
 */
function isAllowedInAppUrl(rawUrl) {
  try {
    const parsed = new URL(rawUrl);
    if (!hasValidHttpsEndpoint(parsed)) {
      return false;
    }
    return AUTH_HOSTS.has(parsed.hostname) || parsed.hostname.endsWith('.tidal.com');
  } catch {
    return false;
  }
}

/**
 * Open external HTTP/HTTPS URLs without embedded credentials in the default browser.
 */
function openExternalSafe(rawUrl) {
  try {
    const parsed = new URL(rawUrl);
    if (parsed.protocol !== 'https:' && parsed.protocol !== 'http:') {
      console.warn(`Blocked external open for disallowed scheme: ${parsed.protocol}`);
      return;
    }
    if (parsed.username || parsed.password) {
      console.warn('Blocked external open for URL containing embedded credentials');
      return;
    }
    Promise.resolve(shell.openExternal(parsed.toString())).catch((err) => {
      console.error('Failed to open external URL:', err.message);
    });
  } catch {
    // Ignore malformed URLs.
  }
}

/**
 * Restrict session permissions, hardware/display capture, and TIDAL User-Agent headers.
 */
function configureSessionSecurity(defaultSession, chromeUserAgent) {
  defaultSession.setPermissionRequestHandler((webContents, permission, callback, details) => {
    // Prefer the requesting frame URL so embedded third-party iframes cannot inherit TIDAL permissions.
    const requestingUrl =
      details && typeof details.requestingUrl === 'string'
        ? details.requestingUrl
        : webContents.getURL();
    const allowed =
      ALLOWED_PERMISSIONS.has(permission) &&
      isTidalOrigin(requestingUrl) &&
      isTidalOrigin(webContents.getURL());
    callback(allowed);
  });

  defaultSession.setPermissionCheckHandler((_webContents, permission, requestingOrigin) => {
    return ALLOWED_PERMISSIONS.has(permission) && isTidalOrigin(requestingOrigin);
  });

  // Block hardware device enumeration/pairing (WebUSB, WebHID, WebSerial, WebBluetooth) and screen capture.
  if (typeof defaultSession.setDevicePermissionHandler === 'function') {
    defaultSession.setDevicePermissionHandler(() => false);
  }
  if (typeof defaultSession.setUSBProtectedClassesHandler === 'function') {
    defaultSession.setUSBProtectedClassesHandler(() => []);
  }
  if (typeof defaultSession.setBluetoothPairingHandler === 'function') {
    defaultSession.setBluetoothPairingHandler((_details, callback) => {
      callback({ confirmed: false });
    });
  }
  if (typeof defaultSession.setDisplayMediaRequestHandler === 'function') {
    defaultSession.setDisplayMediaRequestHandler((_request, callback) => {
      callback({});
    });
  }

  // Override User-Agent only for TIDAL requests so Max quality is not gated out.
  defaultSession.webRequest.onBeforeSendHeaders(
    { urls: ['https://tidal.com/*', 'https://*.tidal.com/*'] },
    (details, callback) => {
      callback({
        requestHeaders: {
          ...details.requestHeaders,
          'User-Agent': chromeUserAgent,
        },
      });
    }
  );
}

/**
 * Attach navigation, redirect, webview, and window-open guards to any WebContents.
 */
function attachWebContentsGuards(contents, chromeUserAgent) {
  contents.setUserAgent(chromeUserAgent);

  contents.on('will-attach-webview', (event) => {
    event.preventDefault();
  });

  contents.setWindowOpenHandler(({ url }) => {
    if (isAllowedInAppUrl(url)) {
      return {
        action: 'allow',
        overrideBrowserWindowOptions: {
          backgroundColor: '#121212',
          autoHideMenuBar: true,
          webPreferences: { ...SECURE_WEB_PREFERENCES, preload: undefined },
        },
      };
    }
    openExternalSafe(url);
    return { action: 'deny' };
  });

  const parseNavEvent = (details, deprecatedUrl, deprecatedIsMainFrame) => ({
    targetUrl: details && typeof details.url === 'string' ? details.url : deprecatedUrl,
    isMainFrame:
      details && typeof details.isMainFrame === 'boolean'
        ? details.isMainFrame
        : deprecatedIsMainFrame,
  });

  contents.on('will-navigate', (details, deprecatedUrl, _isInPlace, deprecatedIsMainFrame) => {
    const { targetUrl, isMainFrame } = parseNavEvent(details, deprecatedUrl, deprecatedIsMainFrame);
    // Allow third-party subframes (e.g., OAuth/payment widgets) while guarding top-level navigations.
    if (isMainFrame === false) {
      return;
    }
    if (!isAllowedInAppUrl(targetUrl)) {
      details.preventDefault();
      openExternalSafe(targetUrl);
    }
  });

  contents.on('will-redirect', (details, deprecatedUrl, _isInPlace, deprecatedIsMainFrame) => {
    const { targetUrl, isMainFrame } = parseNavEvent(details, deprecatedUrl, deprecatedIsMainFrame);
    if (isMainFrame === false) {
      return;
    }
    if (!isAllowedInAppUrl(targetUrl)) {
      details.preventDefault();
      console.warn('Blocked top-level redirect to disallowed URL');
    }
  });
}

module.exports = {
  TIDAL_URL,
  SECURE_WEB_PREFERENCES,
  buildChromeUserAgent,
  isTidalOrigin,
  isAllowedInAppUrl,
  openExternalSafe,
  configureSessionSecurity,
  attachWebContentsGuards,
};
