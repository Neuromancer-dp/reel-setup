#!/bin/sh
# Puts the Reel sign-in screen in place. Run it as yourself: it asks for your password once, for the copy.
# To go back to the old one: sudo rm /etc/sddm.conf.d/99-reel.conf
set -e
[ "$(id -u)" = 0 ] && { echo "Run this without sudo; it asks when it needs to."; exit 1; }
D=$(dirname "$(readlink -f "$0")")
sh "$D/sync.sh"
CUR="$HOME/.icons/miku-cursor-linux"
sudo sh -s "$D/theme" "$CUR" <<'ROOT'
set -e
rm -rf /usr/share/sddm/themes/reel.new
cp -r "$1" /usr/share/sddm/themes/reel.new
chmod -R a+rX /usr/share/sddm/themes/reel.new
rm -rf /usr/share/sddm/themes/reel && mv /usr/share/sddm/themes/reel.new /usr/share/sddm/themes/reel
CURSOR=""
if [ -d "$2" ]; then rm -rf /usr/share/icons/miku-cursor-linux; cp -r "$2" /usr/share/icons/miku-cursor-linux; chmod -R a+rX /usr/share/icons/miku-cursor-linux; CURSOR="CursorTheme=miku-cursor-linux
CursorSize=24"; fi
printf '[Theme]\nCurrent=reel\n%s\n' "$CURSOR" > /etc/sddm.conf.d/99-reel.conf
echo "Done. The new sign-in screen shows next time you log out or start the laptop."
ROOT
