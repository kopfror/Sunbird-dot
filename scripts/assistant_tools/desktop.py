"""Desktop tools: windows, opening files and links, finding files, clipboard,
screenshots, power, audio output, prayer times, archives, images and
installing apps (chosen by the user 2026-12-03)."""

import json
import os
import re
import shutil
import subprocess
import time
import urllib.parse
import urllib.request
from datetime import datetime

from ._util import HOME, SHELL_DIR, _cut, _path, _run


# --- windows ----------------------------------------------------------------

def _clients():
    code, out, err = _run(["hyprctl", "clients", "-j"], timeout=10)
    if code != 0:
        raise RuntimeError(err.strip() or "hyprctl failed")
    return [c for c in json.loads(out or "[]") if c.get("mapped", True)]


def _match_window(target):
    t = str(target or "").strip().lower()
    if not t:
        raise ValueError("which window? give the app name or words from its title")
    wins = _clients()
    exact = [c for c in wins if t in (c.get("class", "").lower(), c.get("initialClass", "").lower())]
    loose = [c for c in wins if t in c.get("class", "").lower() or t in c.get("title", "").lower()]
    found = exact or loose
    if not found:
        raise ValueError(f"no open window matches '{target}'")
    return found[0]


def _dispatch(lua):
    code, out, err = _run(["hyprctl", "dispatch", lua], timeout=10)
    if code != 0 or (out or "").lower().startswith("error"):
        raise RuntimeError((err or out).strip() or "hyprctl failed")


def list_windows(args):
    wins = _clients()
    if not wins:
        return "No windows are open."
    active = ""
    code, out, _ = _run(["hyprctl", "activewindow", "-j"], timeout=10)
    if code == 0 and out.strip().startswith("{"):
        active = json.loads(out).get("address", "")
    lines = []
    for c in sorted(wins, key=lambda c: (c.get("workspace", {}).get("id", 0), c.get("class", ""))):
        mark = " (focused)" if c.get("address") == active else ""
        lines.append(f"workspace {c.get('workspace', {}).get('name', '?')}: {c.get('class', '?')} - "
                     f"{c.get('title', '')[:80]}{mark}")
    return "\n".join(lines)


def window(args):
    action = str(args.get("action", "")).strip()
    c = _match_window(args.get("target"))
    w = f'window = "address:{c["address"]}"'
    name = f"{c.get('class', '')} ({c.get('title', '')[:50]})"
    # Hyprland here takes Lua dispatches (hl.dsp...), not the old "focuswindow address:..."
    if action == "focus":
        lua = f"hl.dsp.focus({{ {w} }})"
    elif action == "close":
        lua = f"hl.dsp.window.close({{ {w} }})"
    elif action == "move_to_workspace":
        ws = str(args.get("workspace", "")).strip()
        if not re.fullmatch(r"\d{1,2}|special(:\w+)?", ws):
            raise ValueError("workspace must be a number, e.g. 2")
        lua = f'hl.dsp.window.move({{ workspace = "{ws}", follow = false, {w} }})'
    elif action == "fullscreen":
        lua = f"hl.dsp.window.fullscreen({{ {w} }})"
    elif action == "float":
        lua = f'hl.dsp.window.float({{ action = "toggle", {w} }})'
    else:
        raise ValueError("action must be focus, close, move_to_workspace, fullscreen or float")
    _dispatch(lua)
    return {"focus": f"Focused {name}.", "close": f"Closed {name}.",
            "move_to_workspace": f"Moved {name} to workspace {args.get('workspace')}.",
            "fullscreen": f"Toggled fullscreen for {name}.", "float": f"Toggled floating for {name}."}[action]


def switch_workspace(args):
    ws = str(args.get("workspace", "")).strip()
    if not re.fullmatch(r"\d{1,2}", ws):
        raise ValueError("workspace must be a number, e.g. 2")
    _dispatch(f"hl.dsp.focus({{ workspace = {ws} }})")
    return f"Switched to workspace {ws}."


# --- open a file or link ----------------------------------------------------

