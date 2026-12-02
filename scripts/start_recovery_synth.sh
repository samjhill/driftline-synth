#!/usr/bin/env bash
# Restart recovery audio and show the current service status.
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
unit=pi-ambient-synth-midi.service

sudo systemctl restart "$unit"
systemctl status "$unit" --no-pager
echo "After the keyboard connects, run $ROOT/scripts/recovery_validation.sh."
