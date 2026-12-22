#!/bin/sh
# Run on the laptop where Reel already works: copies the live setup into this folder,
# so the repository always matches what you use. Then commit and push.
set -e
R=$(dirname "$(readlink -f "$0")")
H=$HOME
cd "$R"
rm -rf shell niri kitty fontconfig sddm framecraft state
mkdir -p shell niri/generated kitty fontconfig fonts cursor state wallpapers

# the shell (no caches)
rsync -a --delete --exclude __pycache__ --exclude '*.pyc' --exclude scripts/night/night "$H/.config/quickshell/reel/" shell/reel/

# niri, hyprlock, hypridle: your home path becomes @HOME@ and is put back on install
for f in config.kdl base.kdl binds.kdl startup.kdl hyprlock.conf; do sed "s|$H|@HOME@|g" "$H/.config/niri/$f" > "niri/$f"; done
for f in "$H"/.config/niri/generated/*; do sed "s|$H|@HOME@|g" "$f" > "niri/generated/$(basename "$f")"; done

# kitty: your own settings; colours come from Reel (generated/kitty.conf via term.sh)
grep -v 'serpantinum' "$H/.config/kitty/kitty.conf" > kitty/kitty.conf
cp "$H/.config/fontconfig/conf.d/40-google-sans.conf" fontconfig/

# sign-in screen and Framecraft (source only)
rsync -a --delete "$H/.local/share/reel/sddm/" sddm/
rsync -a --delete --exclude build --exclude .git "$H/framecraft/" framecraft/

# fonts Ubuntu doesn't have
cp /usr/share/fonts/TTF/GoogleSansFlex.ttf fonts/
for f in HackNerdFont-Regular.ttf HackNerdFont-Bold.ttf; do cp "/usr/share/fonts/TTF/$f" fonts/; done
rsync -a "$H/.local/share/fonts/GoogleSansCode" "$H/.local/share/fonts/MochiyPopOne" "$H/.local/share/fonts/ReelThemes" fonts/

# the Miku cursor (personal use; this repository is private)
rsync -a --delete "$H/.icons/miku-cursor-linux/" cursor/miku-cursor-linux/

# Reel's settings, minus things tied to this laptop
python3 -I - "$H/.local/state/reel/settings.json" state/settings.json "$H" <<'PY'
import json, sys
s = json.load(open(sys.argv[1])); home = sys.argv[3]
for k in ("usage", "outputs", "pcPicture", "photoDir", "noteText", "greetName"): s.pop(k, None)
s = json.loads(json.dumps(s).replace(home, "@HOME@"))
json.dump(s, open(sys.argv[2], "w"), indent=1)
PY

# the wallpaper and colours in use, so the first login looks the same
rm -f wallpapers/*
python3 -I - "$H" state <<'PY'
import json, os, shutil, sys
home, out = sys.argv[1], sys.argv[2]; st = home + "/.local/state/reel"
t = json.load(open(st + "/theme.json"))
w = t["wallpaper"]; shutil.copy(w, "wallpapers/")
t["wallpaper"] = "@HOME@/Pictures/Wallpapers/" + os.path.basename(w)
if t.get("picture", "").startswith(st):
    shutil.copy(t["picture"], out); t["picture"] = "@HOME@/.local/state/reel/" + os.path.basename(t["picture"])
elif t.get("picture") == w: t["picture"] = t["wallpaper"]
json.dump(t, open(out + "/theme.json", "w"))
for f in ("blur.jpg", "lock.jpg", "small.png"): shutil.copy(os.path.join(st, f), out)
PY
echo "Collected. Now: git add -A && git commit -m 'update' && git push"