def open_path(args):
    target = str(args.get("target", "")).strip()
    if not target:
        raise ValueError("what should I open?")
    if re.match(r"^(https?://|www\.)", target, re.I) or re.fullmatch(r"[\w-]+(\.[\w-]+)+(/\S*)?", target):
        url = target if re.match(r"^https?://", target, re.I) else "https://" + target
        subprocess.Popen(["setsid", "-f", "xdg-open", url], stdout=subprocess.DEVNULL,
                         stderr=subprocess.DEVNULL, cwd=HOME)
        return f"Opened {url} in the browser."
    p = _path(target)
    if not os.path.exists(p):
        raise ValueError(f"'{target}' does not exist; use find_files to look for it")
    subprocess.Popen(["setsid", "-f", "xdg-open", p], stdout=subprocess.DEVNULL,
                     stderr=subprocess.DEVNULL, cwd=HOME)
    return f"Opened {p} with its usual app."


# --- find files -------------------------------------------------------------

def find_files(args):
    name = str(args.get("name", "")).strip()
    if not name:
        raise ValueError("what name should I look for?")
    where = _path(args.get("folder") or "~")
    if not os.path.isdir(where):
        raise ValueError(f"no such folder: {where}")
    if shutil.which("fd"):
        cmd = ["fd", "--ignore-case", "--no-ignore-vcs", "--max-results", "40", "--exclude", ".cache",
               "--exclude", "node_modules", "--exclude", ".git", name, where]
    else:
        cmd = ["find", where, "-iname", f"*{name}*", "-not", "-path", "*/.*"]
    code, out, err = _run(cmd, timeout=30)
    files = [l for l in out.splitlines() if l.strip()][:40]
    if not files:
        return f"Nothing named like '{name}' in {where}."
    return f"Found {len(files)} (newest first):\n" + "\n".join(
        sorted(files, key=lambda f: os.path.getmtime(f) if os.path.exists(f) else 0, reverse=True))


# --- clipboard --------------------------------------------------------------

def clipboard(args):
    action = str(args.get("action", "read")).strip()
    if action == "copy":
        text = str(args.get("text", ""))
        if not text:
            raise ValueError("what should I copy?")
        p = subprocess.run(["wl-copy"], input=text, text=True, capture_output=True, timeout=10)
        if p.returncode != 0:
            raise RuntimeError(p.stderr.strip() or "wl-copy failed")
        return "Copied to the clipboard."
    if action == "read":
        code, out, _ = _run(["wl-paste", "--no-newline", "--type", "text"], timeout=10)
        return _cut(out) if out.strip() else "The clipboard has no text."
    if action == "history":
        code, out, err = _run(["cliphist", "list"], timeout=10)
        items = [l.split("\t", 1)[-1] for l in out.splitlines() if l.strip()][:15]
        return "Recently copied (newest first):\n" + "\n".join(f"{i + 1}. {x[:150]}" for i, x in enumerate(items)) \
            if items else "Clipboard history is empty."
    raise ValueError("action must be read, history or copy")


# --- screenshot -------------------------------------------------------------

def screenshot(args):
    folder = os.path.join(HOME, "Pictures", "Screenshots")
    os.makedirs(folder, exist_ok=True)
    path = os.path.join(folder, datetime.now().strftime("Screenshot_%Y-%m-%d_%H-%M-%S.png"))
    cmd = ["grim"]
    if str(args.get("what", "screen")) == "window":
        code, out, _ = _run(["hyprctl", "activewindow", "-j"], timeout=10)
        w = json.loads(out) if code == 0 and out.strip().startswith("{") else {}
        if w.get("at") and w.get("size"):
            cmd += ["-g", f"{w['at'][0]},{w['at'][1]} {w['size'][0]}x{w['size'][1]}"]
    code, out, err = _run(cmd + [path], timeout=20)
    if code != 0:
        raise RuntimeError(err.strip() or "grim failed")
    if args.get("copy"):
        with open(path, "rb") as f:
            subprocess.run(["wl-copy", "--type", "image/png"], stdin=f, timeout=10)
    return f"Saved the screenshot to {path}" + (" and copied it." if args.get("copy") else ".")


# --- power ------------------------------------------------------------------

