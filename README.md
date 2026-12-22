# reel-setup

My desktop: **niri** + **Reel** (a Quickshell shell) + **Framecraft** (files, PDF editor, pictures/video, music, quick notes), with the sign-in screen, fonts and Miku cursor. Private repo, personal use only.

## New machine (Ubuntu 26.04)

```sh
sudo apt install -y git
gh auth login            # or: git clone with a token, since the repo is private
git clone https://github.com/Neuromancer-dp/reel-setup.git
cd reel-setup
./install.sh             # asks for your password once; first run builds niri, Quickshell, etc.
```

Then log out, choose **niri** on the sign-in screen, and Reel starts by itself.

Options:
- `--no-sddm` keeps Ubuntu's own sign-in screen (GDM); niri is still in its session list.
- `--skip-builds` skips rebuilding niri / Quickshell / xwayland-satellite / matugen when they're already installed.

What it does:
- installs packages from Ubuntu, then builds the things Ubuntu doesn't ship, at the same versions as the main laptop: niri 26.04, Quickshell 0.3.2, xwayland-satellite 0.8.3, matugen 4.1.0 (sources in `~/.cache/reel-build`, programs in `/usr/local`)
- puts the configs in `~/.config/niri`, `~/.config/quickshell/reel`, `~/.config/kitty`; anything already there is renamed to `*.before-reel-<date>` first
- copies Reel's settings and look (only the first time, so a rerun doesn't undo changes made on that machine)
- builds and installs Framecraft into `~/.local`
- installs the Reel sign-in screen and switches GDM to SDDM (undo: `sudo systemctl disable sddm && sudo systemctl enable gdm3`)

## Updating

On the main laptop, after changing things:

```sh
./collect.sh && git add -A && git commit -m "update" && git push
```

On the other machine: `git pull && ./install.sh --skip-builds`

## Not included

- API keys (booru), the KDE Connect pairing and the local model for the Lisa panel: those belong to each machine.
- The full wallpaper folder: only the one in use is here. Copy more into `~/Pictures/Wallpapers`.

## Credits

Mascot pictures: see `shell/reel/assets/mascots/CREDITS.txt` (personal use). Colour schemes: tinted-theming (MIT). Fonts are under their own licences (OFL / MIT files next to them where provided).
