#!/bin/sh
# Rebuild the night light helper (needs gcc and wayland, both already installed)
set -e
cd "$(dirname "$0")"
t=$(mktemp -d)
wayland-scanner client-header gamma.xml "$t/gamma.h"
wayland-scanner private-code gamma.xml "$t/gamma.c"
gcc -O2 -Wall -I"$t" -o night night.c "$t/gamma.c" -lwayland-client -lm
rm -r "$t"
