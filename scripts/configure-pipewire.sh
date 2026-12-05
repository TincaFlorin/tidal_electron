#!/usr/bin/env bash
set -euo pipefail

CONF_DIR="${XDG_CONFIG_HOME:-$HOME/.config}/pipewire/pipewire.conf.d"
CONF_FILE="$CONF_DIR/99-tidal-hires.conf"

mkdir -p "$CONF_DIR"

cat > "$CONF_FILE" <<'EOF'
# Allow PipeWire to switch dynamically to TIDAL Max sample rates
# instead of resampling everything to 48000 Hz.
context.properties = {
    default.clock.rate          = 48000
    default.clock.allowed-rates = [ 44100 48000 88200 96000 176400 192000 ]
}
EOF

echo "Wrote PipeWire hi-res config to: $CONF_FILE"

if command -v systemctl >/dev/null 2>&1; then
  echo "Restarting user PipeWire services..."
  systemctl --user restart pipewire.service pipewire-pulse.service wireplumber.service
  echo "Done. Current PipeWire rates are now unlocked up to 192 kHz (DAC permitting)."
else
  echo "Restart PipeWire (or log out and back in) for changes to take effect."
fi
