#!/usr/bin/env bash
# Enable the independent recovery display service after fitting the V4 HAT.
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
CONFIG=/etc/pi-ambient-synth/recovery.yaml
unit=pi-ambient-synth-eink.service

if [[ "$(uname -s)" != Linux || ! -f "$CONFIG" ]]; then
  echo "Run on a Pi with the recovery install already set up." >&2
  exit 1
fi
if [[ "$(id -u)" -ne 0 ]]; then
  exec sudo bash "$0" "$@"
fi
PI_USER="$(cat /etc/pi-ambient-synth/reseed-user)"
[[ "$ROOT" == "$(systemctl show pi-ambient-synth-midi.service -p WorkingDirectory --value)" ]] || {
  echo "Run from the installed recovery checkout." >&2
  exit 1
}

packages=(python3-pil python3-spidev python3-lgpio python3-yaml)
if ! /usr/bin/python3 -c 'import PIL, spidev, lgpio, yaml' 2>/dev/null; then
  apt-get update -qq
  DEBIAN_FRONTEND=noninteractive apt-get install -y --no-install-recommends "${packages[@]}"
fi

raspi-config nonint do_spi 0
if [[ ! -c /dev/spidev0.0 ]]; then
  dtparam spi=on || true
  udevadm settle --timeout=8
fi
if [[ ! -c /dev/spidev0.0 ]]; then
  echo "SPI is configured. Reboot the Pi and re-run this command to start the display." >&2
  exit 1
fi

systemctl unmask "$unit"
install -m 0644 "$ROOT/systemd/$unit" /etc/systemd/system/
install -d "/etc/systemd/system/$unit.d"
escaped_root="${ROOT//%/%%}"
quoted_root="${escaped_root//\\/\\\\}"
quoted_root="${quoted_root//\"/\\\"}"
cat >"/etc/systemd/system/$unit.d/recovery.conf" <<UNIT
[Service]
User=$PI_USER
Group=$(id -gn "$PI_USER")
SupplementaryGroups=gpio spi
Environment=PI_AMBIENT_CONFIG=$CONFIG
WorkingDirectory=$escaped_root
ExecStart=
ExecStart=:/usr/bin/python3 "$quoted_root/scripts/pi_recovery_eink.py"
Restart=on-failure
RestartSec=30
UNIT
systemctl daemon-reload
systemctl restart "$unit"
if bash "$ROOT/scripts/validate_recovery_eink.sh"; then
  systemctl enable "$unit"
else
  systemctl stop "$unit"
  exit 1
fi
