#!/bin/bash
# Reel + niri + Framecraft for Ubuntu 26.04.
# Run as yourself (not with sudo) from inside this folder:   ./install.sh
# It asks for your password once. Safe to run again: it updates what's there.
#   --no-sddm      keep Ubuntu's own sign-in screen (GDM); niri still shows up in its session list
#   --skip-builds  don't rebuild niri / Quickshell / xwayland-satellite / matugen if they're already there
set -euo pipefail

R=$(cd "$(dirname "$0")" && pwd)
NIRI_TAG=v26.04
QS_TAG=v0.3.2
XWS_TAG=v0.8.3
MATUGEN_VER=4.1.0
SRC=$HOME/.cache/reel-build
SDDM=1; SKIP=0
for a in "$@"; do case $a in --no-sddm) SDDM=0;; --skip-builds) SKIP=1;; *) echo "unknown option $a"; exit 1;; esac; done

say()  { printf '\n\033[1;35m==>\033[0m \033[1m%s\033[0m\n' "$*"; }
have() { command -v "$1" >/dev/null 2>&1; }

[ "$(id -u)" = 0 ] && { echo "Run this as yourself, without sudo. It asks for your password when it needs it."; exit 1; }
. /etc/os-release
[ "${ID:-}" = ubuntu ] || [[ "${ID_LIKE:-}" == *ubuntu* ]] || { echo "This script is for Ubuntu (found ${PRETTY_NAME:-unknown})."; exit 1; }
sudo -v
while true; do sudo -n true; sleep 50; kill -0 "$$" 2>/dev/null || exit; done 2>/dev/null &

# ------------------------------------------------------------------ packages
say "Installing packages from Ubuntu"
sudo add-apt-repository -y universe >/dev/null 2>&1 || true
sudo apt-get update -q
RUNTIME=(
  # the session
  hyprlock hypridle swaybg xwayland wl-clipboard cliphist fuzzel grim slurp kitty
  polkit-kde-agent-1 xdg-desktop-portal-gnome xdg-desktop-portal-gtk gnome-keyring
  # what the shell talks to
  pipewire wireplumber brightnessctl playerctl cava network-manager bluez upower power-profiles-daemon
  imagemagick libvips-tools zenity python3 python3-gi libnotify-bin kdeconnect
  # Qt bits the shell and Framecraft load at run time
  qml6-module-qtquick-effects qml6-module-qtquick-shapes qml6-module-qtmultimedia qml6-module-qtquick-controls
  qml6-module-qtquick-layouts qml6-module-qtquick-window qml6-module-qtqml-workerscript qml6-module-qtquick-templates
  qml6-module-qt5compat-graphicaleffects qt6-svg-plugins qt6-image-formats-plugins kimageformat6-plugins qt6-wayland
  ffmpeg mpv
  # fonts Ubuntu does have
  fonts-noto-cjk fonts-noto-color-emoji fonts-jetbrains-mono
)
BUILD=(
  git curl build-essential cmake ninja-build pkg-config clang cargo rustc
  # niri
  libudev-dev libgbm-dev libxkbcommon-dev libegl1-mesa-dev libwayland-dev libinput-dev libdbus-1-dev
  libsystemd-dev libseat-dev libpipewire-0.3-dev libpango1.0-dev libdisplay-info-dev
  # Quickshell
  qt6-base-dev qt6-base-private-dev qt6-declarative-dev qt6-declarative-private-dev qt6-wayland-dev
  qt6-wayland-private-dev qt6-shadertools-dev qt6-svg-dev spirv-tools libjemalloc-dev wayland-protocols
  libdrm-dev libpam0g-dev libpolkit-agent-1-dev libglib2.0-dev libcli11-dev
  # xwayland-satellite
  libxcb1-dev libxcb-cursor-dev libxcb-composite0-dev libxcb-res0-dev
  # Framecraft
  qt6-multimedia-dev qt6-tools-dev libmupdf-dev libmpv-dev libtag-dev libgl-dev
  libjpeg-dev libopenjp2-7-dev libjbig2dec0-dev libharfbuzz-dev libfreetype-dev libgumbo-dev libmujs-dev
)
sudo apt-get install -y "${RUNTIME[@]}" "${BUILD[@]}"

