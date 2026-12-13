#!/bin/bash
# pipedal-screen-off.sh - switch the DSI touchscreen off (backlight), e.g. for headless use.
# Run as the normal user; sudo is used where needed. Switch it on again with pipedal-screen-on.sh.
set -u
done_any=0
for bl in /sys/class/backlight/*; do
  [ -e "$bl/bl_power" ] || continue
  echo 1 | sudo tee "$bl/bl_power" >/dev/null && done_any=1
done
# if the kiosk (X) runs, also let X blank the screen
if pgrep -x Xorg >/dev/null; then
  DISPLAY=:0 XAUTHORITY=$(ls -t /tmp/serverauth.* 2>/dev/null | head -1) xset dpms force off 2>/dev/null && done_any=1
fi
if [ $done_any -eq 1 ]; then
  echo "Screen off."
else
  # no switchable backlight: at least blank the text console
  sudo sh -c 'setterm --blank force --term linux </dev/tty1 >/dev/tty1' && echo "Console blanked (the backlight of this display cannot be switched from software)."
fi