def power(args):
    action = str(args.get("action", "")).strip()
    cmds = {
        "lock": [os.path.join(SHELL_DIR, "scripts", "lock.sh")],
        "sleep": ["systemctl", "suspend"],
        "restart": ["systemctl", "reboot"],
        "shutdown": ["systemctl", "poweroff"],
        "logout": ["hyprctl", "dispatch", "hl.dsp.exit()"],
    }
    if action not in cmds:
        raise ValueError("action must be lock, sleep, restart, shutdown or logout")
    # A moment later, so this answer can still reach the chat.
    subprocess.Popen(["sh", "-c", "sleep 1.5; exec \"$@\"", "sh", *cmds[action]],
                     stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, start_new_session=True)
    return {"lock": "Locking the screen.", "sleep": "Going to sleep.", "restart": "Restarting.",
            "shutdown": "Shutting down.", "logout": "Logging out."}[action]


# --- audio output -----------------------------------------------------------

def _sinks():
    code, out, err = _run(["pactl", "-f", "json", "list", "sinks"], timeout=10)
    if code != 0:
        raise RuntimeError(err.strip() or "pactl failed")
    code, default, _ = _run(["pactl", "get-default-sink"], timeout=10)
    sinks = []
    for s in json.loads(out or "[]"):
        port = s.get("active_port") or ""
        port_desc = next((p.get("description") for p in s.get("ports", []) if p.get("name") == port), "")
        sinks.append({"name": s.get("name"), "desc": s.get("description", ""), "port": port,
                      "port_desc": port_desc, "ports": s.get("ports", []),
                      "default": s.get("name") == default.strip()})
    return sinks


def audio_output(args):
    action = str(args.get("action", "list")).strip()
    sinks = _sinks()
    if action == "list":
        lines = []
        for s in sinks:
            ports = ", ".join(p.get("description", "") + (" (unplugged)" if p.get("availability") == "not available" else "")
                              for p in s["ports"])
            lines.append(f"{'* ' if s['default'] else '  '}{s['desc']}: now {s['port_desc'] or '-'}"
                         + (f" [outputs: {ports}]" if ports else ""))
        return "Sound outputs (* = in use):\n" + "\n".join(lines)
    if action != "set":
        raise ValueError("action must be list or set")
    want = str(args.get("to", "")).strip().lower()
    if not want:
        raise ValueError("which output? e.g. headphones, speakers, or a device name")
    # a port of a card (headphones / speakers on the built-in card)
    for s in sinks:
        for p in s["ports"]:
            if want in (p.get("description", "") + " " + p.get("name", "")).lower() or \
               (want in ("speakers", "speaker") and "speaker" in p.get("name", "")):
                if p.get("availability") == "not available":
                    # e.g. speakers while headphones are plugged in: switching
                    # "works" but no sound comes out
                    others = [q.get("description", "") for q in s["ports"] if q.get("availability") != "not available"]
                    raise ValueError(f"{p.get('description')} is not available right now (unplugged"
                                     + (f"; {', '.join(others)} plugged in: unplug it to use {p.get('description')}"
                                        if others else "") + ")")
                _run(["pactl", "set-default-sink", s["name"]], timeout=10)
                code, _, err = _run(["pactl", "set-sink-port", s["name"], p["name"]], timeout=10)
                if code != 0:
                    raise RuntimeError(err.strip() or "could not switch")
                return f"Sound now goes to {p.get('description')} ({s['desc']})."
    # a whole device (e.g. a Bluetooth headset)
    for s in sinks:
        if want in (s["desc"] + " " + s["name"]).lower():
            code, _, err = _run(["pactl", "set-default-sink", s["name"]], timeout=10)
            if code != 0:
                raise RuntimeError(err.strip() or "could not switch")
            return f"Sound now goes to {s['desc']}."
    raise ValueError(f"no output matches '{args.get('to')}'; list them first")


# --- prayer times -----------------------------------------------------------

def _here():
    """City, country, lat, lon from the network (same source as the bar's weather)."""
    with urllib.request.urlopen("https://wttr.in/?format=j1", timeout=10) as r:
        a = (json.load(r).get("nearest_area") or [{}])[0]
    val = lambda k: (a.get(k) or [{}])[0].get("value", "")
    return val("areaName"), val("country"), a.get("latitude"), a.get("longitude")


