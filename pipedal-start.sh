#!/bin/bash
# pipedal-start.sh - start PiPedal (services) and the touchscreen kiosk (X + Chromium).
# Nothing starts at boot; this is the way to start it. Run as the normal user.
HERE="$(dirname "$(readlink -f "$0")")"
"$HERE/pipedal-screen-on.sh" --no-kiosk >/dev/null 2>&1   # in case it was switched off
exec "$HERE/pipedal-run.sh" start "$@"
