// Application menu, tray, and diagnostics controller — vibe coded using Gemini Hydrogen.
const path = require('path');
const { app, Menu, Tray, dialog, nativeImage, shell } = require('electron');
const { ALLOWED_SAMPLE_RATES, formatSampleRate, saveConfig } = require('./config');
const { isTidalOrigin } = require('./security');

/**
 * Manage the application menu, system tray, sample-rate switching, and diagnostics.
 */
function createMenuController({
  iconPath,
  config,
  activeSampleRate,
  chromeUserAgent,
  getMainWindow,
  getWidevineStatus,
  onShowWindow,
  onQuit,
}) {
  let tray = null;

  function getDialogParent() {
    const win = getMainWindow();
    return win && !win.isDestroyed() && win.isVisible() ? win : undefined;
  }

  function showMessageBox(options) {
    const parent = getDialogParent();
    return parent ? dialog.showMessageBox(parent, options) : dialog.showMessageBox(options);
  }

  function sendPlayerCommand(command) {
    const win = getMainWindow();
    if (win && !win.isDestroyed() && isTidalOrigin(win.webContents.getURL())) {
      win.webContents.send('player:command', command);
    }
  }

  function buildPlaybackItems() {
    return [
      { label: 'Play / Pause', click: () => sendPlayerCommand('play-pause') },
      { label: 'Next Track', click: () => sendPlayerCommand('next') },
      { label: 'Previous Track', click: () => sendPlayerCommand('previous') },
    ];
  }

  function buildSampleRateItems() {
    return ALLOWED_SAMPLE_RATES.map((rate) => ({
      label: formatSampleRate(rate),
      type: 'radio',
      checked: config.sampleRate === rate,
      click: () => {
        setSampleRate(rate).catch((err) => {
          console.error('Failed to update sample rate:', err.message);
        });
      },
    }));
  }

  async function setSampleRate(rate) {
    config.sampleRate = rate;
    saveConfig(app, config);
    refresh();

    const result = await showMessageBox({
      type: 'info',
      title: 'Restart Required',
      message: `Audio output sample rate set to ${formatSampleRate(rate)}.`,
      detail:
        'Chromium applies audio sample-rate flags at startup. Restart TIDAL Max now to apply this setting?',
      buttons: ['Restart Now', 'Later'],
      defaultId: 0,
      cancelId: 1,
    });

    if (result.response === 0) {
      onQuit(true);
    }
  }

  async function showDiagnosticsDialog() {
    const widevineStatus = getWidevineStatus();
    let widevineSummary = 'Unavailable (requires castLabs ECS +wvcus build)';

    if (widevineStatus.supported) {
      if (widevineStatus.ready) {
        const cdmEntry =
          widevineStatus.details &&
          Object.values(widevineStatus.details).find(
            (entry) =>
              entry &&
              typeof entry === 'object' &&
              String(entry.name || '').toLowerCase().includes('widevine')
          );
        widevineSummary = cdmEntry
          ? `Ready (v${cdmEntry.version || 'unknown'})`
          : `Ready (${JSON.stringify(widevineStatus.details)})`;
      } else {
        widevineSummary = `Failed: ${widevineStatus.error || 'Unknown error'}`;
      }
    }

    const lines = [
      `Electron: ${process.versions.electron}`,
      `Chromium: ${process.versions.chrome}`,
      `Widevine CDM: ${widevineSummary}`,
      `Active Sample Rate: ${formatSampleRate(activeSampleRate)}`,
      `User-Agent: ${chromeUserAgent}`,
      `Config Path: ${path.join(app.getPath('userData'), 'config.json')}`,
    ];

    await showMessageBox({
      type: 'info',
      title: 'Audio & DRM Diagnostics',
      message: 'TIDAL Max Runtime Status',
      detail: lines.join('\n'),
      buttons: ['OK'],
    });
  }

  function openDiagnostics() {
    showDiagnosticsDialog().catch((err) => {
      console.error('Failed to display diagnostics dialog:', err.message);
    });
  }

  function openConfigFolder() {
    shell
      .openPath(app.getPath('userData'))
      .then((errorMessage) => {
        if (errorMessage) {
          console.error('Failed to open config folder:', errorMessage);
        }
      })
      .catch((err) => {
        console.error('Failed to open config folder:', err.message);
      });
  }

  function buildAppMenuTemplate() {
    return [
      {
        label: 'File',
        submenu: [
          { label: 'Audio & DRM Diagnostics', click: openDiagnostics },
          { label: 'Open Config Folder', click: openConfigFolder },
          { type: 'separator' },
          { label: 'Quit', accelerator: 'CmdOrCtrl+Q', click: () => onQuit(false) },
        ],
      },
      { label: 'Playback', submenu: buildPlaybackItems() },
      {
        label: 'Audio',
        submenu: [
          { label: 'Output Sample Rate', submenu: buildSampleRateItems() },
          {
            label: 'Minimize to Tray on Close',
            type: 'checkbox',
            checked: config.minimizeToTray,
            click: (item) => {
              config.minimizeToTray = item.checked;
              saveConfig(app, config);
              refresh();
            },
          },
        ],
      },
      {
        label: 'View',
        submenu: [
          { role: 'reload' },
          { role: 'forceReload' },
          { role: 'toggleDevTools' },
          { type: 'separator' },
          { role: 'resetZoom' },
          { role: 'zoomIn' },
          { role: 'zoomOut' },
          { type: 'separator' },
          { role: 'togglefullscreen' },
        ],
      },
    ];
  }

  function buildTrayMenuTemplate() {
    return [
      { label: 'Show TIDAL Max', click: onShowWindow },
      { type: 'separator' },
      ...buildPlaybackItems(),
      { type: 'separator' },
      { label: 'Output Sample Rate', submenu: buildSampleRateItems() },
      { label: 'Audio & DRM Diagnostics', click: openDiagnostics },
      { type: 'separator' },
      { label: 'Quit', click: () => onQuit(false) },
    ];
  }

  function createTray() {
    const icon = nativeImage.createFromPath(iconPath);
    if (icon.isEmpty()) {
      return null;
    }
    tray = new Tray(icon.resize({ width: 22, height: 22 }));
    tray.setToolTip('TIDAL Max');
    tray.on('click', () => {
      const win = getMainWindow();
      if (!win || win.isDestroyed()) {
        onShowWindow();
        return;
      }
      if (win.isVisible() && !win.isMinimized()) {
        win.hide();
      } else {
        onShowWindow();
      }
    });
    return tray;
  }

  function refresh() {
    Menu.setApplicationMenu(Menu.buildFromTemplate(buildAppMenuTemplate()));
    if (tray) {
      tray.setContextMenu(Menu.buildFromTemplate(buildTrayMenuTemplate()));
    }
  }

  return {
    createTray,
    refresh,
    hasTray: () => tray !== null,
  };
}

module.exports = { createMenuController };
