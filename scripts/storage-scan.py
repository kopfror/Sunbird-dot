#!/usr/bin/env python3
# Settings > Storage: what uses the space on "/", split into parts, plus the apps that can be removed and the cache
# that can be cleared.
#   storage-scan.py scan              -> JSON {used, parts:[{key,label,size}], home:[...], apps:[...], cache:[...], ...}
#   storage-scan.py clean-cache NAME  deletes ~/.cache/NAME (only a direct child, never a protected one)
#   storage-scan.py empty-trash       empties ~/.local/share/Trash
# Reads only what the user may read (no password): what it cannot read is counted as "Other".
import json, os, re, shlex, shutil, subprocess, sys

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
        name = icon = None
        names = {pkg}
        for f in desk:
            names.add(os.path.basename(f)[:-len(".desktop")])
            try:
                with open(f, encoding="utf-8", errors="ignore") as fh:
                    text = fh.read()
            except OSError:
                continue
            for key in ("StartupWMClass", "Exec"):
                m = re.search(r"^%s=(\S+)" % key, text, re.M)
                if m:
                    names.add(os.path.basename(m.group(1)))
            if re.search(r"^NoDisplay=true", text, re.M):
                continue
            m = re.search(r"^Name=(.+)$", text, re.M)
            if m:
                name = m.group(1).strip()
                i = re.search(r"^Icon=(.+)$", text, re.M)       # the app's own icon, shown in Settings
                icon = i.group(1).strip() if i else ""
                break
        if name:
            names.add(name)
            apps.append({"pkg": pkg, "name": name, "icon": icon, "names": names})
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
    data = app_data(apps)
    for a in apps:
        a["size"] = sizes.get(a["pkg"], 0)
        a["data"] = data.get(a["pkg"], 0)
        del a["names"]
    return sorted(apps, key=lambda a: -(a["size"] + a["data"]))


# folders in the home folder that many apps share, or that are the desktop's own: never counted for one app
SHARED_DIRS = {"applications", "icons", "fonts", "themes", "mime", "systemd", "autostart", "pulse", "pipewire",
               "dconf", "gtk-3.0", "gtk-4.0", "flatpak", "keyrings", "sunbird", "quickshell", "hypr", "hyprland",
               "fontconfig", "kservices5", "kio", "gvfs-metadata", "trash", "recently-used.xbel", "user-places.xbel",
               "xdg-desktop-portal", "fish", "nvim", "go", "session", "qt6ct", "menus", "desktop-directories"}


def app_data(apps):
    """What each app keeps in the home folder (settings, downloads, games: Steam's library, Discord's own
    updates), which its package size leaves out. A folder in ~/.config, ~/.local/share, ~/.cache or ~/.var/app
    belongs to an app when it carries one of the app's names (its package, menu entry, window class, program or
    name): the same, or starting with it for names of 5 letters or more when the word goes on (Brave ->
    BraveSoftware; not claude -> claude-cli, another program)."""
    roots = [os.path.join(HOME, d) for d in (".config", ".local/share", ".cache", ".var/app")]
    dirs = []
    for r in roots:
        for p in children(r):
            base = os.path.basename(p)
            if os.path.isdir(p) and not os.path.islink(p) and base.lower() not in SHARED_DIRS:
                dirs.append(p)

    def clean(n):
        n = n.lower()
        n = re.sub(r"\.desktop$", "", n)
        n = re.sub(r"-(bin|git|desktop|stable|browser)$", "", n)
        return n

    owner = {}                              # folder -> package; exact names first, then prefixes
    for exact in (True, False):
        for a in apps:
            keys = set()
            for n in a["names"]:
                for v in (n, n.split(".")[-1]):
                    v = clean(v).replace(" ", "")
                    if len(v) >= 3:
                        keys.add(v)
            for p in dirs:
                if p in owner:
                    continue
                b = os.path.basename(p).lower()
                if (exact and (b in keys or b.split(".")[-1] in keys)) or \
                   (not exact and any(len(k) >= 5 and b.startswith(k) and b[len(k)] not in "-_." for k in keys)):
                    owner[p] = a["pkg"]
    sizes = du(list(owner))
    out = {}
    for p, pkg in owner.items():
        out[pkg] = out.get(pkg, 0) + sizes.get(p, 0)
    return out


# where apps installed by hand live: the folder right under one of these is the app's own
LOCAL_APP_ROOTS = [os.path.join(HOME, d) for d in (".local/opt", "Applications", "opt", "apps", ".local/apps")]
LOCAL_ENTRIES = os.path.join(HOME, ".local", "share", "applications")
SUNBIRD_DIR = os.path.realpath(os.path.join(HOME, ".config", "quickshell"))


