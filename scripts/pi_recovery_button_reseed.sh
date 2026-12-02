#!/bin/sh
# Installed by root outside the checkout. Write the request as the synth user.
set -eu
IFS= read -r synth_user </etc/pi-ambient-synth/reseed-user
exec /usr/sbin/runuser -u "$synth_user" -- /usr/bin/touch /var/lib/pi-ambient-synth/reseed.request