def prayer_times(args):
    city = str(args.get("city", "") or "").strip()
    country = str(args.get("country", "") or "").strip()
    day = str(args.get("date", "") or "").strip() or datetime.now().strftime("%d-%m-%Y")
    if re.fullmatch(r"\d{4}-\d{2}-\d{2}", day):
        y, m, d = day.split("-")
        day = f"{d}-{m}-{y}"
    try:
        if city:
            q = {"city": city, "country": country or city}
            url = f"https://api.aladhan.com/v1/timingsByCity/{day}?" + urllib.parse.urlencode(q)
            place = city + (f", {country}" if country else "")
        else:
            c, k, lat, lon = _here()
            url = f"https://api.aladhan.com/v1/timings/{day}?" + urllib.parse.urlencode({"latitude": lat, "longitude": lon})
            place = f"{c}, {k}"
        req = urllib.request.Request(url, headers={"User-Agent": "sunbird-blue-line"})
        with urllib.request.urlopen(req, timeout=15) as r:
            data = json.load(r)["data"]
    except Exception as e:
        raise RuntimeError(f"could not get prayer times (no internet?): {e}") from None
    t = data["timings"]
    h = data["date"]["hijri"]
    g = data["date"]["gregorian"]
    names = ["Fajr", "Sunrise", "Dhuhr", "Asr", "Maghrib", "Isha"]
    now = datetime.now().strftime("%H:%M")
    nxt = next((n for n in names if n != "Sunrise" and t[n][:5] > now), None) if day == datetime.now().strftime("%d-%m-%Y") else None
    ar = {"Fajr": "الفجر", "Sunrise": "الشروق", "Dhuhr": "الظهر", "Asr": "العصر",
          "Maghrib": "المغرب", "Isha": "العشاء"}
    mark = lambda n, x: f"**{x}**" if n == nxt else x
    en_table = "| Prayer | Time |\n|---|---|\n" + "\n".join(
        f"| {mark(n, n)} | {mark(n, t[n][:5])} |" for n in names)
    ar_table = "| الصلاة | الوقت |\n|---|---|\n" + "\n".join(
        f"| {mark(n, ar[n])} | {mark(n, t[n][:5])} |" for n in names)
    return (f"Prayer times for {place} on {g['weekday']['en']} {g['date']} "
            f"(Hijri {h['day']} {h['month']['en']} ({h['month']['ar']}) {h['year']}), "
            f"method: {data.get('meta', {}).get('method', {}).get('name', 'default')}."
            + (f" Next prayer: {nxt} at {t[nxt][:5]}." if nxt else
               f" All of today's prayers have passed; next: Fajr tomorrow, about {t['Fajr'][:5]}."
               if day == datetime.now().strftime("%d-%m-%Y") else "")
            + "\n\nAnswer with ONE line (place, date and Hijri date), then copy the table below exactly "
            "(the Arabic one if the user writes Arabic, else the English one), then the next prayer in one line. "
            "Do not change any time.\n\nEnglish:\n" + en_table + "\n\nArabic:\n" + ar_table)


# --- archives and images ----------------------------------------------------

