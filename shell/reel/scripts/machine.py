#!/usr/bin/env python3
"""What computer is this?

  machine.py info              -> JSON about the hardware
  machine.py picture [again]   -> JSON {"path", "screen", "source"}: a cut-out picture of this model

The picture is found once and kept in ~/.cache/reel/machine. Models listed in KNOWN come from the
maker's own spec sheet; others are looked up on Wikimedia Commons. Only the model name is sent.
"""
import glob, json, os, re, subprocess, sys, tempfile, time, urllib.error, urllib.parse, urllib.request

CACHE = os.path.join(os.environ.get("XDG_CACHE_HOME", os.path.expanduser("~/.cache")), "reel", "machine")
UA = {"User-Agent": "Reel-About/1.0"}

# crop: part of the image to keep; outline: the laptop's edge inside that crop;
# screen: left, top, right, bottom of the display, cut open so the wallpaper can show through
KNOWN = {
    r"^CF-?SV1": dict(
        maker="Panasonic", name="Let's note CF-SV1", inch=12.1,
        pdf="https://ap.connect.panasonic.com/sites/default/files/media/document/2023-08/TOUGHBOOK_SV1mk2_Spec_Sheet_-_ASEAN_.pdf",
        image=1, size=[1275, 768], crop=[100, 60, 800, 700], source="Panasonic spec sheet",
        outline=[[67.6, 28], [68.5, 23.5], [71.5, 20.2], [76, 18.8], [632, 18.8], [636.5, 20.2], [639.5, 23.5], [640.4, 28],
                 [641, 411.5], [639.6, 413], [639.6, 429], [642, 434], [653.5, 470], [682.5, 575], [684.3, 581], [684.3, 599.5],
                 [681, 603], [664, 609.5], [36, 609.5], [26, 603], [23, 599.5], [23, 581], [24.8, 575], [55.5, 470],
                 [66.6, 434], [69.4, 429], [69.4, 413], [67.8, 411.5]],
        screen=[83, 50.6, 622.4, 390.2],
        facts=[["Weight", "About 919 g"], ["Drop tested", "From 76 cm"], ["Pressure tested", "100 kgf"], ["Size", "283.5 × 203.8 × 24.5 mm"]],
        ports=[["Thunderbolt", "USB-C, also charges", "usbc"], ["3 × USB-A", "USB 3", "usb"], ["HDMI", "Screens and TVs", "hdmi"],
               ["VGA", "Older projectors", "vga"], ["Ethernet", "Wired network", "lan"], ["SD card", "Full size, SDXC", "sd"], ["Headset", "3.5 mm", "jack"]]),
}


def read(p, d=""):
    try:
        with open(p) as f:
            return f.read().strip()
    except OSError:
        return d


def out(*c):
    try:
        return subprocess.run(c, capture_output=True, text=True, timeout=8).stdout
    except (OSError, subprocess.TimeoutExpired):
        return ""


def dmi(k):
    v = read("/sys/class/dmi/id/" + k)
    return "" if re.search(r"to be filled|default string|system product|^none$|o\.e\.m", v, re.I) else v


def model():
    n = dmi("product_name") or dmi("board_name")
    if dmi("sys_vendor") == "LENOVO":                 # Lenovo keeps the readable name here
        n = dmi("product_version") or n
    return n


def recipe():
    return next((r for k, r in KNOWN.items() if re.search(k, model(), re.I)), None)


def info():
    r = recipe() or {}
    cpu = re.search(r"model name\s*: (.*)", read("/proc/cpuinfo"))
    cpu = re.sub(r"\((R|TM)\)|\bCPU\b|@.*|\d+th Gen", "", cpu[1] if cpu else "")
    cores = len({(read(d + "/physical_package_id"), read(d + "/core_id")) for d in glob.glob("/sys/devices/system/cpu/cpu[0-9]*/topology")})
    gpu = [re.sub(r".*\[(.*?)\].*", r"\1", m) for m in re.findall(r"(?:VGA|3D|Display)[^:]*: (.*?)(?: \(rev.*)?$", out("lspci"), re.M)]
    wifi = re.search(r"Network controller: (.*?)(?: \(rev.*)?$", out("lspci"), re.M)
    root = os.path.basename(out("findmnt", "-no", "SOURCE", "/").strip().split("[")[0])
    disk = re.sub(r"p?\d+$", "", root) if root.startswith(("nvme", "mmc")) else root.rstrip("0123456789")
    s = os.statvfs("/")
    bat = next((b for b in glob.glob("/sys/class/power_supply/BAT*")), None)
    b = {}
    if bat:
        full = float(read(bat + "/energy_full", "") or read(bat + "/charge_full", "0"))
        new = float(read(bat + "/energy_full_design", "") or read(bat + "/charge_full_design", "0"))
        b = dict(health=min(100, round(full / new * 100)) if new else 0, cycles=int(read(bat + "/cycle_count", "0") or 0),
                 wh=round(full / 1e6, 1) if os.path.exists(bat + "/energy_full") else 0)
    born = out("stat", "-c", "%W", "/").strip()
    osr = dict(re.findall(r'^(\w+)="?(.*?)"?$', read("/etc/os-release"), re.M))
    return dict(maker=r.get("maker") or re.sub(r"\b(Corporation|Inc\.?|Ltd\.?|Co\.,?)\b", "", dmi("sys_vendor")).strip(" ,.") or "This computer",
                name=r.get("name") or model() or os.uname().nodename, sku=dmi("product_sku"), inch=r.get("inch", 0),
                facts=r.get("facts", []), ports=r.get("ports", []), host=os.uname().nodename,
                cpu=" ".join(cpu.split()), cores=cores, threads=os.cpu_count(), ghz=int(read("/sys/devices/system/cpu/cpu0/cpufreq/cpuinfo_max_freq", "0")) / 1e6,
                gpu=" + ".join(gpu), wifi=re.sub(r"^Intel Corporation", "Intel", wifi[1]) if wifi else "",
                disk=read(f"/sys/block/{disk}/device/model"), dtotal=s.f_blocks * s.f_frsize / 1e9, dused=(s.f_blocks - s.f_bfree) * s.f_frsize / 1e9,
                battery=b, bios=dmi("bios_version"), biosdate=dmi("bios_date"), up=float(read("/proc/uptime", "0").split()[0]), born=int(born) if born.isdigit() else 0,
                os=osr.get("PRETTY_NAME", "Linux"), kernel=os.uname().release)


