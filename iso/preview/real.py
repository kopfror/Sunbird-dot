# Preview the ISO installer here with this computer's real disks, read-only:
# parted needs root, so its output is rebuilt from /sys; main() never runs.
#   python iso/preview/real.py [keys]
import sys, os, json, subprocess, curses
from importlib.machinery import SourceFileLoader
here = os.path.dirname(os.path.abspath(__file__))
m = SourceFileLoader("si", os.path.join(here, "../profile/airootfs/usr/local/bin/sunbird-install")).load_module()
real_sh = m.sh
def fake_parted(dev):
    name = os.path.basename(dev)
    blk = json.loads(subprocess.run(["lsblk", "-J", "-o", "NAME,FSTYPE", dev], capture_output=True, text=True).stdout)
    fs = {c["name"]: c.get("fstype") or "" for c in blk["blockdevices"][0].get("children", [])}
    total = int(open(f"/sys/block/{name}/size").read()) * 512 / 2**20
    parts = []
    for p in sorted(os.listdir(f"/sys/block/{name}")):
        if p.startswith(name) and os.path.exists(f"/sys/block/{name}/{p}/start"):
            st = int(open(f"/sys/block/{name}/{p}/start").read()) * 512 / 2**20
            sz = int(open(f"/sys/block/{name}/{p}/size").read()) * 512 / 2**20
            parts.append((st, sz, {"vfat": "fat32"}.get(fs.get(p, ""), fs.get(p, ""))))
    parts.sort(); out, pos, n = ["BYT;", f"{dev}:{total}MiB:x:512:512:gpt::;"], 0.0, 1
    for st, sz, f in parts:
        if st - pos > 1: out.append(f"1:{pos}MiB:{st}MiB:{st-pos}MiB:free;")
        out.append(f"{n}:{st}MiB:{st+sz}MiB:{sz}MiB:{f}::;"); n += 1; pos = st + sz
    if total - pos > 1: out.append(f"1:{pos}MiB:{total}MiB:{total-pos}MiB:free;")
    return "\n".join(out)
m.sh = lambda *c: fake_parted(c[3]) if c[0] == "parted" else real_sh(*c)
m.online = lambda: True
m.in_window = lambda: False
keys = sys.argv[1] if len(sys.argv) > 1 else ""
def go(scr):
    for k in reversed(keys): curses.unget_wch(k)
    return m.run(scr)
curses.wrapper(go)
