#!/bin/bash
# pipedal-screen-on.sh - switch the DSI touchscreen on again (backlight).
# Run as the normal user; sudo is used where needed.
set -u
for bl in /sys/class/backlight/*; do
  [ -e "$bl/bl_power" ] || continue
  echo 0 | sudo tee "$bl/bl_power" >/dev/null
done
if pgrep -x Xorg >/dev/null; then
  DISPLAY=:0 XAUTHORITY=$(ls -t /tmp/serverauth.* 2>/dev/null | head -1) xset dpms force on 2>/dev/null
fi
sudo sh -c 'setterm --blank poke --term linux </dev/tty1 >/dev/tty1' 2>/dev/null
echo "Screen on."
