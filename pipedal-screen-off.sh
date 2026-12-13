#!/bin/bash
# pipedal-screen-off.sh - headless use: stop the kiosk (Chromium + X, saves CPU and memory)
# and switch the DSI touchscreen backlight off. PiPedal itself keeps running.
# Run as the normal user; sudo is used where needed. Switch it on again with pipedal-screen-on.sh.
set -u
HERE="$(dirname "$(readlink -f "$0")")"
if systemctl is-active --quiet pipedal-kiosk.service; then
  "$HERE/pipedal-run.sh" stop-kiosk
fi
# the login prompt comes back on tty1 when the kiosk stops; give it a moment, then switch off
sleep 1
done_any=0
for bl in /sys/class/backlight/*; do
  [ -e "$bl/bl_power" ] || continue
  echo 1 | sudo tee "$bl/bl_power" >/dev/null && done_any=1
done
if [ $done_any -eq 1 ]; then
  echo "Kiosk stopped, screen off. PiPedal keeps running (http://raspberrypi/)."
else
  # no switchable backlight: at least blank the text console
  sudo sh -c 'setterm --blank force --term linux </dev/tty1 >/dev/tty1' && echo "Console blanked (the backlight of this display cannot be switched from software)."
fi
