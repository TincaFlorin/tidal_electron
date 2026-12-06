// Persistent JSON configuration loader and writer — vibe coded using Gemini Hydrogen.
const crypto = require('crypto');
const fs = require('fs');
const path = require('path');

const ALLOWED_SAMPLE_RATES = [null, 44100, 48000, 88200, 96000, 176400, 192000];

const DEFAULT_CONFIG = {
  sampleRate: 192000,
  minimizeToTray: true,
  startMinimized: false,
  hardwareAcceleration: true,
  windowBounds: {
    width: 1280,
    height: 840,
  },
};

function getConfigPath(app) {
  return path.join(app.getPath('userData'), 'config.json');
}

function isPlainObject(value) {
  return Boolean(value) && typeof value === 'object' && !Array.isArray(value);
}

/**
 * Validate a sample rate against ALLOWED_SAMPLE_RATES, returning null for system default.
 */
function sanitizeSampleRate(value) {
  const normalized = typeof value === 'string' ? value.trim().toLowerCase() : value;
  if (normalized === null || normalized === 'default' || normalized === '') {
    return null;
  }
  const num = Number(normalized);
  return ALLOWED_SAMPLE_RATES.includes(num) ? num : DEFAULT_CONFIG.sampleRate;
}

/**
 * Format a numeric sample rate or null into a human-readable menu label.
 */
function formatSampleRate(rate) {
  if (rate === null) {
    return 'System Default';
  }
  const khz = rate / 1000;
  return rate === 192000 ? `${khz} kHz (Max)` : `${khz} kHz`;
}

/**
 * Load and sanitize persisted configuration, falling back to DEFAULT_CONFIG on error.
 */
function loadConfig(app) {
  const configPath = getConfigPath(app);
  try {
    if (!fs.existsSync(configPath)) {
      return { ...DEFAULT_CONFIG, windowBounds: { ...DEFAULT_CONFIG.windowBounds } };
    }
    const parsed = JSON.parse(fs.readFileSync(configPath, 'utf8'));
    if (!isPlainObject(parsed)) {
      return { ...DEFAULT_CONFIG, windowBounds: { ...DEFAULT_CONFIG.windowBounds } };
    }

    const bounds = isPlainObject(parsed.windowBounds) ? parsed.windowBounds : {};
    return {
      sampleRate:
        'sampleRate' in parsed
          ? sanitizeSampleRate(parsed.sampleRate)
          : DEFAULT_CONFIG.sampleRate,
      minimizeToTray:
        typeof parsed.minimizeToTray === 'boolean'
          ? parsed.minimizeToTray
          : DEFAULT_CONFIG.minimizeToTray,
      startMinimized:
        typeof parsed.startMinimized === 'boolean'
          ? parsed.startMinimized
          : DEFAULT_CONFIG.startMinimized,
      hardwareAcceleration:
        typeof parsed.hardwareAcceleration === 'boolean'
          ? parsed.hardwareAcceleration
          : DEFAULT_CONFIG.hardwareAcceleration,
      windowBounds: {
        x: Number.isFinite(bounds.x) ? Math.round(bounds.x) : undefined,
        y: Number.isFinite(bounds.y) ? Math.round(bounds.y) : undefined,
        width:
          Number.isFinite(bounds.width) && bounds.width >= 800
            ? Math.round(bounds.width)
            : DEFAULT_CONFIG.windowBounds.width,
        height:
          Number.isFinite(bounds.height) && bounds.height >= 600
            ? Math.round(bounds.height)
            : DEFAULT_CONFIG.windowBounds.height,
      },
    };
  } catch (err) {
    console.warn('Failed to load config, using defaults:', err.message);
    return { ...DEFAULT_CONFIG, windowBounds: { ...DEFAULT_CONFIG.windowBounds } };
  }
}

/**
 * Atomically persist configuration to disk with owner-only file permissions.
 */
function saveConfig(app, config) {
  const configPath = getConfigPath(app);
  const tempPath = `${configPath}.${process.pid}.${crypto.randomBytes(6).toString('hex')}.tmp`;
  try {
    fs.mkdirSync(path.dirname(configPath), { recursive: true, mode: 0o700 });
    fs.writeFileSync(tempPath, JSON.stringify(config, null, 2), {
      encoding: 'utf8',
      mode: 0o600,
      flag: 'wx',
    });
    fs.renameSync(tempPath, configPath);
  } catch (err) {
    console.error('Failed to save config:', err.message);
    try {
      fs.rmSync(tempPath, { force: true });
    } catch {
      // Ignore cleanup errors.
    }
  }
}

module.exports = {
  ALLOWED_SAMPLE_RATES,
  DEFAULT_CONFIG,
  formatSampleRate,
  loadConfig,
  saveConfig,
  sanitizeSampleRate,
};
