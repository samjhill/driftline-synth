#!/usr/bin/env bash
# Register and verify the installed recovery button handler with Power Manager.
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
handler=/usr/local/libexec/pi-ambient-synth/reseed
if [[ ! -x "$handler" || ! -x "$ROOT/.venv/bin/python" ]]; then
  echo "Run install_recovery_mode.sh before registering the button." >&2
  exit 1
fi
if ! systemctl is-active --quiet pisugar-server || [[ ! -S /tmp/pisugar-server.sock ]]; then
  echo "PiSugar Power Manager is not ready. Check its model and socket, then retry." >&2
  exit 1
fi

PI_AMBIENT_CONFIG=/etc/pi-ambient-synth/recovery.yaml PYTHONPATH="$ROOT/src" \
  "$ROOT/.venv/bin/python" - "$handler" <<'PY'
import sys

from config_loader import load_config
from pisugar_button import configure_button_shell, get_button_shell, is_button_enabled

config = load_config()
kind = config["pisugar"]["reseed_button_kind"]
script = sys.argv[1]
if not (
    configure_button_shell(kind, script, config=config)
    and get_button_shell(kind, config) == script
    and is_button_enabled(kind, config) is True
):
    sys.exit("Power Manager did not confirm the button configuration.")
print(f"PiSugar {kind} tap is registered for reseed.")
PY
