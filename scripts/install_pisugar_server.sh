#!/usr/bin/env bash
# Install PiSugar Power Manager (pisugar-server) for button + battery API.
# Run on the Pi. Model selection is interactive (dpkg-reconfigure).
set -euo pipefail

if [[ "$(uname -s)" != "Linux" ]]; then
  echo "ERROR: run on the Raspberry Pi." >&2
  exit 1
fi

if [[ "$(id -u)" -ne 0 ]]; then
  exec sudo bash "$0" "$@"
fi

TMP="$(mktemp)"
trap 'rm -f "$TMP"' EXIT

if command -v raspi-config >/dev/null 2>&1; then
  raspi-config nonint do_i2c 0
fi

echo "==> Download PiSugar Power Manager installer..."
wget -q -O "$TMP" https://cdn.pisugar.com/release/pisugar-power-manager.sh
bash "$TMP" -c release

echo ""
echo "==> Board model (skip if socket already works after install)..."
if [[ -t 0 ]] && [[ -t 1 ]]; then
  dpkg-reconfigure pisugar-server || true
else
  echo "    non-interactive — using postinst default (reconfigure later if battery reads wrong)"
fi

if [[ -f /etc/pi-ambient-synth/recovery-mode ]]; then
  # Keep the vendor management interfaces local on the dedicated instrument.
  sed -Ei 's/(--(tcp|ws|http)[[:space:]]+)0\.0\.0\.0:/\1127.0.0.1:/g' /etc/default/pisugar-server
  systemctl restart pisugar-server
fi
systemctl enable --now pisugar-server
for _ in {1..10}; do
  [[ -S /tmp/pisugar-server.sock ]] && break
  sleep 1
done

if [[ -S /tmp/pisugar-server.sock ]]; then
  echo "OK: pisugar-server active, socket present"
  bash "$(dirname "$0")/lib/pisugar_query.sh" get model 2>/dev/null || true
else
  echo "WARN: socket missing — check: systemctl status pisugar-server"
  exit 1
fi

echo ""
echo "Next (from pi-ambient-synth): ./scripts/setup_recovery_pisugar_button.sh"
