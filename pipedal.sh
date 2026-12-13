#!/bin/bash
# pipedal.sh - one script for PiPedal with the 7" DSI touchscreen (fork maarthome/pipedal, branch my_mods).
# Run as the normal user (not root); sudo is used where needed. Nothing starts at boot.
#
# Daily use
#   ./pipedal.sh start         start PiPedal, then the touchscreen kiosk (Chromium + on-screen keyboard)
#   ./pipedal.sh stop          stop the kiosk and PiPedal
#   ./pipedal.sh restart       stop, then start everything
#   ./pipedal.sh status        what is running, what starts at boot, which interface is installed
#   ./pipedal.sh headless      PiPedal without the kiosk, touchscreen off (use http://raspberrypi/)
#   ./pipedal.sh screen-off    stop the kiosk and switch the touchscreen off; PiPedal keeps running
#   ./pipedal.sh screen-on     switch the touchscreen on and start the kiosk again
#
# Install and maintenance
#   ./pipedal.sh install       build and install PiPedal from this repository, set up manual start/stop
#   ./pipedal.sh update        git pull, then rebuild only what changed and install
#   ./pipedal.sh remove        uninstall PiPedal (add --kiosk to remove the kiosk, --purge-data for all presets)
#
# Advanced
#   ./pipedal.sh kiosk start|stop|restart     only the touchscreen kiosk
#   ./pipedal.sh restart-pipedal              only the PiPedal services (the kiosk stays as it is)
#   ./pipedal.sh setup                        (re)do the one-time setup for manual start/stop (part of install)
#   ./pipedal.sh update-kiosk                 rewrite the kiosk service (CHROMIUM_FLAGS="..." adds Chromium options)
#   ./pipedal.sh autostart on|off             start the PiPedal services at boot, or not
set -u

REPO_URL="https://github.com/maarthome/pipedal"
BRANCH="my_mods"
SELF="$(readlink -f "$0")"
HERE="$(dirname "$SELF")"
if [ -z "${PIPEDAL_DIR:-}" ] && [ -d "$HERE/.git" ] && [ -f "$HERE/build-prod.sh" ]; then
  DIR="$HERE"
else
  DIR="${PIPEDAL_DIR:-$HOME/git/maarthome/pipedal}"
fi
UNIT=/etc/systemd/system/pipedal-kiosk.service
AUTOLOGIN=/etc/systemd/system/getty@tty1.service.d/autologin.conf
STATE="$HOME/.pipedal-autostart"
CORE="pipedald.service pipedaladmind.service"
CHROMIUM_FLAGS="${CHROMIUM_FLAGS:-}"

usage() { sed -n '2,24p' "$SELF" | sed 's/^# \{0,1\}//'; }

# ---------------------------------------------------------------- services
# the PiPedal services, without the kiosk service (that one is started last)
units() { systemctl list-unit-files --plain --no-legend 'pipedal*.service' 2>/dev/null | awk '{print $1}' | grep -v '^pipedal-kiosk\.service$'; }

wait_web() {
  for i in $(seq 1 60); do curl -sf -o /dev/null http://localhost/ && return 0; sleep 1; done
  echo "Warning: http://localhost does not answer yet (journalctl -u pipedald -n 40)."; return 1
}
start_services() {
  echo "Starting PiPedal: scanning the LV2 plugins, this takes about 30 seconds..."
  for u in $(units); do
    if echo " $CORE " | grep -q " $u " || systemctl is-enabled --quiet "$u" 2>/dev/null; then sudo systemctl start "$u"; fi
  done
  wait_web && echo "PiPedal web server is up."
}
stop_services() { for u in $(units); do sudo systemctl stop "$u" 2>/dev/null; done; echo "PiPedal stopped."; }

# ---------------------------------------------------------------- kiosk
install_kiosk_unit() {
  sudo tee "$UNIT" >/dev/null <<EOT
[Unit]
Description=PiPedal touchscreen kiosk (X + Chromium)
After=pipedald.service
Conflicts=getty@tty1.service

[Service]
User=$USER
PAMName=login
TTYPath=/dev/tty1
TTYReset=yes
TTYVHangup=yes
TTYVTDisallocate=yes
StandardInput=tty-force
StandardOutput=journal
StandardError=journal
UtmpIdentifier=tty1
UtmpMode=user
ExecStart=/usr/bin/startx $HERE/kiosk-session.sh $CHROMIUM_FLAGS -- -nocursor
ExecStop=-/usr/bin/pkill -TERM -u $USER -x chromium
TimeoutStopSec=8
KillMode=control-group
ExecStopPost=-+/bin/systemctl --no-block start getty@tty1.service
EOT
  sudo systemctl daemon-reload
}
kiosk_running() { systemctl is-active --quiet pipedal-kiosk.service; }
start_kiosk() {
  [ -f "$UNIT" ] || { echo "The kiosk is not set up yet: run  ./pipedal.sh setup"; return 1; }
  if kiosk_running; then echo "Kiosk already running."; else sudo systemctl start pipedal-kiosk.service && echo "Kiosk starting on the touchscreen."; fi
}
stop_kiosk() { [ -f "$UNIT" ] && kiosk_running && sudo systemctl stop pipedal-kiosk.service; echo "Kiosk stopped."; }