def archive(args):
    action = str(args.get("action", "")).strip()
    if action == "extract":
        src = _path(args.get("path"))
        if not os.path.isfile(src):
            raise ValueError(f"no such file: {src}")
        base = re.sub(r"(\.tar)?\.(zip|7z|rar|gz|xz|bz2|zst|tgz|txz)$", "", os.path.basename(src), flags=re.I)
        dest = os.path.join(os.path.dirname(src), base)
        n = 1
        while os.path.exists(dest):
            n += 1
            dest = os.path.join(os.path.dirname(src), f"{base} ({n})")
        os.makedirs(dest)
        cmd = ["7z", "x", "-y", f"-o{dest}", src] if shutil.which("7z") else ["bsdtar", "-xf", src, "-C", dest]
        code, out, err = _run(cmd, timeout=600)
        if code != 0:
            raise RuntimeError((err or out).strip()[-400:] or "could not extract")
        return f"Extracted into {dest}"
    if action == "create":
        paths = [_path(p) for p in (args.get("paths") or [])]
        if not paths or not all(os.path.exists(p) for p in paths):
            raise ValueError("give existing files or folders to put in the archive")
        out_path = _path(args.get("output") or (paths[0].rstrip("/") + ".zip"))
        if not re.search(r"\.(zip|7z|tar\.gz|tgz)$", out_path):
            out_path += ".zip"
        if os.path.exists(out_path):
            raise ValueError(f"{out_path} already exists; choose another name")
        if out_path.endswith((".tar.gz", ".tgz")):
            cmd = ["tar", "-czf", out_path, "-C", os.path.dirname(paths[0])] + [os.path.basename(p) for p in paths]
        else:
            cmd = ["7z", "a", out_path] + paths
        code, out, err = _run(cmd, timeout=600)
        if code != 0:
            raise RuntimeError((err or out).strip()[-400:] or "could not create the archive")
        return f"Created {out_path} ({os.path.getsize(out_path) // 1024} KB)."
    raise ValueError("action must be extract or create")


def image(args):
    src = _path(args.get("path"))
    if not os.path.isfile(src):
        raise ValueError(f"no such file: {src}")
    fmt = str(args.get("format", "") or "").strip().lower().lstrip(".")
    width = args.get("width")
    percent = args.get("percent")
    stem, ext = os.path.splitext(src)
    out_ext = "." + (fmt or ext.lstrip(".") or "png")
    tag = (f"-{width}px" if width else f"-{percent}pct" if percent else "")
    dest = stem + tag + out_ext
    n = 1
    while os.path.exists(dest):
        n += 1
        dest = f"{stem}{tag}-{n}{out_ext}"
    cmd = ["magick", src + "[0]" if ext.lower() == ".gif" and fmt and fmt != "gif" else src]
    if width:
        cmd += ["-resize", f"{int(width)}x>"]
    elif percent:
        cmd += ["-resize", f"{float(percent)}%"]
    if args.get("quality"):
        cmd += ["-quality", str(int(args["quality"]))]
    code, out, err = _run(cmd + [dest], timeout=120)
    if code != 0:
        raise RuntimeError(err.strip() or "magick failed")
    return f"Saved {dest} ({os.path.getsize(dest) // 1024} KB)."


# --- installing apps --------------------------------------------------------

def find_app_package(args):
    q = str(args.get("query", "")).strip()
    if not q:
        raise ValueError("what app?")
    # "obs studio" must find obs-studio: search the words (all must match) and
    # the dashed name, then put names closest to the query first
    words = q.lower().split()
    dashed = "-".join(words)

    def rank(name):
        n = name.lower()
        return (0 if n == dashed else 1 if n.startswith(dashed) else 2 if dashed in n else 3, len(n))

    def search(cmd):
        rows, seen = [], set()
        for terms in (words, [dashed]) if len(words) > 1 else (words,):
            code, out, _ = _run(cmd + ["--", *terms], timeout=40)
            lines = out.splitlines()
            for i in range(0, len(lines) - 1, 2):
                m = re.match(r"(\S+)/(\S+) (\S+)(.*)", lines[i])
                if m and m.group(2) not in seen:
                    seen.add(m.group(2))
                    rows.append((m.group(1), m.group(2), m.group(3), m.group(4), lines[i + 1].strip()))
        return sorted(rows, key=lambda r: rank(r[1]))

    found = [f"[official {r}] {n} {v}{' (installed)' if 'installed' in rest else ''}: {d}"
             for r, n, v, rest, d in search(["pacman", "-Ss"])[:8]]
    if shutil.which("yay"):
        found += [f"[AUR] {n} {v}: {d}" for r, n, v, rest, d in search(["yay", "-Ss", "--aur"])[:6]]
    if not found:
        return f"No package found for '{q}'."
    return ("Packages (official = Arch repos, safest; AUR = community, built on this computer):\n"
            + "\n".join(found) + "\nTell the user what you found and which you suggest, then use install_app "
            "with their choice.")


