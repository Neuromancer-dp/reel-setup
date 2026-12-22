# reel-setup: guide for Claude

This repo recreates the user's desktop from their main laptop (Panasonic Let's note CF-SV1, Manjaro) on another machine (Ubuntu 26.04). **Goal: the niri session must look and behave the same as on the laptop.** When something differs, fix the install so it matches; don't redesign.

Use they/them for the user. They like things playful but very usable, clean and modern, mouse-first apps (arrow keys as an extra), short plain explanations.

## What's here
- `shell/reel/`: Reel, the Quickshell shell (goes to `~/.config/quickshell/reel`, started by niri as `qs -c reel`).
- `niri/`: niri config (`config.kdl` includes `base.kdl`, `binds.kdl`, `generated/settings.kdl`, `generated/colors.kdl`, `startup.kdl`), plus `hyprlock.conf`. `@HOME@` is replaced by the real home on install. `generated/` is normally written by Reel's scripts (`scripts/apply.py` from settings, `scripts/wall.py` from the wallpaper); the copies here are only the starting point.
- `framecraft/`: the user's own app suite (Qt6 C++/QML): Files (Super+E), PDF editor, pictures/video, music (MPRIS, keeps playing with the window closed), quick notes (Super+J). `framecraft/install.sh` builds into `~/.local`.
- `sddm/`: Reel sign-in theme. `sync.sh` copies Reel's colours/picture into it, `install.sh` installs it (sudo).
- `state/`: Reel's settings.json + theme.json + generated pictures, copied to `~/.local/state/reel` only on the first install.
- `fonts/`, `cursor/` (miku-cursor-linux, size 24), `kitty/`, `fontconfig/`, `wallpapers/` (only the wallpaper in use).
- `collect.sh`: run on the laptop to refresh this repo from the live setup. `install.sh`: run on Ubuntu.

## Versions (must match the laptop)
niri 26.04, Quickshell 0.3.2 (Reel uses Quickshell.Networking and Quickshell.Bluetooth, which need 0.3), xwayland-satellite 0.8.3, matugen 4.1.0. Ubuntu has none of them, so install.sh builds them from source into /usr/local (sources in `~/.cache/reel-build`). Laptop has Qt 6.12, Ubuntu 26.04 has Qt 6.10 and mupdf 1.27 (laptop 1.28).

## Known risks: the install was never run end to end
A Docker ubuntu:26.04 run confirmed every apt package name exists; the build stage was never reached. Most likely to need fixing:
1. Framecraft linking mupdf: Ubuntu's libmupdf-dev may be a static `libmupdf.a` needing `libmupdf-third` plus jbig2dec/openjp2/jpeg/freetype/harfbuzz/gumbo/mujs/z, and `-fPIC` for the plug-in. Adjust `framecraft/CMakeLists.txt` to use pkg-config or add the libraries.
2. Qt 6.10 vs 6.12 API differences in Framecraft or Reel.
3. Quickshell cmake option names (`CRASH_REPORTER`, `X11`, `I3`, `HYPRLAND`): check its `CMakeLists.txt` at the tag.
4. SDDM on Ubuntu (replaces GDM, X11 greeter, theme needs QtQuick.Effects + Controls QML modules). `--no-sddm` skips it.
5. Polkit agent path differs on Ubuntu (install.sh rewrites it in `startup.kdl`).
6. Monitor names/scale: `settings.json` "outputs" is stripped; set scale in Reel's Settings (Super+I).

## Checking it's the same
After logging into niri: the bottom strip autohides and reserves no space; the companion walks on it; theme "rose" (rose-pine palette) with Quicksand headings and Google Sans Flex UI font; Miku cursor; petals effect; widgets Battery, Lyrics, Mascot, System on; kitty uses Google Sans Code with Reel's colours (Super+Return runs `scripts/term.sh`); Super+E opens Framecraft; Super+J opens a floating quick note; Super+L locks with hyprlock.
Useful: `niri validate`, `qs -c reel` from a terminal to see QML errors, `qs -c reel ipc call ui state`, `journalctl --user -b`.

## Gotchas learned building it
- QML: property names can't start with a capital; `on<Capital>` names read as signal handlers; `left`/`right`/`top` are FINAL on Item; `Behavior on` inside a Quickshell Singleton crashes; a Repeater inside a Menu adds nothing (use Instantiator).
- Reel hot-reloads when its files change: edit a copy, then swap it in.
- niri flags can't be negated by a later include, so input/shadow settings live only in `generated/settings.kdl`.
- Reel stops mako at start (mako gets D-Bus activated before Reel's notification server).
- Framecraft: mpv must not load a file before its render context exists; OpenGL is forced in main.cpp; `FRAMECRAFT_SILENT=1` makes mpv use no sound device for tests.
- Testing without disturbing the live session: `kwin_wayland --virtual` hosting a nested `niri -c <test config>` under `dbus-run-session` with its own XDG_RUNTIME_DIR/STATE/CACHE; screenshot with grim; leave `startup.kdl` out of the test config (hypridle would dim/suspend the real machine). Stop only processes you started.

## Rules from the user
- Don't change system-wide default apps.
- Personal-use assets (mascots, cursor) stay in this private repo only; never publish them.
- Don't commit or push unless asked. Commit attribution: `Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>`.
- Keys (booru), KDE Connect pairing and the local model for the Lisa panel are per-machine and not in the repo. Never ring or message the real phone when testing the phone panel.