# ---------------------------------------------------------------- screen
backlight() {   # backlight on|off; returns 1 when the display has no switchable backlight
  local v=0 found=1 bl; [ "$1" = off ] && v=1
  for bl in /sys/class/backlight/*; do
    [ -e "$bl/bl_power" ] || continue
    echo $v | sudo tee "$bl/bl_power" >/dev/null && found=0
  done
  return $found
}
screen_off() {
  stop_kiosk
  sleep 1
  if backlight off; then echo "Touchscreen off. PiPedal keeps running (http://raspberrypi/)."
  else sudo sh -c 'setterm --blank force --term linux </dev/tty1 >/dev/tty1'
       echo "Console blanked (the backlight of this display cannot be switched from software)."; fi
}
screen_on() {
  backlight on
  sudo sh -c 'setterm --blank poke --term linux </dev/tty1 >/dev/tty1' 2>/dev/null
  echo "Touchscreen on."
}

# ---------------------------------------------------------------- boot behaviour
autostart() {
  case "${1:-}" in
    off) : > "$STATE"
         for u in $(units); do
           if systemctl is-enabled --quiet "$u" 2>/dev/null; then echo "$u" >> "$STATE"; sudo systemctl disable "$u"; fi
         done
         echo "PiPedal does not start at boot." ;;
    on)  if [ -s "$STATE" ]; then for u in $(cat "$STATE"); do sudo systemctl enable "$u"; done
         else for u in $CORE; do sudo systemctl enable "$u"; done; fi
         echo "PiPedal starts at boot (the kiosk does not)." ;;
    *)   echo "usage: ./pipedal.sh autostart on|off"; return 1 ;;
  esac
}
setup() {
  echo "== Kiosk packages"
  sudo apt install -y xserver-xorg xinit x11-xserver-utils chromium \
      openbox onboard at-spi2-core dbus-bin gsettings-desktop-schemas   # window manager + on-screen keyboard
  if [ ! -f "$HOME/.xserverrc" ]; then
    printf '#!/bin/sh\nexec /usr/bin/X -s 0 -dpms -nocursor "$@"\n' > "$HOME/.xserverrc"; chmod +x "$HOME/.xserverrc"
  fi
  echo "== Nothing starts at boot"
  if [ -f "$AUTOLOGIN" ]; then sudo mv "$AUTOLOGIN" "$AUTOLOGIN.off"; sudo systemctl daemon-reload; echo "  console autologin switched off"; fi
  if grep -qs 'exec startx' "$HOME/.bash_profile"; then
    cp "$HOME/.bash_profile" "$HOME/bash_profile.manual.bak"
    sed -i '/exec startx/,/^fi$/d; /SSH_CONNECTION/d' "$HOME/.bash_profile"
    echo "  removed the kiosk start from ~/.bash_profile (backup: ~/bash_profile.manual.bak)"
  fi
  autostart off
  install_kiosk_unit
  sudo systemctl disable pipedal-kiosk.service 2>/dev/null || true
  echo "Setup done. Start with:  ./pipedal.sh start"
}

status() {
  echo "== PiPedal"
  for u in $(units); do printf '  %-26s %-10s at boot: %s\n' "$u" "$(systemctl is-active "$u")" "$(systemctl is-enabled "$u" 2>/dev/null)"; done
  [ -z "$(units)" ] && echo "  not installed (./pipedal.sh install)"
  echo "  web server: http://localhost -> HTTP $(curl -s -o /dev/null -w '%{http_code}' http://localhost/ 2>/dev/null)"
  if [ ! -d /etc/pipedal/react/assets ]; then echo "  interface: not installed"
  elif grep -qs pipedal-toggle-fit /etc/pipedal/react/assets/*.js; then echo "  interface: DSI-customised"
  else echo "  interface: original"; fi
  echo "== Touchscreen"
  if [ ! -f "$UNIT" ]; then echo "  kiosk: not set up (./pipedal.sh setup)"
  else echo "  kiosk: $(systemctl is-active pipedal-kiosk.service), at boot: never"; fi
  local bl; for bl in /sys/class/backlight/*; do
    [ -e "$bl/bl_power" ] && { [ "$(cat "$bl/bl_power")" = 0 ] && echo "  backlight: on" || echo "  backlight: off"; }
  done
  [ -f "$AUTOLOGIN" ] && echo "  WARNING: console autologin is on (./pipedal.sh setup switches it off)"
  return 0
}

# ---------------------------------------------------------------- install / update
install_pipedal() {   # install_pipedal [--continue]
  local CONT=0; [ "${1:-}" = "--continue" ] && CONT=1
  set -eo pipefail
  echo "== 1. Build tools and libraries"
  # The KXStudio repository ships an lv2-dev without /usr/include/lv2.h; prefer Debian's.
  printf 'Package: lv2-dev\nPin: release o=Debian\nPin-Priority: 1001\n' | sudo tee /etc/apt/preferences.d/lv2-dev-debian >/dev/null
  sudo apt update
  sudo apt install -y cmake ninja-build build-essential g++ git nodejs npm curl \
      lv2-dev liblilv-dev libboost-dev libsystemd-dev libasound2-dev uuid-dev \
      authbind libavahi-client-dev libnm-dev libicu-dev libsdbus-c++-dev \
      libzip-dev google-perftools libgoogle-perftools-dev libpipewire-0.3-dev \
      libbz2-dev libssl-dev librsvg2-dev
  sudo apt install -y catch2 || sudo apt install -y catch
  if [ ! -f /usr/include/lv2.h ] || [ -n "$(dpkg -V lv2-dev 2>/dev/null)" ]; then
    echo "LV2 headers are missing or incomplete (KXStudio lv2-dev?). Installing Debian's lv2-dev..."
    local l; for l in /usr/include/lv2/lv2plug.in/ns/ext /usr/include/lv2/lv2plug.in/ns/extensions; do
      [ -L "$l" ] && sudo rm -f "$l"
    done
    local LV2_VER; LV2_VER=$(apt-cache madison lv2-dev | awk -F'|' '/deb.debian.org/ {gsub(/ /,"",$2); print $2; exit}')
    [ -n "$LV2_VER" ] || { echo "ERROR: no Debian lv2-dev version found (apt-cache madison lv2-dev)."; return 1; }
    sudo apt install -y --allow-downgrades "lv2-dev=$LV2_VER"
    if [ ! -f /usr/include/lv2.h ] || [ -n "$(dpkg -V lv2-dev 2>/dev/null)" ]; then
      echo "ERROR: LV2 headers are still broken. Check: dpkg -V lv2-dev ; ls -l /usr/include/lv2.h"; return 1
    fi
  fi
  local NODE_MAJOR; NODE_MAJOR=$(node --version 2>/dev/null | sed 's/^v//; s/\..*//')
  if [ -z "$NODE_MAJOR" ] || [ "$NODE_MAJOR" -lt 22 ]; then
    echo "ERROR: PiPedal needs node.js 22 or later (found: $(node --version 2>/dev/null || echo none))."; return 1
  fi
  local MEM_MB; MEM_MB=$(awk '/MemTotal/ {print int($2/1024)}' /proc/meminfo)
  [ "$MEM_MB" -ge 1800 ] || echo "Warning: only ${MEM_MB} MB RAM; the build may run out of memory (add swap)."

  echo "== 2. Source: $DIR ($BRANCH)"
  if [ -d "$DIR/.git" ]; then
    # npm (node 24+) writes script approvals into vite/package.json; that generated change would block git pull
    if ! git -C "$DIR" diff --quiet -- vite/package.json && \
       [ -z "$(git -C "$DIR" diff -U0 -- vite/package.json | grep '^[-+] ' | grep -v '"esbuild@')" ]; then
      git -C "$DIR" checkout -- vite/package.json
    fi
    git -C "$DIR" fetch origin "$BRANCH"
    git -C "$DIR" checkout "$BRANCH"
    git -C "$DIR" pull --ff-only origin "$BRANCH"
  else
    mkdir -p "$(dirname "$DIR")"
    git clone --recurse-submodules --branch "$BRANCH" "$REPO_URL" "$DIR"
  fi
  cd "$DIR"
  git submodule update --init --recursive

  echo "== 3. Web interface dependencies"
  ./react-config
  if [ "$NODE_MAJOR" -ge 24 ]; then (cd vite && npm approve-scripts esbuild >/dev/null 2>&1) || true; fi

  echo "== 4. Build (a full build takes a long time)"
  if [ $CONT -eq 1 ] && [ -f build/CMakeCache.txt ] && ! grep -q "^CMAKE_HOME_DIRECTORY:INTERNAL=$DIR\$" build/CMakeCache.txt; then
    echo "The build folder was made in another location; doing a full build."; CONT=0
  fi
  if [ $CONT -eq 1 ] && [ -d build ]; then ./build-prod.sh --continue; else ./build-prod.sh; fi

  echo "== 5. Install the package"
  local DEB; DEB=$(ls -t build/pipedal_*.deb 2>/dev/null | head -1 || true)
  [ -n "$DEB" ] || { echo "ERROR: no .deb found in $DIR/build"; return 1; }
  stop_kiosk
  sudo apt-get install -y "./$DEB"

  echo "== 6. Manual start and stop (the package may have switched start at boot back on)"
  setup
  set +eo pipefail
  echo "== Done. Start with:  ./pipedal.sh start"
}

# ---------------------------------------------------------------- remove
remove_pipedal() {   # remove_pipedal [--kiosk] [--purge-data] [-y]
  local KIOSK=0 PURGE=0 YES=0 a u
  for a in "$@"; do
    case "$a" in --kiosk) KIOSK=1 ;; --purge-data) PURGE=1 ;; -y) YES=1 ;;
      *) echo "usage: ./pipedal.sh remove [--kiosk] [--purge-data] [-y]"; return 1 ;; esac
  done
  echo "This will stop PiPedal and remove the pipedal package."
  [ $KIOSK -eq 1 ] && echo "It also removes the kiosk service and any old autologin setup."
  [ $PURGE -eq 1 ] && echo "It also DELETES /etc/pipedal and /var/pipedal (all presets and settings!)."
  if [ $YES -eq 0 ]; then
    read -p "Continue? [y/N] " a; [ "$a" = "y" ] || { echo "Cancelled."; return 0; }
    if [ $PURGE -eq 1 ]; then
      read -p "Really delete ALL PiPedal presets and settings? Type 'delete': " a
      [ "$a" = "delete" ] || { echo "Cancelled."; return 0; }
    fi
  fi
  stop_kiosk
  for u in $(units); do sudo systemctl stop "$u" 2>/dev/null; sudo systemctl disable "$u" 2>/dev/null; done
  if dpkg -s pipedal >/dev/null 2>&1; then
    if [ $PURGE -eq 1 ]; then sudo apt purge -y pipedal; else sudo apt remove -y pipedal; fi
  else echo "The pipedal package is not installed."; fi
  [ $PURGE -eq 1 ] && sudo rm -rf /etc/pipedal /var/pipedal
  if [ $KIOSK -eq 1 ]; then
    sudo rm -f "$UNIT" "$AUTOLOGIN" "$AUTOLOGIN.off"
    sudo rmdir /etc/systemd/system/getty@tty1.service.d 2>/dev/null
    rm -f "$STATE"
    [ -f "$HOME/xserverrc.bak" ] && mv -f "$HOME/xserverrc.bak" "$HOME/.xserverrc"
    [ -f "$HOME/bash_profile.bak" ] && mv -f "$HOME/bash_profile.bak" "$HOME/.bash_profile"
  fi
  sudo systemctl daemon-reload
  echo "Removed. Packages such as chromium and xinit were kept. Reboot to finish: sudo reboot"
}

