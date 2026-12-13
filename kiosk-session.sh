#!/bin/bash
# kiosk-session.sh - the X session of the PiPedal touchscreen kiosk.
# Started by pipedal-kiosk.service (startx); not meant to be run by hand.
#   kiosk-session.sh [extra Chromium flags]
#
# Runs, inside one D-Bus session:
#   - the accessibility bus, so the on-screen keyboard knows which field has focus and where it is
#   - openbox, a minimal window manager, so typed keys go to Chromium and not to the keyboard window
#   - onboard, the on-screen keyboard: it appears when a text or value field is tapped, hides
#     afterwards, and moves away from the field so it never covers it ("prevent occlusion")
#   - Chromium in kiosk mode on http://localhost (when Chromium exits, the session ends)

if [ -z "${DBUS_SESSION_BUS_ADDRESS:-}" ]; then
  exec dbus-run-session -- "$0" "$@"
fi

export ACCESSIBILITY_ENABLED=1 NO_AT_BRIDGE=0

# accessibility, needed for the keyboard to follow the focused field
gsettings set org.gnome.desktop.interface toolkit-accessibility true 2>/dev/null
[ -x /usr/libexec/at-spi-bus-launcher ] && /usr/libexec/at-spi-bus-launcher --launch-immediately &

# on-screen keyboard settings (stored in ~/.config/dconf, set on every start)
gsettings set org.onboard layout "'Compact'"
gsettings set org.onboard theme "'Nightshade'"
gsettings set org.onboard show-status-icon false
gsettings set org.onboard start-minimized true
gsettings set org.onboard.auto-show enabled true
gsettings set org.onboard.auto-show tablet-mode-detection-enabled false
gsettings set org.onboard.auto-show reposition-method-floating "'prevent-occlusion'"
gsettings set org.onboard.window docking-enabled false
gsettings set org.onboard.window force-to-top true
gsettings set org.onboard.window window-decoration false
# full width; it starts in the lower half and moves to the top when the field is down there
gsettings set org.onboard.window.landscape x 0
gsettings set org.onboard.window.landscape y 260
gsettings set org.onboard.window.landscape width 800
gsettings set org.onboard.window.landscape height 220

openbox &
sleep 1
onboard &

exec /usr/bin/chromium --kiosk --no-sandbox --noerrdialogs --disable-infobars --incognito \
     --force-renderer-accessibility "$@" http://localhost
