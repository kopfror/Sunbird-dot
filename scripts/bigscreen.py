#!/usr/bin/env python3
"""Big screen mode (Steam Big Picture on the Copilot key, scripts/big-picture.sh; Settings > Big screen mode).

  bigscreen.py enter     before Big Picture opens
  bigscreen.py leave     after it closed: everything back as it was
  bigscreen.py recover   at login: wake anything an older version froze before a crash or power loss
  bigscreen.py status    "on" or "off"

While it is on, only two workspaces are in use: Big Picture's (the main screen's current one) and one for the
apps the user allowed (Settings > Big screen mode > Allowed apps): the second screen's current workspace, or,
with one screen, another workspace next to Big Picture's. Every other app is closed when it starts, windows and
tray apps alike: asked to quit first (a browser keeps its tabs), forced a few seconds later, so their memory is
free for the game. They are not opened again after. Before the first time, the user is warned and agrees
(modules/bigscreen/BigScreenWarning.qml; "Don't show this again" skips it from then on). Always allowed, without
being listed: Sunbird's own windows (Settings), Steam with its games, EasyEffects. Sunbird's helpers that do
nothing for a game stop until it ends (the crash watcher, the floating-window clamp, the clipboard history, the
idle timer); system services stay (Bluetooth, network, sound).

  bigscreen.py preview   the apps it would close now, as JSON (for the warning)
"""
import json
import os
import re
import signal
import subprocess
import sys

HOME = os.path.expanduser("~")
RUN = os.environ.get("XDG_RUNTIME_DIR", "/tmp")
STATE = os.path.join(RUN, "sunbird-bigscreen.json")
# kept on disk too, so a crash or power loss while frozen can be undone at the next login
STATE_DISK = os.path.join(os.environ.get("XDG_CACHE_HOME", os.path.join(HOME, ".cache")), "sunbird", "bigscreen.json")
CONFIG = os.path.join(os.environ.get("XDG_CONFIG_HOME", os.path.join(HOME, ".config")), "sunbird", "config.json")
HIDDEN = "special:bigscreen"

# windows that are always allowed (never listed in Settings)
ALWAYS_CLASSES = re.compile(r"^(org\.quickshell|steam|steam_app_\d+|gamescope|steamwebhelper)$", re.I)
# processes never frozen, whatever window tree they sit in
PROTECTED = {"Hyprland", "Xwayland", "qs", "quickshell", "pipewire", "pipewire-pulse", "wireplumber",
             "easyeffects", "dbus-broker", "dbus-daemon", "systemd", "xdg-desktop-portal",
             "xdg-desktop-portal-hyprland", "xdg-desktop-portal-gtk", "steam", "steamwebhelper", "gamescope"}
# Sunbird's own helpers stopped while it is on: (name, how to find it in a command line)
HELPERS = [
    ("float-clamp", re.compile(r"sunbird/scripts/float-clamp\.py")),
    ("cliphist", re.compile(r"wl-paste --type (text|image) --watch cliphist")),
    ("idle", re.compile(r"(^|/)hypridle( |$)")),
]
WATCH_UNIT = "sunbird-assistant-watch.service"


def sh(*args, timeout=5):
    try:
        return subprocess.run(list(args), capture_output=True, text=True, timeout=timeout).stdout
    except Exception:
        return ""


def hypr(what):
    try:
        return json.loads(sh("hyprctl", what, "-j") or "null")
    except ValueError:
        return None


def dispatch(lua):
    sh("hyprctl", "dispatch", lua)


def move(address, workspace):
    dispatch('hl.dsp.window.move({ workspace = "%s", follow = false, window = "address:%s" })' % (workspace, address))


def main_monitor(monitors):
    """Settings > Display > Main screen; by default the laptop's own, else the first."""
    try:
        with open(CONFIG) as f:
            want = (json.load(f).get("display") or {}).get("primary") or ""
    except (OSError, ValueError):
        want = ""
    chosen = [m for m in monitors if want and m.get("name") == want]
    laptop = [m for m in monitors if re.match(r"^(eDP|LVDS|DSI)", m.get("name", ""))]
    return (chosen or laptop or sorted(monitors, key=lambda m: m["id"]))[0]


# ---- the allowed apps --------------------------------------------------------------------------------------

def allowed_entries():
    try:
        with open(CONFIG) as f:
            entries = (json.load(f).get("bigScreen") or {}).get("allowed") or []
        return [e for e in entries if isinstance(e, dict)]
    except (OSError, ValueError):
        return []


def names_of(entry):
    """The names a window of this app can carry as its class, lowercased."""
    out = set()
    for key in ("id", "wmclass", "exec"):
        v = str(entry.get(key) or "").strip().lower()
        if not v:
            continue
        v = os.path.basename(v.split()[0]) if key == "exec" else v
        v = re.sub(r"\.desktop$", "", v)
        out.add(v)
        out.add(v.split(".")[-1])          # com.anthropic.Claude -> claude
    out.discard("")
    return out


