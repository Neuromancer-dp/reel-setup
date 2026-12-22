#!/usr/bin/env python3
"""Prints processor, memory, temperature, network and the busiest apps as JSON every 2 seconds."""
import glob, json, os, signal, time

signal.signal(signal.SIGTERM, lambda *_: os._exit(0))
HZ, CORES = os.sysconf("SC_CLK_TCK"), os.cpu_count()
sensor = next((d + "/temp1_input" for n in ("coretemp", "k10temp", "zenpower", "acpitz") for d in glob.glob("/sys/class/hwmon/*")
               if open(d + "/name").read().strip() == n and os.path.exists(d + "/temp1_input")), None)


def cpu():
    v = list(map(int, open("/proc/stat").readline().split()[1:9]))
    return sum(v), v[3] + v[4]


def procs():
    out = {}
    for p in os.listdir("/proc"):
        if p.isdigit():
            try:
                s = open(f"/proc/{p}/stat").read()
            except OSError:
                continue
            a, b = s.index("("), s.rindex(")")
            f = s[b + 2:].split()
            out[p] = (s[a + 1:b], int(f[11]) + int(f[12]))
    return out


def net():
    down = up = 0
    for l in open("/proc/net/dev").readlines()[2:]:
        n, v = l.split(":")
        if os.path.exists(f"/sys/class/net/{n.strip()}/device"):
            v = v.split()
            down, up = down + int(v[0]), up + int(v[8])
    return down, up


c0, p0, n0, t0 = cpu(), procs(), net(), time.monotonic()
time.sleep(0.6)
while True:
    c1, p1, n1, t1 = cpu(), procs(), net(), time.monotonic()
    dt = t1 - t0
    m = {l.split(":")[0]: int(l.split()[1]) for l in open("/proc/meminfo").readlines()[:5]}
    use = {}
    for p, (name, t) in p1.items():
        if p in p0 and t > p0[p][1]:
            use[name] = use.get(name, 0) + (t - p0[p][1]) / HZ / dt / CORES * 100
    top = sorted(use.items(), key=lambda x: -x[1])[:3]
    print(json.dumps(dict(cpu=1 - (c1[1] - c0[1]) / max(1, c1[0] - c0[0]), mem=1 - m["MemAvailable"] / m["MemTotal"],
                          used=(m["MemTotal"] - m["MemAvailable"]) / 1048576, total=m["MemTotal"] / 1048576,
                          temp=int(open(sensor).read()) / 1000 if sensor else 0,
                          down=(n1[0] - n0[0]) / dt, up=(n1[1] - n0[1]) / dt, top=[[a, round(b, 1)] for a, b in top])), flush=True)
    c0, p0, n0, t0 = c1, p1, n1, t1
    time.sleep(2)
