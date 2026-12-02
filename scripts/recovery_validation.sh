#!/usr/bin/env bash
# Check the live headless setup without stopping the audio service.
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
PY="$ROOT/.venv/bin/python"
unit=pi-ambient-synth-midi.service
export PI_AMBIENT_CONFIG=/etc/pi-ambient-synth/recovery.yaml
export PYTHONPATH="$ROOT/src"

fail() { echo "FAILED_STAGE: $1" >&2; exit 1; }

[[ "$(uname -s)" == Linux ]] || fail not_linux
[[ -x "$PY" && -r "$PI_AMBIENT_CONFIG" ]] || fail recovery_install_missing
systemctl is-enabled --quiet "$unit" || fail midi_unit_not_enabled
systemctl is-active --quiet "$unit" || fail midi_unit_not_active

invocation="$(systemctl show "$unit" --property=InvocationID --value)"
[[ -n "$invocation" ]] || fail midi_invocation_missing
logs="$(sudo journalctl "_SYSTEMD_INVOCATION_ID=$invocation" --no-pager -o cat)"
[[ "$logs" == *"FluidSynth started"* ]] || fail fluidsynth_startup_unconfirmed
echo "OK: FluidSynth started in the current MIDI service invocation"

RECOVERY_INVOCATION="$invocation" "$PY" - "$@" <<'PY'
import argparse
import os
from pathlib import Path

from config_loader import load_config
from midi_controller import load_midi_marker
from pisugar_button import get_button_shell, is_button_enabled

parser = argparse.ArgumentParser()
parser.add_argument("--without-pisugar", action="store_true", help="validate a keyboard-only build")
args = parser.parse_args()
config = load_config()

def fail(stage: str) -> None:
    raise SystemExit(f"FAILED_STAGE: {stage}")

status = load_midi_marker(Path(config["app"]["marker_dir"])) or {}
if status.get("invocation_id") != os.environ["RECOVERY_INVOCATION"]:
    fail("midi_status_missing_for_current_service")
if not (status.get("connected") and status.get("listening") and status.get("port_name")):
    fail("midi_keyboard_not_connected")
print(f"OK: bridge listening on {status['port_name']}")

if not args.without_pisugar:
    kind = config["pisugar"]["reseed_button_kind"]
    if not (
        get_button_shell(kind, config) == "/usr/local/libexec/pi-ambient-synth/reseed"
        and is_button_enabled(kind, config) is True
    ):
        fail("pisugar_button_not_registered")
    print(f"OK: PiSugar {kind}-tap handler confirmed")
PY

for competing_unit in supercollider.service pi-flues-synth.service pi-ambient-autobringup.service pi-ambient-synth-eink.service; do
  if systemctl is-active --quiet "$competing_unit"; then
    fail "${competing_unit%.service}_still_active"
  fi
done

echo "RECOVERY_CHECKS_OK"
echo "Verify actual playback and USB reconnect on the KeyStep."
if [[ "${1:-}" != --without-pisugar ]]; then
  echo "Tap the PiSugar button and play again to verify the physical button."
fi
