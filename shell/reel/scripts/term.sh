#!/bin/sh
# Your normal kitty config, plus Reel's wallpaper colours on top
C="$HOME/.config/niri/generated/kitty.conf"
if [ -r "$C" ]; then exec kitty --config "$HOME/.config/kitty/kitty.conf" --config "$C" "$@"; fi
exec kitty "$@"
