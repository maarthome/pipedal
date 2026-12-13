#!/bin/bash
# pipedal-screen-on.sh - switch the DSI touchscreen backlight on again and, when PiPedal
# is running, start the kiosk again.
#   pipedal-screen-on.sh --no-kiosk   only the backlight
# Run as the normal user; sudo is used where needed.
set -u
for bl in /sys/class/backlight/*; do
  [ -e "$bl/bl_power" ] || continue
  echo 0 | sudo tee "$bl/bl_power" >/dev/null
done
sudo sh -c 'setterm --blank poke --term linux </dev/tty1 >/dev/tty1' 2>/dev/null
echo "Screen on."
if [ "${1:-}" != "--no-kiosk" ] && systemctl is-active --quiet pipedald.service; then
  "$(dirname "$(readlink -f "$0")")/pipedal-run.sh" start-kiosk
fi
