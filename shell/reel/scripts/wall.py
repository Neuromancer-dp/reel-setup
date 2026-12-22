#!/usr/bin/env python3
"""Reel's wallpaper helper.

  wall.py apply IMG [SCHEME] [dark|light] [HEX or JSON palette] [TINT]
              colours + blurred copies for IMG; writes theme.json last
  wall.py thumbs DIR  JSON list of [path, thumb], making missing thumbnails first
"""
import concurrent.futures as cf, hashlib, json, os, subprocess, sys

HOME = os.path.expanduser("~")
STATE = os.path.join(os.environ.get("XDG_STATE_HOME", HOME + "/.local/state"), "reel")
CACHE = os.path.join(os.environ.get("XDG_CACHE_HOME", HOME + "/.cache"), "reel", "walls")
GEN = os.environ.get("REEL_GENERATED", HOME + "/.config/niri/generated")
QUIET = dict(stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)


def write(path, text):
    with open(path + ".new", "w") as f:
        f.write(text)
    os.replace(path + ".new", path)


def rgb3(h):
    return [int(h[i:i + 2], 16) for i in (1, 3, 5)]


def mix(a, b, t):
    """t of the way from a to b"""
    return "#%02x%02x%02x" % tuple(round(x + (y - x) * t) for x, y in zip(rgb3(a), rgb3(b)))


def light(h):
    r, g, b = [v / 12.92 if v <= 0.04045 else ((v + 0.055) / 1.055) ** 2.4 for v in (x / 255 for x in rgb3(h))]
    return 0.2126 * r + 0.7152 * g + 0.0722 * b


def contrast(a, b):
    a, b = sorted((light(a), light(b)))
    return (b + 0.05) / (a + 0.05)


def readable(c, bg, need):
    """c, nudged to white or black until it can be read on bg"""
    end = max("#ffffff", "#000000", key=lambda e: contrast(e, bg))
    for i in range(21):
        out = mix(c, end, i / 20)
        if contrast(out, bg) >= need:
            return out
    return end


def fixed(p):
    """The colour names matugen gives, from a palette of our own. Returns (colours, 16 terminal colours)"""
    bg, dark = p["bg"], light(p["bg"]) < light(p["fg"])
    hi = mix(bg, p["fg"], 0.18 if dark else 0.10)
    fg = readable(p["fg"], hi, 5.5)
    accent, warm, bad = (readable(p.get(k) or d, bg, 3.2) for k, d in (("accent", fg), ("warm", fg), ("bad", "#ff6b6b" if dark else "#c62f3b")))
    soft = mix(bg, accent, 0.34 if dark else 0.28)

    def ink(on):
        return readable(bg if contrast(bg, on) >= 4.5 else "#101010" if light(on) > 0.2 else "#ffffff", on, 4.5)
    c = {"surface": bg, "background": bg, "surface_container_lowest": mix(bg, "#000000", 0.28) if dark else mix(bg, "#ffffff", 0.4),
         "surface_container": mix(bg, fg, 0.06), "surface_container_high": mix(bg, fg, 0.11 if dark else 0.07), "surface_bright": hi,
         "on_surface": fg, "on_surface_variant": readable(mix(fg, bg, 0.26), hi, 4.2), "outline": readable(mix(fg, bg, 0.42), bg, 3),
         "outline_variant": mix(bg, fg, 0.24), "primary": accent, "on_primary": ink(accent), "primary_container": soft,
         "on_primary_container": readable(mix(fg, accent, 0.2), soft, 5), "tertiary": warm, "on_tertiary": ink(warm), "error": bad, "on_error": ink(bad)}
    ansi = p.get("ansi")
    if not ansi:
        base = ["#ff6b6b", "#7fd88f", "#f0c674", "#7aa8ff", "#d28cf0", "#6fd8d8"] if dark else ["#c62f3b", "#2f8a45", "#a06a00", "#2b62c9", "#9038b0", "#107f86"]
        six = [mix(b, accent, 0.22) for b in base]
        ansi = [mix(bg, fg, 0.16), *six, mix(fg, bg, 0.15), mix(bg, fg, 0.42), *[mix(s, fg, 0.18) for s in six], fg]
    return c, ansi


def tinted(img, c, amount):
    """A copy of the wallpaper pulled towards the palette; amount in percent"""
    lo, hi = sorted((c["surface_container_lowest"], c["on_surface"]), key=light)
    key = hashlib.sha1(f"{img}{os.stat(img).st_mtime_ns}{lo}{hi}{c['primary']}{amount}".encode()).hexdigest()[:12]
    out = os.path.join(STATE, f"tint-{key}.jpg")
    if not os.path.exists(out):
        mid = mix(mix(lo, hi, 0.45), c["primary"], 0.5)
        subprocess.run(["magick", "-define", "jpeg:size=3840x2400", img + "[0]", "-auto-orient", "-resize", "1920x1200^>",
                        "(", "+clone", "-colorspace", "Gray", "-colorspace", "sRGB",
                        "(", "-size", "1x128", f"gradient:{lo}-{mid}", f"gradient:{mid}-{hi}", "-append", ")", "-clut", ")",
                        "-define", f"compose:args={amount}", "-compose", "blend", "-composite", "-quality", "92", out + ".new.jpg"], check=True, **QUIET)
        os.replace(out + ".new.jpg", out)
    return out


