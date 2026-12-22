#!/usr/bin/env python3
"""Turn Reel's settings.json into niri and hypridle config.

Writes generated/settings.kdl and generated/hypridle.conf, but only after niri
accepts the result, so a bad value can never break the session.
"""
import json, os, re, shutil, subprocess, sys, tempfile

HOME = os.path.expanduser("~")
STATE = os.path.join(os.environ.get("XDG_STATE_HOME", HOME + "/.local/state"), "reel")
GEN = os.environ.get("REEL_GENERATED", HOME + "/.config/niri/generated")
TEST = "REEL_GENERATED" in os.environ
D = dict(gaps=10, corner=16, ring=2, shadows=True, colWidth=0.5, center="never", followMouse=False, tap=True, natural=True,
         dwt=False, padFlat=True, padSpeed=0, padScroll=1, mouseFlat=True, mouseSpeed=0, kbLayout="us", repeatDelay=600,
         repeatRate=25, numlock=True, outputs={"eDP-1": {"scale": 1}}, motion=1,
         idleDim=150, idleLock=300, idleOff=450, idleSleep=600)


def q(s):
    return json.dumps(str(s), ensure_ascii=False)


def niri(c):
    flag = lambda k, name: f"        {name}\n" if c[k] else ""
    prof = lambda k: '        accel-profile "flat"\n' if c[k] else '        accel-profile "adaptive"\n'
    out = "// Written by Reel's Settings window. Change things there, or put your own in config.kdl.\n"
    out += "input {\n    keyboard {\n        xkb {\n            layout " + q(c["kbLayout"]) + "\n        }\n"
    out += f"        repeat-delay {int(c['repeatDelay'])}\n        repeat-rate {int(c['repeatRate'])}\n" + flag("numlock", "numlock") + "    }\n"
    out += "    touchpad {\n" + flag("tap", "tap") + flag("natural", "natural-scroll") + flag("dwt", "dwt") + prof("padFlat")
    out += f"        accel-speed {float(c['padSpeed'])}\n        scroll-factor {float(c['padScroll'])}\n    }}\n"
    out += "    mouse {\n" + prof("mouseFlat") + f"        accel-speed {float(c['mouseSpeed'])}\n    }}\n"
    out += "    warp-mouse-to-focus\n    workspace-auto-back-and-forth\n"
    if c["followMouse"]:
        out += '    focus-follows-mouse max-scroll-amount="10%"\n'
    out += "}\n"
    out += f"layout {{\n    gaps {int(c['gaps'])}\n    center-focused-column {q(c['center'])}\n"
    out += f"    default-column-width {{ proportion {float(c['colWidth'])}; }}\n"
    out += "    focus-ring {\n        " + (f"width {int(c['ring'])}" if c["ring"] else "off") + "\n    }\n"
    if c["shadows"]:
        out += '    shadow {\n        on\n        softness 28\n        spread 2\n        offset x=0 y=8\n        color "#00000059"\n    }\n'
    out += "}\n"
    out += f"window-rule {{\n    geometry-corner-radius {int(c['corner'])}\n    clip-to-geometry true\n}}\n"
    out += "animations {\n    " + ("off" if c["motion"] == 0 else f"slowdown {float(c['motion'])}") + "\n}\n"
    for name, o in c["outputs"].items():
        out += f"output {q(name)} {{\n"
        if o.get("mode"):
            out += f"    mode {q(o['mode'])}\n"
        if o.get("scale"):
            out += f"    scale {float(o['scale'])}\n"
        out += "}\n"
    return out


def idle(c):
    out = "# Written by Reel's Settings window\ngeneral {\n    lock_cmd = ~/.config/quickshell/reel/scripts/lock.sh\n" \
          "    before_sleep_cmd = loginctl lock-session\n    after_sleep_cmd = niri msg action power-on-monitors\n}\n"
    for k, on, off in (("idleDim", "brightnessctl -q -s set 10%", "brightnessctl -q -r"),
                       ("idleLock", "loginctl lock-session", ""),
                       ("idleOff", "niri msg action power-off-monitors", "niri msg action power-on-monitors"),
                       ("idleSleep", "systemctl suspend", "")):
        if c[k] > 0:
            out += f"listener {{\n    timeout = {int(c[k])}\n    on-timeout = {on}\n" + (f"    on-resume = {off}\n" if off else "") + "}\n"
    return out


def put(name, text):
    """Write if different; returns True when it changed."""
    p = os.path.join(GEN, name)
    if os.path.exists(p) and open(p).read() == text:
        return False
    with open(p + ".new", "w") as f:
        f.write(text)
    os.replace(p + ".new", p)
    return True


def main():
    os.makedirs(GEN, exist_ok=True)
    c = dict(D)
    try:
        c.update({k: v for k, v in json.load(open(os.path.join(STATE, "settings.json"))).items() if k in D})
    except FileNotFoundError:
        pass
    if not re.fullmatch(r"[a-z0-9_,()\- ]+", c["kbLayout"]):
        c["kbLayout"] = "us"
    text = niri(c)
    with tempfile.NamedTemporaryFile("w", suffix=".kdl") as f:
        f.write(text)
        f.flush()
        r = subprocess.run(["niri", "validate", "-c", f.name], capture_output=True, text=True)
    if r.returncode:
        sys.exit("niri rejected the new settings, so nothing changed:\n" + r.stderr[-600:])
    put("settings.kdl", text)
    if put("hypridle.conf", idle(c)) and not TEST:
        # only our own instance, only inside niri
        if os.environ.get("NIRI_SOCKET") and shutil.which("hypridle"):
            subprocess.run(["pkill", "-u", str(os.getuid()), "-f", "^hypridle -c .*/niri/"])
            subprocess.Popen(["hypridle", "-c", os.path.join(GEN, "hypridle.conf")], start_new_session=True,
                             stdin=subprocess.DEVNULL, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)


main()