def is_allowed(client, allowed_names):
    for cls in (client.get("class") or "", client.get("initialClass") or ""):
        c = cls.lower()
        if not c:
            continue
        if ALWAYS_CLASSES.match(c):
            return True
        if c in allowed_names or c.split(".")[-1] in allowed_names:
            return True
    return False


# ---- processes ---------------------------------------------------------------------------------------------

def proc_info(pid):
    """(name, parent, start time) of a process, or None when it is gone."""
    try:
        with open("/proc/%d/stat" % pid) as f:
            s = f.read()
        name = s[s.index("(") + 1:s.rindex(")")]
        rest = s[s.rindex(")") + 2:].split()
        return name, int(rest[1]), rest[19]
    except (OSError, ValueError, IndexError):
        return None


def children_map():
    kids = {}
    for d in os.listdir("/proc"):
        if d.isdigit():
            info = proc_info(int(d))
            if info:
                kids.setdefault(info[1], []).append(int(d))
    return kids


def tree(pid, kids):
    out, todo = [], [pid]
    while todo:
        p = todo.pop()
        out.append(p)
        todo.extend(kids.get(p, []))
    return out


def cmdline(pid):
    try:
        with open("/proc/%d/cmdline" % pid, "rb") as f:
            return [a.decode(errors="replace") for a in f.read().split(b"\0") if a]
    except OSError:
        return []


def own_ancestors():
    """This script's own chain of parents: never frozen (it would freeze whoever started it)."""
    out, p = set(), os.getpid()
    while p > 1:
        out.add(p)
        info = proc_info(p)
        if not info:
            break
        p = info[1]
    return out


# ---- state -------------------------------------------------------------------------------------------------

def load_state():
    for path in (STATE, STATE_DISK):
        try:
            with open(path) as f:
                return json.load(f)
        except (OSError, ValueError):
            pass
    return None


def save_state(state):
    os.makedirs(os.path.dirname(STATE_DISK), exist_ok=True)
    for path in (STATE, STATE_DISK):
        with open(path + ".tmp", "w") as f:
            json.dump(state, f)
        os.replace(path + ".tmp", path)


def drop_state():
    for path in (STATE, STATE_DISK):
        try:
            os.remove(path)
        except OSError:
            pass


def thaw(frozen):
    for item in frozen:
        info = proc_info(item["pid"])
        if info and info[2] == item["start"]:          # the same process, not a new one with its number
            try:
                os.kill(item["pid"], signal.SIGCONT)
            except OSError:
                pass


# ---- enter / leave -----------------------------------------------------------------------------------------

def tray_apps():
    """Apps in the tray (StatusNotifier items): bus name -> process id. Some keep running with no window."""
    out = sh("busctl", "--user", "get-property", "org.kde.StatusNotifierWatcher", "/StatusNotifierWatcher",
             "org.kde.StatusNotifierWatcher", "RegisteredStatusNotifierItems")
    pids = set()
    for item in re.findall(r'"([^"]+)"', out):
        bus = item.split("/", 1)[0]
        got = sh("busctl", "--user", "call", "org.freedesktop.DBus", "/org/freedesktop/DBus", "org.freedesktop.DBus",
                 "GetConnectionUnixProcessID", "s", bus).split()
        if len(got) == 2 and got[1].isdigit():
            pids.add(int(got[1]))
    return pids


def exe_names(pid):
    """Names a process goes by (its command and program file), lowercased: matched against the allowed apps."""
    out = set()
    info = proc_info(pid)
    if info:
        out.add(info[0].lower())
    args = cmdline(pid)
    if args:
        out.add(os.path.basename(args[0]).lower())
    return out


def plan():
    """What big screen mode does with each app now: (monitors info, windows to move, apps to close).
    Apps to close: one entry per program (its main process), with the window class and title to show."""
    monitors = hypr("monitors") or []
    clients = hypr("clients") or []
    names = set()
    for e in allowed_entries():
        names |= names_of(e)

    windows, close, keep_pids = [], {}, set()
    for c in clients:
        ws = (c.get("workspace") or {}).get("name", "")
        cls = (c.get("class") or "").lower()
        if cls == "steam" or cls.startswith("steam_app_") or not c.get("mapped", True):
            continue                        # Steam and its games stay where Steam puts them
        allowed = is_allowed(c, names)
        pid = c.get("pid", -1)
        if allowed:
            keep_pids.add(pid)
            if not ws.startswith("special:"):
                windows.append({"address": c["address"], "workspace": str(c["workspace"]["id"]),
                                "floating": bool(c.get("floating")), "at": c.get("at")})
        elif pid > 1:
            close.setdefault(pid, {"pid": pid, "class": c.get("class") or "", "title": c.get("title") or ""})

    # apps living in the tray with no window (a chat app closed to the tray, ...)
    for pid in tray_apps():
        if pid in close or pid in keep_pids:
            continue
        if exe_names(pid) & (names | {"steam", "steamwebhelper", "easyeffects"}):
            continue
        close[pid] = {"pid": pid, "class": (proc_info(pid) or ("",))[0], "title": ""}

    mine = own_ancestors()
    for pid in list(close):
        info = proc_info(pid)
        if pid in keep_pids or pid in mine or not info or info[0] in PROTECTED:
            del close[pid]
    return monitors, windows, list(close.values())