def _terminal_cmd(shell_cmd):
    try:
        with open(os.path.join(os.environ.get("XDG_CONFIG_HOME") or os.path.join(HOME, ".config"),
                               "sunbird", "config.json")) as f:
            term = ((json.load(f).get("general") or {}).get("terminal") or "kitty")
    except (OSError, ValueError):
        term = "kitty"
    if not shutil.which(term):
        term = "kitty"
    if term in ("alacritty", "xterm", "konsole", "gnome-terminal", "xfce4-terminal"):
        return [term, "-e", "sh", "-c", shell_cmd]
    if term == "wezterm":
        return [term, "start", "--", "sh", "-c", shell_cmd]
    return [term, "sh", "-c", shell_cmd]       # kitty, foot, ghostty …


def install_app(args):
    pkg = str(args.get("package", "")).strip()
    source = str(args.get("source", "official")).strip().lower()
    if not re.fullmatch(r"[a-zA-Z0-9@._+-]+", pkg):
        raise ValueError("give the exact package name from find_app_package")
    if source == "aur":
        if not shutil.which("yay"):
            raise ValueError("yay is not installed, so AUR packages cannot be installed")
        inner = f"yay -S --needed {pkg}"
    else:
        inner = f"sudo pacman -S --needed {pkg}"
    shell_cmd = (f"echo 'Blue Line: installing {pkg} ({source}). Type your password if asked.'; "
                 f"{inner}; echo; read -rp 'Done. Press Enter to close.' _")
    subprocess.Popen(_terminal_cmd(shell_cmd), stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL,
                     start_new_session=True, cwd=HOME)
    return (f"Opened a terminal that installs {pkg} from {source}; the user types their password there. "
            "It is not installed until they finish in that window.")


