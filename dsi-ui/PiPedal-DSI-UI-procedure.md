# PiPedal on a 7" DSI screen

Procedure: build, install, start and stop PiPedal with the touchscreen interface

# 1. Purpose

This document describes how to build, install and run PiPedal with the customised web interface for the 7-inch DSI touchscreen (800 x 480) on a Raspberry Pi 5 with Raspberry Pi OS Trixie. The customised interface is part of the source in branch my_mods of github.com/maarthome/pipedal (based on PiPedal 2.0.111, kept up to date with upstream), so building that branch gives the touchscreen interface directly. PiPedal and the touchscreen kiosk (Chromium with an on-screen keyboard) are started and stopped by hand; nothing starts at boot.

The small-screen changes apply only when the browser window is shorter than 500 px, so the web interface on a phone or PC is not affected.

Everything is done with one script in the repository root, pipedal.sh. A second file, kiosk-session.sh, is the screen session that the kiosk runs; it is not started by hand.

# 2. Install, start and stop

## Install

```bash
mkdir -p ~/git/maarthome && cd ~/git/maarthome
git clone --recurse-submodules https://github.com/maarthome/pipedal
cd pipedal
./pipedal.sh install
```

pipedal.sh install installs the build tools and libraries, repairs a broken KXStudio lv2-dev if needed, builds PiPedal (about 420 compile steps), installs the .deb package and sets up manual start and stop of the touchscreen kiosk. Node.js 22 or later is required. ./pipedal.sh install --continue resumes an interrupted build.

## Update

```bash
cd ~/git/maarthome/pipedal
./pipedal.sh stop
./pipedal.sh update
```

update pulls the newest my_mods from GitHub, rebuilds only what changed, installs the package and repeats the setup (the package can switch start at boot back on; the setup switches it off again).

## Daily use (nothing starts at boot)

```bash
cd ~/git/maarthome/pipedal
./pipedal.sh start        # PiPedal, then the kiosk on the touchscreen
./pipedal.sh stop         # the kiosk, then PiPedal
./pipedal.sh restart      # stop, then start everything
./pipedal.sh status       # what runs, what starts at boot, which interface is installed
./pipedal.sh headless     # PiPedal without the kiosk, touchscreen off
./pipedal.sh screen-off   # stop the kiosk and switch the touchscreen off; PiPedal keeps running
./pipedal.sh screen-on    # touchscreen on and the kiosk again
```

Starting takes about 30 seconds, because PiPedal scans all LV2 plugins before its web server answers; the kiosk is started after that. The script can be run over SSH. When the kiosk stops, the login prompt returns on the touchscreen.

Without the kiosk, use PiPedal from any browser on the same network: http://raspberrypi.local/ or the IP address of the Pi. On first use choose the audio device in the Settings menu.

## Screen off and headless use

screen-off and headless stop the kiosk, which frees the CPU time and memory that Chromium uses, and switch the backlight off through /sys/class/backlight. If the display offers no switchable backlight, the text console is blanked instead. start and screen-on switch the backlight on again.

## On-screen keyboard

The kiosk runs the on-screen keyboard onboard. It appears when a text or value field is tapped and moves away from that field so it does not cover it ("prevent occlusion"). kiosk-session.sh starts a D-Bus session, the accessibility bus (so the keyboard knows which field has focus), the window manager openbox (so typed keys go to Chromium) and Chromium.

## What the setup does (part of install and update)

- Installs xserver-xorg, xinit, x11-xserver-utils, chromium, openbox, onboard and at-spi2-core; creates ~/.xserverrc (no blanking, no mouse pointer) if it does not exist.

- Disables the PiPedal services at boot (the list is remembered in ~/.pipedal-autostart; ./pipedal.sh autostart on restores it).

- Switches off a console autologin from an earlier autostart kiosk setup, if present, and removes a kiosk start from ~/.bash_profile (backup ~/bash_profile.manual.bak).

- Creates /etc/systemd/system/pipedal-kiosk.service (startx with kiosk-session.sh on tty1). It is never enabled, so it only runs after a start.

## Other commands

```bash
./pipedal.sh kiosk start|stop|restart   # only the touchscreen kiosk
./pipedal.sh restart-pipedal            # only the PiPedal services; the kiosk stays as it is
./pipedal.sh setup                      # redo the setup on its own
./pipedal.sh update-kiosk               # rewrite the kiosk service (stop first)
./pipedal.sh autostart on|off           # PiPedal services at boot
./pipedal.sh remove                     # uninstall PiPedal (--kiosk also removes the kiosk, --purge-data deletes all presets)
```

Extra Chromium options can be written into the kiosk service with CHROMIUM_FLAGS="..." ./pipedal.sh update-kiosk; running update-kiosk without it removes them.

# 3. What the customisation does

## Chain overview (main screen)

- The whole plugin chain is fitted to the screen automatically, both in width and height.