def preview():
    """For the warning before it starts: the apps it would close, as JSON."""
    _, _, close = plan()
    print(json.dumps([{"class": c["class"], "title": c["title"]} for c in close]))


def close_apps(apps, wait=3.0):
    """Asked to quit first (most apps save what they can, a browser its tabs), then forced after a moment."""
    import time
    kids = children_map()
    mine = own_ancestors()
    trees = {}
    for a in apps:
        info = proc_info(a["pid"])
        if not info:
            continue
        trees[a["pid"]] = [(p, (proc_info(p) or (None, None, None))[2]) for p in tree(a["pid"], kids)
                           if p not in mine and (proc_info(p) or ("",))[0] not in PROTECTED]
        try:
            os.kill(a["pid"], signal.SIGTERM)
        except OSError:
            pass
    end = time.time() + wait
    while time.time() < end and any(proc_info(p) for p in trees):
        time.sleep(0.2)
    for procs in trees.values():
        for p, start in procs:
            info = proc_info(p)
            if info and info[2] == start:
                try:
                    os.kill(p, signal.SIGKILL)
                except OSError:
                    pass


def enter():
    if load_state():
        return
    monitors, windows, close = plan()
    if not monitors:
        return
    main = main_monitor(monitors)
    others = sorted([m for m in monitors if m["id"] != main["id"]], key=lambda m: m["id"])
    big_ws = main["activeWorkspace"]["id"]
    if others:
        allowed_ws = others[0]["activeWorkspace"]["id"]
    else:                                   # one screen: the workspace next to Big Picture's
        allowed_ws = big_ws + 1 if big_ws >= 1 else 1

    mine = own_ancestors()
    helpers = []
    if sh("systemctl", "--user", "is-active", WATCH_UNIT).strip() == "active":
        helpers.append({"unit": WATCH_UNIT})
    for d in os.listdir("/proc"):
        if not d.isdigit():
            continue
        line = " ".join(cmdline(int(d)))
        for name, pattern in HELPERS:
            if pattern.search(line) and int(d) not in mine:
                helpers.append({"name": name, "pid": int(d), "cmd": cmdline(int(d))})

    state = {"windows": windows, "helpers": helpers, "closed": [c["class"] for c in close],
             "bigWorkspace": big_ws, "allowedWorkspace": allowed_ws}
    save_state(state)                       # first, so a crash in the middle can still be undone

    # the dashboard opens on the second screen, not under Big Picture
    if others:
        sh("qs", "-c", "sunbird", "ipc", "call", "dashboard", "away", others[0]["name"], timeout=3)
    sh("qs", "-c", "sunbird", "ipc", "call", "dashboard", "bigScreen", "true", timeout=3)

    for w in windows:
        move(w["address"], str(allowed_ws))
        # a floating window keeps its place on the new screen, so a part of it could stay on Big Picture's
        if w["floating"]:
            dispatch('hl.dsp.window.center({ window = "address:%s" })' % w["address"])
    close_apps(close)
    for h in helpers:
        if "unit" in h:
            sh("systemctl", "--user", "stop", h["unit"])
        else:
            try:
                os.kill(h["pid"], signal.SIGTERM)
            except OSError:
                pass


def leave():
    state = load_state()
    if not state:
        return
    thaw(state.get("frozen", []))
    sh("qs", "-c", "sunbird", "ipc", "call", "dashboard", "away", "", timeout=3)
    sh("qs", "-c", "sunbird", "ipc", "call", "dashboard", "bigScreen", "false", timeout=3)
    if state.get("anrDialog") is True:      # from an older version that froze apps instead
        sh("hyprctl", "eval", "hl.config({ misc = { enable_anr_dialog = true } })")
    present = {c["address"] for c in (hypr("clients") or [])}
    for w in state.get("windows", []):
        if w["address"] in present:
            move(w["address"], w["workspace"])
            if w.get("floating") and w.get("at"):       # back to exactly where it was
                dispatch('hl.dsp.window.move({ x = %d, y = %d, window = "address:%s" })'
                         % (w["at"][0], w["at"][1], w["address"]))
    for h in state.get("helpers", []):
        if "unit" in h:
            sh("systemctl", "--user", "start", h["unit"])
        elif h.get("cmd"):
            subprocess.Popen(h["cmd"], stdin=subprocess.DEVNULL, stdout=subprocess.DEVNULL,
                             stderr=subprocess.DEVNULL, start_new_session=True)
    drop_state()


def recover():
    """At login: the windows are gone, but frozen processes from before may not be."""
    state = load_state()
    if state:
        thaw(state.get("frozen", []))
        drop_state()


def main():
    cmd = sys.argv[1] if len(sys.argv) > 1 else "status"
    if cmd == "enter":
        enter()
    elif cmd == "leave":
        leave()
    elif cmd == "recover":
        recover()
    elif cmd == "preview":
        preview()
    elif cmd == "status":
        print("on" if load_state() else "off")
    else:
        print(__doc__.strip())
        sys.exit(2)


if __name__ == "__main__":
    main()