def generated(small, scheme, mode, seed):
    r = subprocess.run(["matugen", *(["color", "hex", seed] if seed else ["image", small]), "--dry-run", "-q", "--json", "hex", "-m", mode, "-t", scheme,
                        *([] if seed else ["--source-color-index", "0"])], capture_output=True, text=True)
    return {k: v[mode]["color"] for k, v in json.loads(r.stdout)["colors"].items()}


def apply(img, scheme="scheme-tonal-spot", mode="dark", seed="", tint="0"):
    os.makedirs(STATE, exist_ok=True)
    os.makedirs(GEN, exist_ok=True)
    small = os.path.join(STATE, "small.png")
    subprocess.run(["magick", "-define", "jpeg:size=1280x800", img + "[0]", "-auto-orient", "-thumbnail", "640x400^", small],
                   check=True, **QUIET)
    ansi, picture = [], img
    if seed.startswith("{"):
        colors, ansi = fixed(json.loads(seed))
        if int(tint):
            picture = tinted(img, colors, int(tint))
            subprocess.run(["magick", picture, "-thumbnail", "640x400^", small], check=True, **QUIET)
    else:
        colors = generated(small, scheme, mode, seed)
    blur = os.path.join(STATE, "blur.jpg")
    lock = os.path.join(STATE, "lock.jpg")
    subprocess.run(["magick", small, "-blur", "0x14", "-fill", colors["surface"], "-colorize", "35", blur], check=True, **QUIET)
    subprocess.run(["magick", small, "-blur", "0x7", "-resize", "1920x1200^", "-gravity", "center", "-extent",
                    "1920x1200", "-fill", colors["surface_container_lowest"], "-colorize", "38", lock], check=True, **QUIET)
    c = colors
    write(os.path.join(GEN, "colors.kdl"), f'''// Written by Reel from the wallpaper
layout {{
    focus-ring {{
        active-gradient from="{c['primary']}" to="{c['tertiary']}" angle=45
        inactive-color "{c['outline_variant']}"
    }}
    tab-indicator {{
        active-color "{c['primary']}"
        inactive-color "{c['outline_variant']}"
    }}
    insert-hint {{
        color "{c['primary']}80"
    }}
}}
overview {{
    backdrop-color "{c['surface_container_lowest']}"
}}
''')
    rgb = lambda k: f"rgb({c[k][1:]})"
    write(os.path.join(GEN, "lock-colors.conf"),
          f"$text = {rgb('on_surface')}\n$primary = {rgb('primary')}\n$tertiary = {rgb('tertiary')}\n"
          f"$surface = {rgb('surface_container')}\n$error = {rgb('error')}\n")
    write(os.path.join(GEN, "kitty.conf"),
          f"foreground {c['on_surface']}\nbackground {c['surface']}\ncursor {c['primary']}\n"
          f"selection_background {c['primary_container']}\nselection_foreground {c['on_primary_container']}\n"
          f"url_color {c['tertiary']}\nbackground_opacity 0.82\nwindow_padding_width 14\n"
          + "".join(f"color{i} {v}\n" for i, v in enumerate(ansi)))
    write(os.path.join(STATE, "theme.json"), json.dumps({"wallpaper": img, "picture": picture, "colors": colors}))
    for f in os.listdir(STATE):     # keep only the tinted copy in use
        if f.startswith("tint-") and os.path.join(STATE, f) != picture:
            os.unlink(os.path.join(STATE, f))


def thumb(p):
    st = os.stat(p)
    t = os.path.join(CACHE, hashlib.sha1(f"{p}{st.st_mtime_ns}".encode()).hexdigest() + ".jpg")
    if not os.path.exists(t):
        subprocess.run(["vipsthumbnail", p, "--size", "384x240", "--smartcrop", "attention", "-o", t + "[Q=82]"],
                       timeout=60, **QUIET)
    return [p, t] if os.path.exists(t) else None


def thumbs(d):
    os.makedirs(CACHE, exist_ok=True)
    files = sorted(e.path for e in os.scandir(d)
                   if e.is_file() and e.name.lower().endswith((".jpg", ".jpeg", ".png", ".webp")))
    with cf.ThreadPoolExecutor(4) as ex:
        print(json.dumps([x for x in ex.map(thumb, files) if x]))


if __name__ == "__main__":
    {"apply": apply, "thumbs": thumbs}[sys.argv[1]](*sys.argv[2:])
