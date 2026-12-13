PiPedal with the 7" DSI touchscreen interface (branch my_mods)
==============================================================

The touchscreen changes are part of the source of this branch (vite/src).
Everything is done with one script in the repository root:

  ./pipedal.sh install      build + install PiPedal, set up manual start/stop
  ./pipedal.sh update       git pull, rebuild what changed, install
  ./pipedal.sh start        start PiPedal and the touchscreen kiosk (with on-screen keyboard)
  ./pipedal.sh stop         stop the kiosk and PiPedal
  ./pipedal.sh status       show what is running
  ./pipedal.sh headless     PiPedal without the kiosk, screen off
  ./pipedal.sh              list of all commands

kiosk-session.sh (also in the root) is the screen session the kiosk runs; it is not started by hand.
Nothing starts at boot. Full description: PiPedal-DSI-UI-procedure.md (or .docx) in this folder.