def fetch(url, limit=30_000_000):
    with urllib.request.urlopen(urllib.request.Request(url, headers=UA), timeout=25) as r:
        data = r.read(limit + 1)
    if len(data) > limit:
        raise OSError("too big")
    return data


def cut(img, outline, screen):
    from PIL import Image, ImageChops, ImageDraw
    k = 8                                              # draw big, shrink: smooth edges
    m = Image.new("L", (img.width * k, img.height * k), 0)
    d = ImageDraw.Draw(m)
    d.polygon([(x * k, y * k) for x, y in outline], fill=255)
    d.rounded_rectangle([v * k for v in screen], radius=2 * k, fill=0)
    img = img.convert("RGBA")
    img.putalpha(m.resize(img.size, Image.LANCZOS))
    box = img.getbbox()
    w, h = box[2] - box[0], box[3] - box[1]
    return img.crop(box), [(screen[0] - box[0]) / w, (screen[1] - box[1]) / h, (screen[2] - box[0]) / w, (screen[3] - box[1]) / h]


def known(r):
    from PIL import Image
    with tempfile.TemporaryDirectory() as t:
        with open(t + "/s.pdf", "wb") as f:
            f.write(fetch(r["pdf"]))
        subprocess.run(["pdfimages", "-png", "-f", "1", "-l", "1", t + "/s.pdf", t + "/i"], check=True, timeout=20)
        img = Image.open(f"{t}/i-{r['image']:03d}.png").convert("RGB")
        if list(img.size) != r["size"]:
            raise OSError("the spec sheet has changed")
        img, screen = cut(img.crop(r["crop"]), r["outline"], r["screen"])
    return img, screen, r["source"]


def commons():
    """A freely licensed photo whose title names this model."""
    import io
    from PIL import Image, ImageDraw
    name = model()
    keys = [w.lower() for w in re.findall(r"[A-Za-z0-9]+", name) if len(w) > 1]
    if not keys:
        return None
    q = dict(action="query", format="json", generator="search", gsrnamespace=6, gsrlimit=20, gsrsearch=name, prop="imageinfo", iiprop="url|mime", iiurlwidth=1000)
    r = json.loads(fetch("https://commons.wikimedia.org/w/api.php?" + urllib.parse.urlencode(q)))
    if "error" in r:                                   # usually "too busy"
        raise urllib.error.URLError(r["error"].get("code", "error"))
    pages = r.get("query", {}).get("pages", {}).values()
    fit = [p for p in pages if all(k in p["title"].lower() for k in keys) and p["imageinfo"][0]["mime"] in ("image/png", "image/jpeg", "image/webp")]
    if not fit:
        return None
    best = min(fit, key=lambda p: (p["imageinfo"][0]["mime"] != "image/png", p.get("index", 99)))
    img = Image.open(io.BytesIO(fetch(best["imageinfo"][0]["thumburl"]))).convert("RGBA")
    if img.getextrema()[3][0] == 255:                  # no transparency: clear a plain background if there is one
        rgb, (w, h) = img.convert("RGB"), img.size
        cs = [rgb.getpixel(p) for p in ((2, 2), (w - 3, 2), (2, h - 3), (w - 3, h - 3))]
        if max(abs(a - b) for c in cs for a, b in zip(c, cs[0])) < 24:
            key = (255, 0, 254)
            for p in ((2, 2), (w - 3, 2), (2, h - 3), (w - 3, h - 3)):
                ImageDraw.floodfill(rgb, p, key, thresh=30)
            img.putdata([(0, 0, 0, 0) if c == key else a for c, a in zip(rgb.getdata(), img.getdata())])
            img = img.crop(img.getbbox())
    return img, None, "Wikimedia Commons"


def picture(again):
    slug = re.sub(r"\W+", "-", (dmi("sys_vendor") + " " + model()).lower()).strip("-") or "pc"
    f = os.path.join(CACHE, slug + ".json")
    try:
        old = json.load(open(f))
        fresh = os.path.exists(old["path"]) if old["path"] else time.time() - os.path.getmtime(f) < 7 * 86400
        if fresh and not again:
            return old
    except (OSError, ValueError, KeyError):
        pass
    os.makedirs(CACHE, exist_ok=True)
    res = dict(path="", screen=None, source="")
    r = recipe()
    for way in ([lambda: known(r)] if r and "pdf" in r else []) + [commons]:
        try:
            got = way()
        except urllib.error.URLError as e:
            print("picture:", e, file=sys.stderr)
            if not isinstance(e, urllib.error.HTTPError) or e.code == 429 or e.code >= 500:
                return res                             # offline or busy: try again next time
            continue
        except Exception as e:
            print("picture:", e, file=sys.stderr)
            continue
        if got:
            p = os.path.join(CACHE, slug + ".png")
            got[0].save(p)
            res = dict(path=p, screen=got[1], source=got[2])
            break
    with open(f, "w") as h:
        json.dump(res, h)
    return res


print(json.dumps(info() if sys.argv[1] == "info" else picture("again" in sys.argv)))
