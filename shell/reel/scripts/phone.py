#!/usr/bin/env python3
"""Talks to KDE Connect for Reel. Prints one JSON line whenever something changes,
and takes JSON commands on stdin, e.g. {"do": "ring"}. Never starts the daemon by itself."""
import json, os, signal, sys
import gi
gi.require_version("Gio", "2.0")
from gi.repository import Gio, GLib

BUS = "org.kde.kdeconnect"
DEV = BUS + ".device"
bus = Gio.bus_get_sync(Gio.BusType.SESSION)
loop = GLib.MainLoop()
state = {"last": None, "id": None, "timer": 0}


def call(path, iface, method, args=None, wait=True, timeout=4000):
    if not wait:
        bus.call(BUS, path, iface, method, args, None, Gio.DBusCallFlags.NO_AUTO_START, 30000, None, done, method)
        return None
    try:
        return bus.call_sync(BUS, path, iface, method, args, None, Gio.DBusCallFlags.NO_AUTO_START, timeout, None).unpack()
    except GLib.Error:
        return None


def done(b, res, what):
    try:
        b.call_finish(res)
        out = {"done": what}
    except GLib.Error as e:
        out = {"failed": what, "why": e.message[:160]}
    print(json.dumps(out), flush=True)


def props(path, iface):
    r = call(path, "org.freedesktop.DBus.Properties", "GetAll", GLib.Variant("(s)", (iface,)))
    return r[0] if r else {}


def base():
    return "/modules/kdeconnect/devices/" + state["id"]


def look():
    state["timer"] = 0
    r = call("/modules/kdeconnect", BUS + ".daemon", "devices", GLib.Variant("(bb)", (False, True)))
    out = {"running": r is not None, "paired": False}
    best = None
    for i in (r[0] if r else []):
        d = props("/modules/kdeconnect/devices/" + i, DEV)
        if d and (best is None or (d.get("isReachable") and not best[1].get("isReachable"))):
            best = (i, d)
    if best:
        state["id"], d = best
        out.update(paired=True, name=d.get("name", "Phone"), here=bool(d.get("isReachable")), notes=[])
        if out["here"]:
            b = props(base() + "/battery", DEV + ".battery")
            c = props(base() + "/connectivity_report", DEV + ".connectivity_report")
            m = props(base() + "/mprisremote", DEV + ".mprisremote")
            out.update(charge=b.get("charge", -1), charging=b.get("isCharging", False),
                       net=c.get("cellularNetworkType", ""), bars=c.get("cellularNetworkStrength", -1),
                       title=m.get("title", ""), artist=m.get("artist", ""), playing=m.get("isPlaying", False))
            ids = call(base() + "/notifications", DEV + ".notifications", "activeNotifications")
            for n in (ids[0] if ids else [])[:30]:
                p = props(base() + "/notifications/" + n, DEV + ".notifications.notification")
                if p and (p.get("title") or p.get("text") or p.get("ticker")):
                    out["notes"].append(dict(id=n, app=p.get("appName", ""), title=p.get("title", ""),
                                             text=p.get("text", "") or p.get("ticker", ""), icon=p.get("iconPath", ""),
                                             reply=p.get("replyId", ""), closable=p.get("dismissable", False)))
    else:
        state["id"] = None
    line = json.dumps(out)
    if line != state["last"]:
        state["last"] = line
        print(line, flush=True)
    return False


def soon(*_):
    if not state["timer"]:
        state["timer"] = GLib.timeout_add(250, look)


def command(c):
    do = c.get("do")
    if do == "start":
        bus.call("org.freedesktop.DBus", "/org/freedesktop/DBus", "org.freedesktop.DBus", "StartServiceByName",
                 GLib.Variant("(su)", (BUS, 0)), None, 0, 10000, None, done, "start")
        return
    if do == "find":
        call("/modules/kdeconnect", BUS + ".daemon", "forceOnNetworkChange", wait=False)
        return
    if not state["id"]:
        return
    p, s, a = base(), None, None
    if do == "ring":
        s = ("findmyphone", "ring")
    elif do == "clipboard":
        s = ("clipboard", "sendClipboard")
    elif do == "browse":
        s = ("sftp", "startBrowsing")
    elif do == "files":
        s, a = ("share", "shareUrls"), GLib.Variant("(as)", ([Gio.File.new_for_path(f).get_uri() for f in c["paths"]],))
    elif do == "media":
        s, a = ("mprisremote", "sendAction"), GLib.Variant("(s)", (c["action"],))
    elif do == "reply":
        s, a = ("notifications", "sendReply"), GLib.Variant("(ss)", (c["id"], c["text"]))
    elif do == "dismiss":
        call(p + "/notifications/" + c["id"], DEV + ".notifications.notification", "dismiss", wait=False)
        return
    if s:
        call(p + "/" + s[0], DEV + "." + s[0], s[1], a, wait=False)


def stdin(ch, cond):
    line = sys.stdin.readline()
    if not line:
        loop.quit()
        return False
    try:
        command(json.loads(line))
    except (ValueError, KeyError) as e:
        print(json.dumps({"failed": "command", "why": str(e)}), flush=True)
    return True


signal.signal(signal.SIGTERM, lambda *_: os._exit(0))
bus.signal_subscribe(BUS, None, None, None, None, 0, soon)
Gio.bus_watch_name_on_connection(bus, BUS, 0, soon, soon)
GLib.io_add_watch(sys.stdin.fileno(), GLib.IO_IN | GLib.IO_HUP, stdin)
GLib.timeout_add_seconds(60, lambda: soon() or True)
loop.run()
