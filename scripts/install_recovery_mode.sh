#!/usr/bin/env bash
# Install the headless FluidSynth instrument on Raspberry Pi OS.
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
source "$ROOT/scripts/lib/recovery_disable_legacy.sh"

if [[ "$(uname -s)" != Linux ]]; then
  echo "Run this installer on the Raspberry Pi." >&2
  exit 1
fi

monitor=0
case "${1:-}" in
  "") ;;
  --with-monitor) monitor=1 ;;
  *) echo "Usage: $0 [--with-monitor]" >&2; exit 2 ;;
esac
PI_USER="${PI_USER:-${SUDO_USER:-$(id -un)}}"
if [[ "$PI_USER" == root ]] || ! id -u "$PI_USER" >/dev/null 2>&1; then
  echo "Run from your regular Pi user account, or set PI_USER to that account." >&2
  exit 1
fi
if [[ "$(id -u)" -ne 0 ]]; then
  exec sudo PI_USER="$PI_USER" bash "$ROOT/scripts/install_recovery_mode.sh" "$@"
fi

pi_home="$(getent passwd "$PI_USER" | cut -d: -f6)"
midi_unit=pi-ambient-synth-midi.service
monitor_unit=pi-ambient-synth-monitor.service
config_path=/etc/pi-ambient-synth/recovery.yaml
marker_dir=/var/lib/pi-ambient-synth
export DEBIAN_FRONTEND=noninteractive

echo "==> Installing recovery dependencies for $PI_USER"
apt-get update -qq
mapfile -t packages < <(sed -e '/^[[:space:]]*#/d' -e '/^[[:space:]]*$/d' "$ROOT/deploy/pi-recovery-apt.list")
apt-get install -y --no-install-recommends \
  -o Dpkg::Options::=--force-confdef -o Dpkg::Options::=--force-confold "${packages[@]}"
sudo -Hu "$PI_USER" python3 -m venv "$ROOT/.venv"
sudo -Hu "$PI_USER" "$ROOT/.venv/bin/python" -m pip install -q -r "$ROOT/requirements-recovery.txt"

echo "==> Configuring recovery services"
recovery_disable_legacy_units
# The distribution's login-session daemon would start a second FluidSynth.
systemctl --global mask fluidsynth.service
user_runtime="/run/user/$(id -u "$PI_USER")"
if [[ -S "$user_runtime/bus" ]]; then
  sudo -Hu "$PI_USER" env XDG_RUNTIME_DIR="$user_runtime" systemctl --user daemon-reload
  sudo -Hu "$PI_USER" env XDG_RUNTIME_DIR="$user_runtime" systemctl --user stop fluidsynth.service
fi
install -d -m 0755 /etc/pi-ambient-synth
install -d -m 0755 -o "$PI_USER" "$ROOT/state" "$marker_dir"
usermod -aG audio "$PI_USER"

if [[ ! -f "$config_path" ]]; then
  install -m 0644 "$ROOT/deploy/recovery.yaml" "$config_path"
fi
install -m 0644 "$ROOT/deploy/pi-audio-mode-fluidsynth.conf" /etc/pi-ambient-synth/audio-mode.conf
printf 'PI_USER=%q\nINSTALL_DIR=%q\n' "$PI_USER" "$ROOT" >/etc/pi-ambient-synth/install.env
printf '%s\n' "$PI_USER" >/etc/pi-ambient-synth/reseed-user
install -D -m 0755 "$ROOT/scripts/pi_recovery_button_reseed.sh" /usr/local/libexec/pi-ambient-synth/reseed

# systemd escaping for paths in quoted settings and ExecStart arguments.
quote_unit() {
  local value="$1"
  value="${value//\\/\\\\}"
  value="${value//\"/\\\"}"
  value="${value//%/%%}"
  printf '"%s"' "$value"
}

install_unit() {
  local unit="$1" entrypoint="$2" dropin="/etc/systemd/system/$1.d"
  systemctl unmask "$unit"
  install -m 0644 "$ROOT/systemd/$unit" /etc/systemd/system/
  install -d "$dropin"
  cat >"$dropin/recovery.conf" <<UNIT
[Service]
User=$PI_USER
Group=$(id -gn "$PI_USER")
WorkingDirectory=${ROOT//%/%%}
Environment=$(quote_unit "HOME=$pi_home")
Environment=PI_AMBIENT_CONFIG=$config_path
Environment=PI_RECOVERY_MODE=1
ExecStart=
ExecStart=:$(quote_unit "$ROOT/.venv/bin/python") $(quote_unit "$ROOT/$entrypoint")
UNIT
}

install_unit "$midi_unit" scripts/pi_midi_bridge.py
cat >>"/etc/systemd/system/$midi_unit.d/recovery.conf" <<'UNIT'
Environment=PI_MIDI_BACKEND=fluidsynth
Environment=PI_DIRECT_ALSA_KEYS=0
Environment=PI_MIDI_MAIN_THREAD=1
RestartSec=10

[Unit]
StartLimitIntervalSec=0
UNIT

install_unit "$monitor_unit" src/monitor_server.py
systemctl daemon-reload
if (( monitor )); then
  systemctl enable "$monitor_unit"
  systemctl restart "$monitor_unit"
else
  systemctl disable --now "$monitor_unit"
fi
systemctl enable "$midi_unit"
systemctl restart "$midi_unit"

if systemctl is-active --quiet pisugar-server; then
  bash "$ROOT/scripts/setup_recovery_pisugar_button.sh"
else
  echo "PiSugar Power Manager is absent. Install it and register the button as described in RECOVERY.md."
fi

echo "Recovery services installed. Run ./scripts/recovery_validation.sh once the KeyStep is connected."
