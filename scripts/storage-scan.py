#!/usr/bin/env python3
# Settings > Storage: what uses the space on "/", split into parts, plus the apps that can be removed and the cache
# that can be cleared.
#   storage-scan.py scan              -> JSON {used, parts:[{key,label,size}], home:[...], apps:[...], cache:[...], ...}
#   storage-scan.py clean-cache NAME  deletes ~/.cache/NAME (only a direct child, never a protected one)
#   storage-scan.py empty-trash       empties ~/.local/share/Trash
# Reads only what the user may read (no password): what it cannot read is counted as "Other".
import json, os, re, shutil, subprocess, sys

HOME = os.path.expanduser("~")
CACHE = os.path.join(HOME, ".cache")
TRASH = os.path.join(HOME, ".local/share/Trash")
# AI models people download once and keep (not throwaway cache): shown as their own part, not cleared with the cache
MODEL_DIRS = [os.path.join(CACHE, "huggingface"), os.path.join(CACHE, "torch"), os.path.join(HOME, ".ollama")]
# Sunbird's own cache (prayer times and the like): never offered for deleting
PROTECTED_CACHE = {"sunbird", "huggingface", "torch"}
# what the desktop needs: never offered for uninstalling
PROTECTED_PKGS = {
    "hyprland", "hyprlock", "hypridle", "hyprsunset", "hyprpolkitagent", "uwsm", "quickshell", "kitty", "sddm",
    "networkmanager", "pipewire", "wireplumber", "easyeffects", "bluez", "upower", "power-profiles-daemon",
    "xdg-desktop-portal-hyprland", "xdg-desktop-portal-gtk", "qt6ct", "nvidia-settings", "systemd",
}


def du(paths):
    """Disk usage in bytes of each path (same file system only; unreadable parts are skipped)."""
    paths = [p for p in paths if os.path.exists(p)]
    if not paths:
        return {}
    r = subprocess.run(["du", "-s", "-B1", "-x", "--"] + paths, capture_output=True, text=True)
    out = {}
    for line in r.stdout.splitlines():
        size, _, path = line.partition("\t")
        out[path] = int(size)
    return out


def children(path):
    try:
        return [os.path.join(path, n) for n in os.listdir(path)]
    except OSError:
        return []


def app_packages():
    """Packages that bring an app to the menu (.desktop files), with the app's name and installed size."""
    owners = {}
    d = "/usr/share/applications"
    files = [os.path.join(d, f) for f in os.listdir(d) if f.endswith(".desktop")] if os.path.isdir(d) else []
    if not files:
        return []
    r = subprocess.run(["pacman", "-Qo", "--"] + files, capture_output=True, text=True)
    for line in r.stdout.splitlines():
        m = re.match(r"(\S+) is owned by (\S+) ", line)
        if m:
            owners.setdefault(m.group(2), []).append(m.group(1))
    apps = []
    for pkg, desk in owners.items():
        if pkg in PROTECTED_PKGS:
            continue
        name = None
        for f in desk:
            try:
                with open(f, encoding="utf-8", errors="ignore") as fh:
                    text = fh.read()
            except OSError:
                continue
            if re.search(r"^NoDisplay=true", text, re.M):
                continue
            m = re.search(r"^Name=(.+)$", text, re.M)
            if m:
                name = m.group(1).strip()
                break
        if name:
            apps.append({"pkg": pkg, "name": name})
    if not apps:
        return []
    r = subprocess.run(["pacman", "-Qi"] + [a["pkg"] for a in apps], capture_output=True, text=True,
                       env={**os.environ, "LC_ALL": "C"})
    sizes, cur = {}, None
    units = {"B": 1, "KiB": 1024, "MiB": 1024 ** 2, "GiB": 1024 ** 3, "TiB": 1024 ** 4}
    for line in r.stdout.splitlines():
        if line.startswith("Name "):
            cur = line.split(":", 1)[1].strip()
        elif line.startswith("Installed Size") and cur:
            v, u = line.split(":", 1)[1].split()
            sizes[cur] = int(float(v) * units.get(u, 1))
    for a in apps:
        a["size"] = sizes.get(a["pkg"], 0)
    return sorted(apps, key=lambda a: -a["size"])


