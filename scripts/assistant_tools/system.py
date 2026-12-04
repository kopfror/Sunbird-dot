"""Tools for the desktop: system state, apps, Sunbird panels and settings, wallpaper."""

import json
import os
import re
import shutil
import subprocess

from ._util import HOME, SHELL_DIR, _cut, _ipc, _path, _run


def system_status(args):
    parts = []
    try:
        st = json.loads(_ipc("sunbird", "status"))
        keep = {k: st.get(k) for k in ("battery", "network", "audio", "bluetooth", "brightness",
                                       "media", "stats", "time")}
        hypr = st.get("hypr") or {}
        keep["windows"] = [{"class": w.get("class"), "title": w.get("title"),
                            "workspace": w.get("workspace")}
                           for w in (hypr.get("windows") or hypr.get("clients") or [])][:30]
        keep["activeWorkspace"] = hypr.get("activeWorkspace")
        parts.append("Sunbird status: " + json.dumps(keep, ensure_ascii=False))
    except Exception as e:
        parts.append(f"(shell status unavailable: {e})")
    for cmd in (["uname", "-sr"], ["df", "-h", "/", HOME], ["free", "-h"], ["uptime", "-p"]):
        try:
            parts.append("$ " + " ".join(cmd) + "\n" + _run(cmd, 10)[1].strip())
        except Exception:
            pass
    return "\n\n".join(parts)


def open_app(args):
    name = str(args.get("name", "")).strip()
    if not name:
        raise ValueError("no app name")
    # "the browser" / "internet": the user's default web browser (Brave here),
    # not whatever browser the model guesses (it said Firefox, which is not installed).
    if re.fullmatch(r"(the\s+|my\s+|a\s+)?(web\s+|internet\s+)?(browser|internet)|المتصفح|متصفح|الانترنت|الإنترنت",
                    name.lower()):
        try:
            desk = subprocess.run(["xdg-settings", "get", "default-web-browser"], capture_output=True,
                                  text=True, timeout=5).stdout.strip()
        except (OSError, subprocess.TimeoutExpired):
            desk = ""
        if desk.endswith(".desktop"):
            subprocess.Popen(["setsid", "-f", "gtk-launch", desk[:-8]], stdout=subprocess.DEVNULL,
                             stderr=subprocess.DEVNULL, cwd=HOME)
            return f"Opened the default web browser ({desk[:-8]})."
    apps = json.loads(_ipc("sunbird", "searchApps", name) or "[]")
    if not apps:
        return f"No installed app matches '{name}'. Nothing was opened."
    app = apps[0]
    subprocess.Popen(["setsid", "-f", "gtk-launch", app["id"]], stdout=subprocess.DEVNULL,
                     stderr=subprocess.DEVNULL, cwd=HOME)
    return f"Opened {app['name']} ({app['id']})."


def play_media(args):
    """Finds what the user names (a recitation, lesson, podcast, nasheed, video…)
    on YouTube and plays it in the default browser (the bar's media controls
    work on it)."""
    from urllib.parse import quote_plus
    query = str(args.get("query", "")).strip()
    if not query:
        raise ValueError("what should I play?")
    url = "https://www.youtube.com/results?search_query=" + quote_plus(query)
    found = ""
    ytdlp = shutil.which("yt-dlp")
    if ytdlp:                      # the first result itself, so it starts playing
        try:
            out = subprocess.run([ytdlp, "--no-warnings", "--flat-playlist", "--print", "%(id)s|%(title)s",
                                  "ytsearch1:" + query], capture_output=True, text=True, timeout=20).stdout
            vid, _, title = out.strip().partition("|")
            if re.fullmatch(r"[\w-]{6,20}", vid):
                url, found = "https://www.youtube.com/watch?v=" + vid, title
        except (OSError, subprocess.TimeoutExpired):
            pass
    subprocess.Popen(["setsid", "-f", "xdg-open", url], stdout=subprocess.DEVNULL,
                     stderr=subprocess.DEVNULL, cwd=HOME)
    if found:
        return f"Playing '{found}' on YouTube in the browser."
    return (f"Opened a YouTube search for '{query}' in the browser; the user picks the video "
            "(install yt-dlp to start the first result directly).")


def shell_panel(args):
    target, action = str(args.get("panel", "")), str(args.get("action", "open"))
    page = str(args.get("page", "")).strip()
    if target not in ("launcher", "dashboard", "settings", "overview", "clipboard", "session"):
        raise ValueError(f"unknown panel '{target}'")
    if target == "settings" and page:
        _ipc("settings", "openPage", page)
        return f"Opened Settings > {page}."
    if action not in ("open", "close", "toggle"):
        raise ValueError(f"unknown action '{action}'")
    _ipc(target, action)
    return f"{target}: {action}."