def program_of(exec_line):
    """The program a menu entry's Exec runs, as a real path ("env -u X prog %U" -> prog)."""
    try:
        args = shlex.split(exec_line)
    except ValueError:
        return None
    while args and (os.path.basename(args[0]) == "env" or "=" in args[0] or args[0].startswith("-")):
        if args[0] == "-u" and len(args) > 1:
            args = args[1:]
        args = args[1:]
    if not args:
        return None
    prog = args[0] if os.path.isabs(args[0]) else shutil.which(args[0])
    return os.path.realpath(prog) if prog and os.path.exists(prog) else None


def local_apps(pacman_apps):
    """Apps installed by hand in the home folder (an AppImage, a folder in ~/.local/opt, ...) with a menu entry
    there: not pacman's, so pacman's list misses them. Uninstalling one moves its folder to the Trash."""
    known = {a["name"].lower() for a in pacman_apps}
    usr = {f for f in os.listdir("/usr/share/applications")} if os.path.isdir("/usr/share/applications") else set()
    out = []
    for f in sorted(os.listdir(LOCAL_ENTRIES)) if os.path.isdir(LOCAL_ENTRIES) else []:
        path = os.path.join(LOCAL_ENTRIES, f)
        if not f.endswith(".desktop") or f.startswith("sunbird-") or f in usr:
            continue                        # Sunbird's own, or a changed copy of a pacman app's entry
        try:
            with open(path, encoding="utf-8", errors="ignore") as fh:
                text = fh.read()
        except OSError:
            continue
        if re.search(r"^NoDisplay=true", text, re.M):
            continue
        name = re.search(r"^Name=(.+)$", text, re.M)
        ex = re.search(r"^Exec=(.+)$", text, re.M)
        if not name or not ex or name.group(1).strip().lower() in known:
            continue
        prog = program_of(ex.group(1))
        if not prog or prog.startswith(SUNBIRD_DIR) or not prog.startswith(HOME + "/"):
            continue                        # a system program, or one of Sunbird's scripts
        where = None
        for root in LOCAL_APP_ROOTS:
            if prog.startswith(root + "/"):
                where = os.path.join(root, prog[len(root) + 1:].split("/")[0])
                break
        where = where or prog               # a single file somewhere (an AppImage in Downloads, ...)
        icon = re.search(r"^Icon=(.+)$", text, re.M)
        wm = re.search(r"^StartupWMClass=(.+)$", text, re.M)
        names = {f[:-len(".desktop")], name.group(1).strip(), os.path.basename(prog).split(".")[0], os.path.basename(where)}
        if wm:
            names.add(wm.group(1).strip())
        out.append({"pkg": "local:" + f[:-len(".desktop")], "local": True, "name": name.group(1).strip(),
                    "icon": icon.group(1).strip() if icon else "", "names": names, "where": where, "entry": path})
    sizes = du([a["where"] for a in out])
    data = app_data(out)
    for a in out:
        a["size"] = sizes.get(a["where"], 0)
        a["data"] = data.get(a["pkg"], 0)
        a["whereShown"] = a["where"].replace(HOME, "~", 1)
        del a["names"]
    return out


def remove_local(app_id):
    """Moves a hand-installed app (its folder or file, its menu entry, its links in ~/.local/bin) to the Trash."""
    app = next((a for a in local_apps(app_packages()) if a["pkg"] == "local:" + app_id), None)
    if not app:
        sys.exit("refused: no such app")
    where = app["where"]
    if where in (HOME, os.path.join(HOME, ".local")) or where in LOCAL_APP_ROOTS or len(where) <= len(HOME) + 1:
        sys.exit("refused: " + where)
    links = []
    bindir = os.path.join(HOME, ".local", "bin")
    for p in children(bindir):
        if os.path.islink(p) and (os.path.realpath(p) + "/").startswith(where + "/") or os.path.realpath(p) == where:
            links.append(p)
    for p in [where, app["entry"]] + links:
        if os.path.lexists(p):
            r = subprocess.run(["gio", "trash", "--", p], capture_output=True, text=True)
            if r.returncode != 0:
                sys.exit("could not move %s to the Trash: %s" % (p, r.stderr.strip()))
    subprocess.run(["update-desktop-database", "-q", LOCAL_ENTRIES], capture_output=True)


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
    apps_size = sum(a["size"] for a in apps)          # hand-installed apps are in the home folder: Your files
    apps = sorted(apps + local_apps(apps), key=lambda a: -(a["size"] + a["data"]))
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
    elif cmd == "remove-local" and len(sys.argv) > 2:
        remove_local(sys.argv[2])
    else:
        sys.exit("usage: storage-scan.py scan | clean-cache NAME | empty-trash | remove-local ID")