def journal_size():
    r = subprocess.run(["journalctl", "--disk-usage"], capture_output=True, text=True)
    m = re.search(r"take up ([\d.]+)([KMGT]?)", r.stdout)
    if not m:
        return 0
    return int(float(m.group(1)) * {"": 1, "K": 1024, "M": 1024 ** 2, "G": 1024 ** 3, "T": 1024 ** 4}[m.group(2)])


def scan():
    st = os.statvfs("/")
    used = (st.f_blocks - st.f_bfree) * st.f_frsize

    sys_paths = ["/usr", "/etc", "/opt", "/var/lib", "/srv"]
    sizes = du(sys_paths + ["/var/cache", "/var/log", HOME])
    cache_children = du(children(CACHE))
    models = du(MODEL_DIRS)
    trash = du([TRASH]).get(TRASH, 0)
    home_children = du([p for p in children(HOME) if p != CACHE])

    apps = app_packages()
    apps_size = sum(a["size"] for a in apps)
    system = max(0, sum(sizes.get(p, 0) for p in sys_paths) - apps_size)
    models_size = sum(models.values())
    user_cache = sum(v for k, v in cache_children.items() if k not in models)
    pac_cache = du(["/var/cache/pacman/pkg"]).get("/var/cache/pacman/pkg", 0)
    cache_size = user_cache + sizes.get("/var/cache", 0)
    logs = max(journal_size(), sizes.get("/var/log", 0))
    home_total = sizes.get(HOME, 0)
    user_files = max(0, home_total - sum(cache_children.values()) - trash
                     - models.get(os.path.join(HOME, ".ollama"), 0))

    parts = [
        {"key": "system", "label": "System", "size": system},
        {"key": "apps", "label": "Apps", "size": apps_size},
        {"key": "user", "label": "Your files", "size": user_files},
        {"key": "models", "label": "AI models", "size": models_size},
        {"key": "cache", "label": "Cache", "size": cache_size},
        {"key": "logs", "label": "Logs", "size": logs},
        {"key": "trash", "label": "Trash", "size": trash},
    ]
    parts.append({"key": "other", "label": "Other", "size": max(0, used - sum(p["size"] for p in parts))})

    home = sorted(({"name": os.path.basename(k), "size": v} for k, v in home_children.items()
                   if k != os.path.join(HOME, ".ollama") and v > 0), key=lambda x: -x["size"])[:12]
    cache = sorted(({"name": os.path.basename(k), "size": v} for k, v in cache_children.items()
                    if k not in models and os.path.basename(k) not in PROTECTED_CACHE and v > 0),
                   key=lambda x: -x["size"])
    model_list = sorted(({"name": k.replace(HOME, "~"), "size": v} for k, v in models.items() if v > 0),
                        key=lambda x: -x["size"])

    system_list = sorted(({"name": k, "size": sizes.get(k, 0)} for k in sys_paths if sizes.get(k, 0) > 0),
                         key=lambda x: -x["size"])

    return {"used": used, "parts": parts, "system": system_list, "logs": logs, "home": home, "apps": apps, "cache": cache, "models": model_list,
            "pacmanCache": pac_cache, "trash": trash}


def clean_cache(name):
    if not name or "/" in name or name in (".", "..") or name in PROTECTED_CACHE:
        sys.exit("refused: " + name)
    p = os.path.join(CACHE, name)
    if os.path.isdir(p) and not os.path.islink(p):
        shutil.rmtree(p, ignore_errors=True)
    elif os.path.lexists(p):
        os.remove(p)


def empty_trash():
    for sub in ("files", "info", "expunged"):
        d = os.path.join(TRASH, sub)
        for p in children(d):
            if os.path.isdir(p) and not os.path.islink(p):
                shutil.rmtree(p, ignore_errors=True)
            else:
                try:
                    os.remove(p)
                except OSError:
                    pass


if __name__ == "__main__":
    cmd = sys.argv[1] if len(sys.argv) > 1 else "scan"
    if cmd == "scan":
        print(json.dumps(scan()))
    elif cmd == "clean-cache" and len(sys.argv) > 2:
        clean_cache(sys.argv[2])
    elif cmd == "empty-trash":
        empty_trash()
    else:
        sys.exit("usage: storage-scan.py scan | clean-cache NAME | empty-trash")
