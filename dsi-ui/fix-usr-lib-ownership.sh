#!/bin/bash
# fix-usr-lib-ownership.sh - one-time repair: system files under /usr/lib are owned by a
# normal user instead of root (for example after a "sudo chown -R" that hit /usr/lib).
# That breaks setuid helpers such as authbind (PiPedal's web server), Xorg.wrap, the D-Bus
# activation helper and polkit, and lets the user change system libraries without sudo.
#
# What it does:
#   1. shows which system folders are owned by the user (nothing is changed yet)
#   2. after confirmation: gives /usr/lib back to root:root
#   3. reinstalls every package that has files in /usr/lib, which restores the exact
#      owners, groups and setuid bits (takes 1-3 hours; run it in tmux)
#   4. checks the important setuid helpers
#
# Run as the normal user:  bash dsi-ui/fix-usr-lib-ownership.sh
# Progress log: ~/fix-usr-lib.log   Packages that could not be reinstalled: ~/reinstall-failed.txt
set -u
U="${SUDO_USER:-$USER}"
[ "$(id -u)" -ne 0 ] || { echo "Run as the normal user, not as root."; exit 1; }
LOG="$HOME/fix-usr-lib.log"; FAILED="$HOME/reinstall-failed.txt"; LIST="$HOME/usrlib-packages.txt"

echo "== 1. System files owned by '$U' (not counting /usr/local, /var/pipedal and home folders)"
sudo find /usr /etc /var /opt -xdev -user "$U" \
     -not -path '/usr/local/*' -not -path '/var/pipedal/*' -not -path '/home/*' 2>/dev/null \
  | awk -F/ '{print "/"$2"/"$3}' | sort | uniq -c | sort -rn | head -20
OTHER=$(sudo find /usr /etc /var /opt -xdev -user "$U" -not -path '/usr/lib/*' -not -path '/usr/lib' \
     -not -path '/usr/local/*' -not -path '/var/pipedal/*' -not -path '/home/*' 2>/dev/null | wc -l)
if [ "$OTHER" -gt 0 ]; then
  echo
  echo "Note: $OTHER files OUTSIDE /usr/lib are also owned by '$U' (see the list above)."
  echo "This script only repairs /usr/lib. Check those folders before you go on."
fi
echo
if [ -z "${TMUX:-}" ]; then
  echo "Tip: run this inside tmux (sudo apt install tmux; tmux), so it keeps going if SSH drops."
fi
read -p "Give /usr/lib back to root and reinstall its packages (1-3 hours)? [y/N] " a
[ "$a" = "y" ] || { echo "Cancelled. Nothing was changed."; exit 0; }

echo "== 2. /usr/lib -> root:root"
sudo chown -R root:root /usr/lib

echo "== 3. Reinstalling the packages with files in /usr/lib"
grep -l '^/usr/lib/' /var/lib/dpkg/info/*.list | xargs -n1 basename \
  | sed 's/\.list$//' | sort -u > "$LIST"
n=$(wc -l < "$LIST"); i=0; : > "$FAILED"
echo "$n packages; log: $LOG"
sudo apt-get update >/dev/null 2>&1
while read -r p; do
  i=$((i+1)); echo "[$i/$n] $p" | tee -a "$LOG"
  sudo -v
  if ! sudo DEBIAN_FRONTEND=noninteractive apt-get install -y --reinstall \
        -o Dpkg::Options::=--force-confold "$p" >>"$LOG" 2>&1 </dev/null; then
    echo "$p" >> "$FAILED"
  fi
done < "$LIST"

echo "== 4. Check"
for f in /usr/lib/authbind/helper /usr/lib/xorg/Xorg.wrap /usr/lib/dbus-1.0/dbus-daemon-launch-helper \
         /usr/lib/polkit-1/polkit-agent-helper-1 /usr/lib/openssh/ssh-keysign; do
  [ -e "$f" ] && ls -l "$f"
done
left=$(sudo find /usr/lib -user "$U" 2>/dev/null | wc -l)
echo "Files in /usr/lib still owned by '$U': $left"
if [ -s "$FAILED" ]; then
  echo "Could not be reinstalled from a repository ($(wc -l < "$FAILED")), see $FAILED."
  echo "Their files now belong to root, which is right in almost all cases."
  echo "PiPedal itself: in the repository folder run  sudo apt-get install --reinstall ./build/pipedal_*.deb"
fi
echo "Done. Reboot:  sudo reboot"