- Plugin frames are twice as large (72 px), with the picture inside enlarged as well; the distance between plugins is shortened to 6 px.

- A single tap on a plugin selects it. A double tap opens its edit screen; on an empty slot it opens the plugin selection window.

- A double tap on the background shows the whole chain again. A two-finger pinch zooms the chain.

- The full-screen button toggles between the whole chain (with the chain name) and a zoom that shows all plugins vertically (width may be cut off).

- The chain name is shown in large yellow letters above the thin line, only in the whole-chain view.

- A bottom strip holds the buttons Add (+), Load, MIDI bindings and Snapshots.

## Plugin edit screen

- Opens full screen; only vertical scrolling.

- Top bar: back arrow, bypass switch, plugin name, info, UI switch, Delete, preset selector and Load, all visible and selectable.

## Snapshots screen

- Full screen with the chain name in yellow at the top (the word Snapshots is removed) and six tiles of equal size.

## Other

- The XRuns / CPU / temperature text no longer blocks touches on the buttons beneath it.

- The mouse pointer is hidden on the kiosk (option -nocursor in ~/.xserverrc).

## Files changed in the PiPedal source (folder vite/src/pipedal)

AppThemed.tsx, JackStatusView.tsx, MainPage.tsx, PedalboardView.tsx, PluginControlView.tsx, SnapshotDialog.tsx, SnapshotPanel.tsx, SplitControlView.tsx.

# 4. Changing the interface

**Procedure:** edit the files in ~/git/maarthome/pipedal/vite/src, then in ~/git/maarthome/pipedal/vite run NODE_OPTIONS=--max-old-space-size=2048 ./build.sh and sudo rm -rf /etc/pipedal/react/assets && sudo cp -r dist/\* /etc/pipedal/react/, test, and commit and push the source with git.

Do not run npm audit fix; it can change package versions and break the build. A rebuild with ./pipedal.sh update also works, but takes longer.

# 5. Troubleshooting

| **Symptom**                                                | **Likely cause**                                                                      | **Action**                                                                                                                                                                                                                                    |
|------------------------------------------------------------|---------------------------------------------------------------------------------------|-----------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------|
| Build error TS6133 (declared but never read)               | A leftover import or constant after an edit.                                          | Remove the unused import or constant named in the message and build again.                                                                                                                                                                    |
| Build is killed or runs out of memory                      | Not enough RAM.                                                                       | Close other programs or add swap, then continue with ./pipedal.sh install --continue.                                                                                                                                                      |
| Screen still shows the old interface                       | Old files cached, or install did not run.                                             | Compare ls /etc/pipedal/react/assets/main-\*.js with curl -s http://localhost/ \| grep -o 'main-\[A-Za-z0-9\_-\]\*\\js'; then reboot.                                                                                                         |
| Source build fails: lv2.h or lv2/log/logger.h not found    | The lv2-dev package comes from the KXStudio repository and has no /usr/include/lv2.h. | Run ./pipedal.sh install (it repairs this), or: sudo rm -f /usr/include/lv2/lv2plug.in/ns/ext /usr/include/lv2/lv2plug.in/ns/extensions, then sudo apt install --allow-downgrades lv2-dev=\<Debian version from apt-cache madison lv2-dev\>. |
| The interface only appears after a reload, or minutes late | Chromium was started before the PiPedal web server was up.                            | Use the current pipedal.sh (git pull): it starts the kiosk last. Then ./pipedal.sh restart.                                                                                                                           |
| Stopping takes 90 seconds                                  | Old kiosk service file without the short stop timeout.                                | ./pipedal.sh update-kiosk, then sudo systemctl reset-failed pipedal-kiosk.                                                                                                                                                                |
| Black screen after start                                  | X or Chromium did not start.                                                          | journalctl -u pipedal-kiosk -n 40 --no-pager shows the reason.                                                                                                                                                                                |
| Web page cannot be reached; log shows "asio listen error ... Permission denied" | The authbind helper lost its owner root and its setuid bit (for example after a chown -R on /usr/lib). | sudo apt install --reinstall authbind, then ./pipedal.sh restart-pipedal. |
| No keyboard appears when a field is tapped | Setup not repeated after the update, or the accessibility bus is missing. | ./pipedal.sh setup, then ./pipedal.sh kiosk restart; otherwise journalctl -u pipedal-kiosk -n 40 --no-pager. |
| git pull refuses: local changes to vite/package.json | npm wrote an esbuild approval into it. | git checkout -- vite/package.json (pipedal.sh update does this by itself). |
| Layout of the DSI screen appears in a PC browser           | The small-screen layout applies to any window shorter than 500 px.                    | Make the browser window taller.                                                                                                                                                                                                               |
| npm install is slow                                        | Slow network.                                                                         | Wait; it can take several minutes.                                                                                                                                                                                                            |

## Known points that are not caused by this customisation

- Plugin graphics that do not refresh while a control is moved also occur in the web interface on a PC, so they originate from PiPedal or the plugin itself.