# ------------------------------------------------------------------ things Ubuntu doesn't ship
mkdir -p "$SRC"
fetch() { # repo tag dir
  if [ -d "$SRC/$3/.git" ]; then git -C "$SRC/$3" fetch -q --depth 1 origin tag "$2"; else git clone -q --depth 1 --branch "$2" "$1" "$SRC/$3"; fi
  git -C "$SRC/$3" checkout -q "$2"
}
want() { [ "$SKIP" = 0 ] || ! have "$1"; }

if want niri || ! niri --version 2>/dev/null | grep -q "${NIRI_TAG#v}"; then
  say "Building niri $NIRI_TAG (takes a while the first time)"
  fetch https://github.com/YaLTeR/niri.git "$NIRI_TAG" niri
  (cd "$SRC/niri" && cargo build --release --locked)
  sudo install -Dm755 "$SRC/niri/target/release/niri" /usr/local/bin/niri
  sudo install -Dm755 "$SRC/niri/resources/niri-session" /usr/local/bin/niri-session
  sudo install -Dm644 "$SRC/niri/resources/niri.desktop" /usr/share/wayland-sessions/niri.desktop
  sudo install -Dm644 "$SRC/niri/resources/niri-portals.conf" /usr/share/xdg-desktop-portal/niri-portals.conf
  for u in niri.service niri-shutdown.target; do sudo install -Dm644 "$SRC/niri/resources/$u" "/usr/lib/systemd/user/$u"; done
  sudo sed -i 's|/usr/bin/niri|/usr/local/bin/niri|g' /usr/lib/systemd/user/niri.service
fi

if want qs || ! qs --version 2>/dev/null | grep -q "${QS_TAG#v}"; then
  say "Building Quickshell $QS_TAG"
  fetch https://git.outfoxxed.me/quickshell/quickshell.git "$QS_TAG" quickshell
  cmake -S "$SRC/quickshell" -B "$SRC/quickshell/build" -G Ninja -DCMAKE_BUILD_TYPE=RelWithDebInfo \
        -DCMAKE_INSTALL_PREFIX=/usr/local -DDISTRIBUTOR="reel-setup" -DCRASH_REPORTER=OFF -DX11=OFF -DI3=OFF -DHYPRLAND=OFF
  cmake --build "$SRC/quickshell/build"
  sudo cmake --install "$SRC/quickshell/build"
fi

if want xwayland-satellite; then
  say "Building xwayland-satellite $XWS_TAG (lets X11 apps run)"
  fetch https://github.com/Supreeeme/xwayland-satellite.git "$XWS_TAG" xwayland-satellite
  (cd "$SRC/xwayland-satellite" && cargo build --release --locked)
  sudo install -Dm755 "$SRC/xwayland-satellite/target/release/xwayland-satellite" /usr/local/bin/xwayland-satellite
fi

if want matugen; then
  say "Building matugen $MATUGEN_VER (colours from the wallpaper)"
  cargo install --locked --root "$SRC/cargo" matugen --version "$MATUGEN_VER"
  sudo install -Dm755 "$SRC/cargo/bin/matugen" /usr/local/bin/matugen
fi

