// Sandboxed preload bridge for tray/menu playback controls — vibe coded using Gemini Hydrogen.
const { ipcRenderer } = require('electron');

// TIDAL web player button selectors in priority order per command.
const COMMAND_SELECTORS = {
  'play-pause': ['[data-test="pause"]', '[data-test="play"]'],
  next: ['[data-test="next"]'],
  previous: ['[data-test="previous"]'],
};

function triggerPlaybackCommand(command) {
  const selectors = COMMAND_SELECTORS[command];
  if (!selectors) {
    return;
  }

  for (const selector of selectors) {
    const element = document.querySelector(selector);
    if (element && !element.disabled) {
      element.click();
      return;
    }
  }
}

ipcRenderer.on('player:command', (_event, command) => {
  triggerPlaybackCommand(command);
});