# ---------------------------------------------------------------- main
main() {
  [ "$(id -u)" -ne 0 ] || { echo "Run as the normal user, not as root."; return 1; }
  case "${1:-}" in
    start)           screen_on >/dev/null; start_services; start_kiosk ;;
    stop)            stop_kiosk; stop_services ;;
    restart)         stop_kiosk; stop_services; sleep 1; screen_on >/dev/null; start_services; start_kiosk ;;
    status)          status ;;
    headless)        start_services; screen_off ;;
    screen-off)      screen_off ;;
    screen-on)       screen_on; systemctl is-active --quiet pipedald.service && start_kiosk ;;
    install)         install_pipedal "${2:-}" ;;
    update)          install_pipedal --continue ;;
    remove)          shift; remove_pipedal "$@" ;;
    kiosk)           case "${2:-}" in start) start_kiosk ;; stop) stop_kiosk ;; restart) stop_kiosk; sleep 1; start_kiosk ;;
                       *) echo "usage: ./pipedal.sh kiosk start|stop|restart"; return 1 ;; esac ;;
    restart-pipedal) stop_services; start_services ;;
    setup)           setup ;;
    update-kiosk)    install_kiosk_unit; echo "Kiosk service updated (extra Chromium flags: ${CHROMIUM_FLAGS:-none})." ;;
    autostart)       autostart "${2:-}" ;;
    *)               usage; return 1 ;;
  esac
}
# all code is in functions and the script ends here, so "update" can safely git-pull a new version of this file
main "$@"; exit $?