TOOLS = {
    "list_windows": {
        "fn": list_windows, "policy": "auto", "title": "List open windows",
        "description": "List the open windows (app, title, workspace, which one is focused).",
        "params": {}, "required": [],
    },
    "window": {
        "fn": window,
        # closing may lose unsaved work: ask first
        "policy": lambda a: "ask" if str(a.get("action")) == "close" else "auto",
        "title": "Manage a window",
        "description": "Focus, close, move to another workspace, fullscreen or float an open window, "
                       "found by app name or words from its title.",
        "params": {"action": {"type": "string", "enum": ["focus", "close", "move_to_workspace", "fullscreen", "float"]},
                   "target": {"type": "string", "description": "app name or words from the window title"},
                   "workspace": {"type": "string", "description": "workspace number, for move_to_workspace"}},
        "required": ["action", "target"],
        "describe": lambda a: f"{a.get('action', '')} {a.get('target', '')}"
                              + (f" → {a.get('workspace')}" if a.get("workspace") else ""),
    },
    "switch_workspace": {
        "fn": switch_workspace, "policy": "auto", "title": "Switch workspace",
        "description": "Go to another workspace (desktop) by number.",
        "params": {"workspace": {"type": "string", "description": "workspace number"}},
        "required": ["workspace"], "detail": "workspace",
    },
    "open_path": {
        "fn": open_path, "policy": "auto", "title": "Open a file or link",
        "description": "Open a file or folder with its usual app, or a web link in the browser.",
        "params": {"target": {"type": "string", "description": "a path (~/ allowed) or a URL / site name"}},
        "required": ["target"], "detail": "target",
    },
    "find_files": {
        "fn": find_files, "policy": "auto", "title": "Find files",
        "description": "Find files and folders by (part of) their name, in the home folder or a given folder.",
        "params": {"name": {"type": "string", "description": "part of the name, e.g. 'cv' or 'invoice'"},
                   "folder": {"type": "string", "description": "where to look (default: home)"}},
        "required": ["name"], "detail": "name",
    },
    "clipboard": {
        "fn": clipboard,
        # what was copied can be private: an online model only after asking
        "policy": lambda a: "auto" if str(a.get("action")) == "copy" else "local",
        "title": "Clipboard",
        "description": "Read the clipboard text, list recently copied items, or copy text to the clipboard.",
        "params": {"action": {"type": "string", "enum": ["read", "history", "copy"]},
                   "text": {"type": "string", "description": "the text to copy (action copy)"}},
        "required": ["action"], "detail": "action",
    },
    "screenshot": {
        "fn": screenshot, "policy": "auto", "title": "Take a screenshot",
        "description": "Save a screenshot of the whole screen or the focused window to ~/Pictures/Screenshots "
                       "(to look at the screen yourself use look_at_screen).",
        "params": {"what": {"type": "string", "enum": ["screen", "window"]},
                   "copy": {"type": "boolean", "description": "also copy the picture to the clipboard"}},
        "required": [], "detail": "what",
    },
    "power": {
        "fn": power, "policy": lambda a: "auto" if str(a.get("action")) == "lock" else "ask",
        "title": "Power",
        "description": "Lock the screen, sleep, restart, shut down or log out.",
        "params": {"action": {"type": "string", "enum": ["lock", "sleep", "restart", "shutdown", "logout"]}},
        "required": ["action"], "detail": "action",
    },
    "audio_output": {
        "fn": audio_output, "policy": "auto", "title": "Sound output",
        "description": "List the sound outputs or switch where sound plays (headphones, speakers, a Bluetooth headset, HDMI).",
        "params": {"action": {"type": "string", "enum": ["list", "set"]},
                   "to": {"type": "string", "description": "for set: headphones, speakers, or a device name"}},
        "required": ["action"],
        "describe": lambda a: "list" if a.get("action") == "list" else f"to {a.get('to', '')}",
    },
    "prayer_times": {
        "fn": prayer_times, "policy": "auto", "title": "Prayer times",
        "description": "Islamic prayer times (Fajr, Dhuhr, Asr, Maghrib, Isha) and the Hijri date for today "
                       "or a date; for where the user is unless a city is given.",
        "params": {"city": {"type": "string"}, "country": {"type": "string"},
                   "date": {"type": "string", "description": "YYYY-MM-DD (default today)"}},
        "required": [],
        "describe": lambda a: (a.get("city") or "here") + (f" {a.get('date')}" if a.get("date") else ""),
    },
    "archive": {
        "fn": archive, "policy": "auto", "title": "Archive",
        "description": "Extract an archive (zip, 7z, rar, tar…) into a new folder next to it, or create a "
                       "zip (or .tar.gz) of files and folders. Never overwrites.",
        "params": {"action": {"type": "string", "enum": ["extract", "create"]},
                   "path": {"type": "string", "description": "the archive to extract"},
                   "paths": {"type": "array", "items": {"type": "string"}, "description": "files/folders to pack"},
                   "output": {"type": "string", "description": "name of the new archive (optional)"}},
        "required": ["action"],
        "describe": lambda a: f"{a.get('action', '')} {a.get('path') or ', '.join(a.get('paths') or [])}",
    },
    "image": {
        "fn": image, "policy": "auto", "title": "Convert or resize a picture",
        "description": "Make a converted or resized copy of a picture (the original is kept): another "
                       "format (png, jpg, webp…), a width in pixels, a percent, or a quality.",
        "params": {"path": {"type": "string"},
                   "format": {"type": "string", "description": "png, jpg, webp, avif, pdf…"},
                   "width": {"type": "number"}, "percent": {"type": "number"},
                   "quality": {"type": "number", "description": "1-100 for jpg/webp"}},
        "required": ["path"], "detail": "path",
    },
    "find_app_package": {
        "fn": find_app_package, "policy": "auto", "title": "Look for an app to install",
        "description": "Search the Arch repos (official, safest) and the AUR (community) for an app to install.",
        "params": {"query": {"type": "string", "description": "app name or what it does"}},
        "required": ["query"], "detail": "query",
    },
    "install_app": {
        "fn": install_app, "policy": "ask", "title": "Install an app",
        "description": "Open a terminal that installs a package the user chose (they type their password there). "
                       "Use find_app_package first.",
        "params": {"package": {"type": "string"},
                   "source": {"type": "string", "enum": ["official", "aur"]}},
        "required": ["package"],
        "describe": lambda a: f"{a.get('package', '')} ({a.get('source', 'official')})",
    },
}
