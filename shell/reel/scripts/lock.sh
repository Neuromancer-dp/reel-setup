#!/bin/sh
# Lock the screen once, even if several things ask at the same time
pgrep -x -u "$(id -u)" hyprlock >/dev/null || exec hyprlock -c "$HOME/.config/niri/hyprlock.conf"
