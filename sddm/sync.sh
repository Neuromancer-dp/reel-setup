#!/bin/sh
# Copies Reel's current colours, picture and fonts into the sign-in theme (run as yourself, not root).
set -e
D=$(dirname "$(readlink -f "$0")")
python3 -I - "$D/theme" <<'PY'
import json, os, sys, subprocess
t = sys.argv[1]; st = os.path.expanduser("~/.local/state/reel")
theme = json.load(open(st + "/theme.json")); c = theme.get("colors", {})
try: sets = json.load(open(st + "/settings.json"))
except Exception: sets = {}
pic = theme.get("picture") or theme.get("wallpaper")
if not pic or not os.path.exists(pic): pic = theme.get("wallpaper")
os.makedirs(t + "/assets", exist_ok=True)
# the picture, at most 2560 wide, so the sign-in screen starts fast
subprocess.run(["magick", pic + "[0]", "-auto-orient", "-resize", "2560x2560>", "-strip", "-quality", "90", t + "/assets/background.jpg"], check=True)
head = sets.get("headFont") or ""
fonts = os.path.expanduser("~/.local/share/fonts/ReelThemes")
font_file = ""
if head:
    for f in os.listdir(fonts) if os.path.isdir(fonts) else []:
        if f.lower().startswith(head.lower().replace(" ", "")) and f.endswith(".ttf"):
            font_file = f
            subprocess.run(["cp", os.path.join(fonts, f), t + "/assets/" + f], check=True)
g = lambda k, d: c.get(k, d)
conf = {
    "primary": g("primary", "#ebbcba"), "onPrimary": g("on_primary", "#191724"), "surface": g("surface", "#191724"),
    "raised": g("surface_container_high", "#2f2d3b"), "text": g("on_surface", "#e0def4"), "dim": g("on_surface_variant", "#908caa"),
    "tertiary": g("tertiary", "#c4a7e7"), "error": g("error", "#eb6f92"),
    "font": "Google Sans Flex", "headFont": head, "headFontFile": font_file,
    "effect": {"petals": "petals", "dust": "dust", "none": "none"}.get(sets.get("effect", "petals"), "dust"),
    "clock24": "true" if sets.get("clock24", True) else "false", "glass": str(sets.get("glass", 0.64)),
}
with open(t + "/theme.conf", "w") as f:
    f.write("[General]\n" + "".join(f"{k}={v}\n" for k, v in conf.items()))
print("theme.conf written from Reel's", sets.get("look", "current"), "look")
PY
