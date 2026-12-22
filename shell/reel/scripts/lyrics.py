#!/usr/bin/env python3
"""lyrics.py TITLE ARTIST ALBUM SECONDS -> JSON [[seconds, "line"], ...] from lrclib.net, cached.
Only the song's title, artist, album and length are sent."""
import hashlib, json, os, re, sys, time, urllib.error, urllib.parse, urllib.request

CACHE = os.path.join(os.environ.get("XDG_CACHE_HOME", os.path.expanduser("~/.cache")), "reel", "lyrics")
JUNK = re.compile(r"\s*[\(\[][^\)\]]*\b(official|video|audio|lyrics?|visuali[sz]er|remaster(ed)?|hd|4k|mv|m/v|explicit|live)\b[^\)\]]*[\)\]]", re.I)


def words(s):
    return set(re.findall(r"\w+", s.lower()))


def get(path, **q):
    url = "https://lrclib.net/api/" + path + "?" + urllib.parse.urlencode({k: v for k, v in q.items() if v})
    try:
        with urllib.request.urlopen(urllib.request.Request(url, headers={"User-Agent": "Reel-Lyrics/1.0"}), timeout=12) as r:
            return json.load(r)
    except urllib.error.HTTPError as e:
        if e.code == 404:
            return None
        raise


def parse(lrc):
    out = []
    for line in lrc.splitlines():
        stamps = re.findall(r"\[(\d+):(\d+(?:\.\d+)?)\]", line)
        text = re.sub(r"\[[^\]]*\]|<[^>]*>", "", line).strip()
        out += [[int(m) * 60 + float(s), text] for m, s in stamps]
    return sorted(out)


def find(title, artist, album, secs):
    title = re.sub(r"\s*[|｜].*$", "", JUNK.sub("", title)).strip()
    artist = re.sub(r"\s*-\s*Topic$|VEVO$", "", artist).strip()
    pairs = [(title, artist)]
    m = re.match(r"(.+?)\s+[-–—]\s+(.+)", title)      # videos are often "Artist - Song"
    if m:
        pairs.insert(0, (m[2], m[1]))
    for t, a in pairs:
        t = re.sub(r"\s*[\(\[]?\b(feat|ft)\b\.?.*$", "", t, flags=re.I).strip(' "“”')
        if not t or not a:
            continue
        r = get("get", track_name=t, artist_name=a, album_name=album, duration=int(secs))
        if r and r.get("syncedLyrics"):
            return parse(r["syncedLyrics"])
        ok = [x for x in get("search", track_name=t, artist_name=a) or []
              if x.get("syncedLyrics") and abs((x.get("duration") or 0) - secs) <= 5 and words(t) & words(x["trackName"])]
        if ok:
            return parse(min(ok, key=lambda x: abs(x["duration"] - secs))["syncedLyrics"])
    return []


title, artist, album, secs = sys.argv[1], sys.argv[2], sys.argv[3], float(sys.argv[4])
f = os.path.join(CACHE, hashlib.sha1("\0".join([title, artist, str(int(secs))]).encode()).hexdigest() + ".json")
try:
    old = json.load(open(f))
    if old or time.time() - os.path.getmtime(f) < 7 * 86400:      # look again for missing ones after a week
        print(json.dumps(old))
        sys.exit()
except (OSError, ValueError):
    pass
try:
    res = find(title, artist, album, secs)
except (OSError, ValueError):
    print("[]")                                                 # offline: show none, but don't remember that
    sys.exit()
os.makedirs(CACHE, exist_ok=True)
with open(f, "w") as h:
    json.dump(res, h)
print(json.dumps(res))
