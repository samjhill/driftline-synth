#!/usr/bin/env bash
# Validate an actual V4 refresh and keep audio running throughout.
set -euo pipefail
unit=pi-ambient-synth-eink.service

systemctl is-active --quiet pi-ambient-synth-midi.service
[[ -c /dev/spidev0.0 ]] || { echo "SPI device /dev/spidev0.0 is missing." >&2; exit 1; }
if [[ "$(id -u)" -eq 0 ]]; then
  journal=(journalctl)
else
  journal=(sudo journalctl)
fi
invocation="$(systemctl show "$unit" -p InvocationID --value)"
for _ in {1..18}; do
  logs="$("${journal[@]}" "_SYSTEMD_INVOCATION_ID=$invocation" --no-pager -o cat)"
  if [[ "$logs" == *"Displayed patch seed="* ]] && systemctl is-active --quiet "$unit"; then
    echo "EINK_RECOVERY_OK"
    exit 0
  fi
  [[ "$logs" != *"Display update failed"* ]] || break
  sleep 4
done
printf '%s\n' "$logs" >&2
exit 1
