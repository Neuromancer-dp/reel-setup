#!/usr/bin/env python3
"""Backend for the Serpantinum gallery (gallery/Gallery.qml).

  gallery.py scan     -> JSON {thumbDir, items: [[path, mtime, size, thumb, state], ...]}  state 0 missing, 1 ready, 2 failed, newest first
  gallery.py thumbs   -> makes missing thumbnails, prints "<thumb>" per finished file,
                         "progress <done> <total>" now and then, and "done" at the end
  gallery.py info P   -> JSON {w, h, size, mtime, format}

Thumbnails are 360px squares (smart-cropped by libvips) with rounded corners
baked in as alpha, so the grid needs no clipping or masks. They are cached in
~/.cache/serpantinum/gallery/thumbs, keyed by path + mtime.
"""
import hashlib, json, os, subprocess, sys, tempfile
from concurrent.futures import ThreadPoolExecutor, as_completed

ROOT = os.path.expanduser(os.environ.get("GALLERY_ROOT", "~/Pictures"))
CACHE = os.path.join(os.environ.get("XDG_CACHE_HOME", os.path.expanduser("~/.cache")),
                     "serpantinum", "gallery", "thumbs")
EXTS = {".png", ".jpg", ".jpeg", ".gif", ".webp", ".heic", ".heif", ".avif",
        ".bmp", ".tif", ".tiff", ".jxl"}
SIZE, RADIUS = 360, 26
ENV = dict(os.environ, VIPS_WARNING="0", G_MESSAGES_DEBUG="")


def walk():
    out = []
    stack = [ROOT]
    while stack:
        d = stack.pop()
        try:
            with os.scandir(d) as it:
                for e in it:
                    if e.name.startswith("."):
                        continue           # hidden files/dirs, manifests, phone .thumbnails
                    if e.is_dir(follow_symlinks=False):
                        stack.append(e.path)
                    elif os.path.splitext(e.name)[1].lower() in EXTS:
                        try:
                            st = e.stat()
                        except OSError:
                            continue
                        if st.st_size > 0:
                            out.append((e.path, st.st_mtime_ns, st.st_size))
        except OSError:
            pass
    out.sort(key=lambda t: t[1], reverse=True)
    return out


def thumb_name(path, mtime_ns):
    return hashlib.sha1(f"{path}\0{mtime_ns}".encode()).hexdigest()[:24] + ".webp"


def scan():
    os.makedirs(CACHE, exist_ok=True)
    have = set(os.listdir(CACHE))
    items = []
    for p, m, s in walk():
        t = thumb_name(p, m)
        items.append([p, m // 1_000_000, s, t, 1 if t in have else (2 if (t + ".fail") in have else 0)])   # 2 = could not read
    print(json.dumps({"thumbDir": CACHE, "root": ROOT, "items": items}, ensure_ascii=False))


_mask = None
def rounded(img):
    from PIL import Image, ImageDraw
    global _mask
    if _mask is None:
        big = Image.new("L", (SIZE * 4, SIZE * 4), 0)
        ImageDraw.Draw(big).rounded_rectangle((0, 0, SIZE * 4 - 1, SIZE * 4 - 1), RADIUS * 4, fill=255)
        _mask = big.resize((SIZE, SIZE), Image.LANCZOS)
    img = img.convert("RGB")
    if img.size != (SIZE, SIZE):
        img = img.resize((SIZE, SIZE), Image.LANCZOS)
    img.putalpha(_mask)
    return img


def make_thumb(path, name):
    from PIL import Image
    dest = os.path.join(CACHE, name)
    fd, tmp = tempfile.mkstemp(suffix=".png", dir=CACHE, prefix=".tmp-")
    os.close(fd)
    try:
        ok = subprocess.run(["vipsthumbnail", path,
                             "-s", f"{SIZE}x{SIZE}", "--smartcrop", "attention", "-o", tmp],
                            stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, env=ENV, timeout=60).returncode == 0
        if not ok:   # odd formats: let ImageMagick try
            ok = subprocess.run(["magick", path + "[0]", "-auto-orient", "-thumbnail", f"{SIZE}x{SIZE}^",
                                 "-gravity", "center", "-extent", f"{SIZE}x{SIZE}", tmp],
                                stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, timeout=60).returncode == 0
        if not ok:
            open(dest + ".fail", "w").close()
            return name, False
        with Image.open(tmp) as im:
            rounded(im).save(dest + ".part", "WEBP", quality=82, method=4)
        os.replace(dest + ".part", dest)
        return name, True
    except Exception:
        open(dest + ".fail", "w").close()
        return name, False
    finally:
        try: os.unlink(tmp)
        except OSError: pass


def thumbs():
    os.makedirs(CACHE, exist_ok=True)
    have = set(os.listdir(CACHE))
    todo = []
    for p, m, s in walk():
        t = thumb_name(p, m)
        if t not in have and (t + ".fail") not in have:
            todo.append((p, t))
    total = len(todo)
    print(f"progress 0 {total}", flush=True)
    workers = max(2, min(6, (os.cpu_count() or 4) - 2))
    done = 0
    with ThreadPoolExecutor(workers) as ex:
        futs = [ex.submit(make_thumb, p, t) for p, t in todo]
        for f in as_completed(futs):
            name, ok = f.result()
            done += 1
            print(name if ok else "fail " + name, flush=True)
            if done % 25 == 0:
                print(f"progress {done} {total}", flush=True)
    print(f"progress {total} {total}\ndone", flush=True)


def info(path):
    st = os.stat(path)
    w = h = 0
    fmt = os.path.splitext(path)[1][1:].upper()
    try:
        r = subprocess.run(["vipsheader", "-f", "width", path], capture_output=True, text=True, env=ENV, timeout=10)
        r2 = subprocess.run(["vipsheader", "-f", "height", path], capture_output=True, text=True, env=ENV, timeout=10)
        w, h = int(r.stdout.strip() or 0), int(r2.stdout.strip() or 0)
    except Exception:
        pass
    print(json.dumps({"path": path, "w": w, "h": h, "size": st.st_size, "mtime": int(st.st_mtime * 1000), "format": fmt}))


if __name__ == "__main__":
    cmd = sys.argv[1] if len(sys.argv) > 1 else "scan"
    if cmd == "scan": scan()
    elif cmd == "thumbs": thumbs()
    elif cmd == "info": info(sys.argv[2])
    else: sys.exit("unknown command")