def set_setting(args):
    key, value = str(args.get("key", "")), args.get("value")
    if not re.fullmatch(r"[a-zA-Z]+\.[a-zA-Z0-9]+", key):
        raise ValueError("key must look like 'section.key', e.g. bar.position")
    if key.startswith("assistant."):
        raise ValueError("the assistant's own settings are changed by the user in Settings")
    value = json.dumps(value) if isinstance(value, (list, dict)) else str(value).lower() \
        if isinstance(value, bool) else str(value)
    res = _ipc("sunbird", "setConfig", key, value)
    if res.startswith("error"):
        raise RuntimeError(res)
    return res or f"{key} = {value}"


def set_bar_style(args):
    res = _ipc("sunbird", "setBarStyle", str(args.get("style", "")))
    if res.startswith("error"):
        raise RuntimeError(res)
    return res or "Bar style changed."


def set_wallpaper(args):
    path = _path(args.get("path"))
    if not os.path.isfile(path):
        raise ValueError(f"no such file: {path}")
    code, out, err = _run([os.path.join(SHELL_DIR, "scripts", "apply-wallpaper.sh"), path], 120)
    if code != 0:
        raise RuntimeError(_cut(err or out, 1500) or "apply-wallpaper.sh failed")
    try:
        _ipc("sunbird", "setConfig", "wallpaper.path", path)
    except Exception:
        pass
    return f"Wallpaper set to {path}; colours were updated."


TOOLS = {
    "system_status": {
        "fn": system_status, "policy": "auto", "title": "Check the system",
        "description": "Battery, network, audio, open windows, CPU/memory/disk use and kernel of "
                       "this computer. Use it before answering questions about the computer's state.",
        "params": {},
    },
    "open_app": {
        "fn": open_app, "policy": "auto", "title": "Open an app",
        "description": "Open an installed app by (part of) its name as the user said it, e.g. 'Files', "
                       "'Discord'. For a web browser use 'browser': it opens the user's default browser.",
        "params": {"name": {"type": "string", "description": "app name as the user said it, or 'browser'"}},
        "required": ["name"], "detail": "name",
    },
    "play_media": {
        "fn": play_media, "policy": "auto", "title": "Play something",
        "description": "Play what the user names - a Quran recitation, lesson, lecture, podcast, nasheed or "
                       "any video: finds it on YouTube and plays it in the browser. For pause / next / volume "
                       "use 'media' and 'volume'.",
        "params": {"query": {"type": "string", "description": "what to play, as the user said it"}},
        "required": ["query"], "detail": "query",
    },
    "shell_panel": {
        "fn": shell_panel, "policy": "auto", "title": "Open a Sunbird panel",
        "description": "Open, close or toggle a Sunbird panel: launcher, dashboard, settings, "
                       "overview, clipboard, session (power menu). For settings, 'page' opens a "
                       "page: Display, Appearance, Wallpaper, Windows, Bars, Dock, Dashboard, "
                       "Launcher, Notifications, Lock, Network, Bluetooth, Audio, Input, Keybinds, "
                       "Power, Apps, DateTime, About, Assistant.",
        "params": {"panel": {"type": "string"},
                   "action": {"type": "string", "enum": ["open", "close", "toggle"]},
                   "page": {"type": "string"}},
        "required": ["panel"], "detail": "panel",
    },
    "set_setting": {
        "fn": set_setting, "policy": "ask", "title": "Change a Sunbird setting",
        "description": "Change one Sunbird setting in ~/.config/sunbird/config.json, e.g. "
                       "bar.position=bottom, general.clock24h=false, appearance.mode=light, "
                       "dock.enabled=true, display.nightLight=true. Read the file first with "
                       "read_file if unsure of the key.",
        "params": {"key": {"type": "string", "description": "section.key"},
                   "value": {"description": "new value (string, number or boolean)"}},
        "required": ["key", "value"],
        "describe": lambda a: f"{a.get('key')} = {json.dumps(a.get('value'), ensure_ascii=False)}",
    },
    "set_bar_style": {
        "fn": set_bar_style, "policy": "ask", "title": "Change the bar style",
        "description": "Switch the Sunbird bar to another style (id from Settings > Bars).",
        "params": {"style": {"type": "string"}},
        "required": ["style"], "detail": "style",
    },
    "set_wallpaper": {
        "fn": set_wallpaper, "policy": "ask", "title": "Change the wallpaper",
        "description": "Set a picture or video file as the wallpaper; colours follow it. "
                       "Wallpapers are usually in ~/Wallpapers.",
        "params": {"path": {"type": "string"}},
        "required": ["path"], "detail": "path",
    },
}