# ------------------------------------------------------------------ fonts and cursor
say "Fonts and the Miku cursor"
mkdir -p ~/.local/share/fonts ~/.config/fontconfig/conf.d ~/.icons
cp -r "$R"/fonts/* ~/.local/share/fonts/
cp "$R/fontconfig/40-google-sans.conf" ~/.config/fontconfig/conf.d/
fc-cache -f >/dev/null
rm -rf ~/.icons/miku-cursor-linux; cp -r "$R/cursor/miku-cursor-linux" ~/.icons/
mkdir -p ~/.icons/default
printf '[Icon Theme]\nInherits=miku-cursor-linux\n' > ~/.icons/default/index.theme
if have gsettings; then
  gsettings set org.gnome.desktop.interface font-name 'Google Sans Flex 11' || true
  gsettings set org.gnome.desktop.interface monospace-font-name 'JetBrains Mono 11' || true
  gsettings set org.gnome.desktop.interface cursor-theme 'miku-cursor-linux' || true
  gsettings set org.gnome.desktop.interface cursor-size 24 || true
  gsettings set org.gnome.desktop.interface color-scheme 'prefer-dark' || true
fi

# ------------------------------------------------------------------ configs
say "Putting the shell and niri config in place"
STAMP=$(date +%Y%m%d-%H%M%S)
keep() { if [ -e "$1" ] && [ ! -L "$1" ] && [ ! -e "$1.from-reel-setup" ]; then mv "$1" "$1.before-reel-$STAMP"; echo "  your old $(basename "$1") is now $1.before-reel-$STAMP"; fi; }
fill() { sed "s|@HOME@|$HOME|g" "$1" > "$2"; }

mkdir -p ~/.config/quickshell
keep ~/.config/niri; keep ~/.config/quickshell/reel
mkdir -p ~/.config/niri/generated
touch ~/.config/niri.from-reel-setup
for f in "$R"/niri/*.kdl "$R"/niri/*.conf; do fill "$f" ~/.config/niri/"$(basename "$f")"; done
for f in "$R"/niri/generated/*; do fill "$f" ~/.config/niri/generated/"$(basename "$f")"; done
# Ubuntu keeps the KDE password prompt somewhere else
PK=$(ls /usr/lib/*/libexec/polkit-kde-authentication-agent-1 /usr/libexec/polkit-kde-authentication-agent-1 2>/dev/null | head -1 || true)
[ -n "$PK" ] && sed -i "s|\"/usr/lib/polkit-kde-authentication-agent-1\"|\"$PK\"|" ~/.config/niri/startup.kdl

rm -rf ~/.config/quickshell/reel; cp -r "$R/shell/reel" ~/.config/quickshell/reel
touch ~/.config/quickshell/reel.from-reel-setup
sh ~/.config/quickshell/reel/scripts/night/build.sh

mkdir -p ~/.config/kitty
if [ -f ~/.config/kitty/kitty.conf ] && ! grep -q 'Google Sans Code' ~/.config/kitty/kitty.conf; then cp ~/.config/kitty/kitty.conf ~/.config/kitty/kitty.conf.before-reel-$STAMP; fi
cp "$R/kitty/kitty.conf" ~/.config/kitty/kitty.conf

# Reel's settings and look: only the first time, so later runs don't undo your changes
S=~/.local/state/reel
mkdir -p "$S" ~/Pictures/Wallpapers
cp -n "$R"/wallpapers/* ~/Pictures/Wallpapers/ 2>/dev/null || true
if [ ! -f "$S/settings.json" ]; then
  fill "$R/state/settings.json" "$S/settings.json"
  fill "$R/state/theme.json" "$S/theme.json"
  cp "$R"/state/*.jpg "$R"/state/*.png "$S"/
  python3 ~/.config/quickshell/reel/scripts/apply.py || true
fi

# ------------------------------------------------------------------ Framecraft
say "Building Framecraft"
sh "$R/framecraft/install.sh"

# ------------------------------------------------------------------ sign-in screen
if [ "$SDDM" = 1 ]; then
  say "Reel sign-in screen (SDDM)"
  sudo DEBIAN_FRONTEND=noninteractive apt-get install -y sddm xserver-xorg-core xserver-xorg-input-libinput
  rm -rf ~/.local/share/reel/sddm; mkdir -p ~/.local/share/reel; cp -r "$R/sddm" ~/.local/share/reel/sddm
  sh ~/.local/share/reel/sddm/install.sh
  # make SDDM the sign-in manager instead of GDM
  echo /usr/bin/sddm | sudo tee /etc/X11/default-display-manager >/dev/null
  echo "sddm shared/default-x-display-manager select sddm" | sudo debconf-set-selections
  sudo systemctl disable gdm3 2>/dev/null || true
  sudo systemctl enable sddm
fi

say "Done"
cat <<EOF
Log out (or restart), pick "niri" on the sign-in screen, and Reel starts by itself.
  Super+Return  terminal          Super+E  Framecraft files
  Super+J       quick note        Super+I  settings
  Super+/       all shortcuts (niri's own list)
Old configs that were in the way were renamed to *.before-reel-$STAMP.
To update later: git pull && ./install.sh --skip-builds
EOF
