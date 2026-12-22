#!/bin/sh
# Build and install for this user only, no root needed.
# Files are written next to the old ones and then swapped in, so a copy that's running keeps working.
set -e
cd "$(dirname "$0")"
cmake -S . -B build -G Ninja >/dev/null
ninja -C build frame fcpdf frame-pdf fcmedia
put() { install -Dm"$1" "$2" "$3.new" && mv -f "$3.new" "$3"; }
L=~/.local/lib/framecraft
put 755 build/frame ~/.local/bin/frame
put 755 build/frame-pdf $L/frame-pdf
for f in qmldir fcpdf.qmltypes libfcpdf.so; do put 644 build/qml/Framecraft/Pdf/$f $L/qml/Framecraft/Pdf/$f; done
for f in qmldir fcmedia.qmltypes libfcmedia.so; do put 644 build/qml/Framecraft/Media/$f $L/qml/Framecraft/Media/$f; done
for f in data/fonts/*; do put 644 "$f" ~/.local/share/framecraft/fonts/"$(basename "$f")"; done
for d in framecraft framecraft-music framecraft-note; do mkdir -p ~/.local/share/applications; sed "s|@HOME@|$HOME|g" data/$d.desktop > ~/.local/share/applications/$d.desktop.new; mv -f ~/.local/share/applications/$d.desktop.new ~/.local/share/applications/$d.desktop; done
put 644 data/framecraft.svg ~/.local/share/icons/hicolor/scalable/apps/framecraft.svg
update-desktop-database ~/.local/share/applications 2>/dev/null || true
