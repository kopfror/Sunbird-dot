#!/usr/bin/env python3
"""Default applications for Settings > Apps.

  default-apps.py              JSON {category: {current, apps: [{id, name}]}}
  default-apps.py set CAT ID   make ID (a .desktop id) the default for CAT; prints ok / error

Categories map to MIME types and are set with `xdg-mime default`, so every app
that opens files or links (xdg-open, browsers, file managers) follows them.
The terminal has no MIME type: it is stored in Sunbird's config
(general.terminal) and used by scripts/open-terminal.sh.
"""
import configparser
import glob
import json
import os
import subprocess
import sys

HOME = os.path.expanduser("~")
CONFIG = os.path.join(HOME, ".config/sunbird/config.json")

CATEGORIES = {
    "browser": ["x-scheme-handler/http", "x-scheme-handler/https", "text/html"],
    "files":   ["inode/directory"],
    "editor":  ["text/plain"],
    "image":   ["image/png", "image/jpeg", "image/gif", "image/webp", "image/svg+xml", "image/bmp"],
    "video":   ["video/mp4", "video/x-matroska", "video/webm", "video/quicktime", "video/x-msvideo"],
    "media":   ["audio/mpeg", "audio/flac", "audio/ogg", "audio/x-wav", "audio/mp4", "audio/aac", "audio/opus"],
}

DIRS = [os.path.join(HOME, ".local/share/applications"),
        os.path.join(HOME, ".local/share/flatpak/exports/share/applications"),
        "/var/lib/flatpak/exports/share/applications",
        "/usr/local/share/applications",
        "/usr/share/applications"]


def desktop_files():
    seen = {}
    for d in DIRS:
        for path in sorted(glob.glob(os.path.join(d, "**/*.desktop"), recursive=True)):
            did = os.path.relpath(path, d).replace("/", "-")
            if did in seen:
                continue
            cp = configparser.ConfigParser(interpolation=None, strict=False)
            try:
                cp.read(path, encoding="utf-8")
                e = cp["Desktop Entry"]
            except (configparser.Error, KeyError, UnicodeDecodeError):
                continue
            if e.get("Type", "Application") != "Application" or e.get("NoDisplay", "false").lower() == "true" \
                    or e.get("Hidden", "false").lower() == "true":
                continue
            seen[did] = {
                "id": did,
                "name": e.get("Name", did),
                "mimes": [m for m in e.get("MimeType", "").split(";") if m],
                "categories": [c for c in e.get("Categories", "").split(";") if c],
            }
    return list(seen.values())


def query(mime):
    r = subprocess.run(["xdg-mime", "query", "default", mime], capture_output=True, text=True)
    return r.stdout.strip()


def read_config():
    try:
        return json.load(open(CONFIG, encoding="utf-8"))
    except (OSError, ValueError):
        return {}


def listing():
    apps = desktop_files()
    out = {}
    for cat, mimes in CATEGORIES.items():
        cands = [a for a in apps if mimes[0] in a["mimes"] or (cat == "browser" and mimes[1] in a["mimes"])]
        out[cat] = {"current": query(mimes[0]),
                    "apps": sorted(({"id": a["id"], "name": a["name"]} for a in cands), key=lambda x: x["name"].lower())}
    terms = [a for a in apps if "TerminalEmulator" in a["categories"]]
    current = (read_config().get("general", {}) or {}).get("terminal", "kitty")
    out["terminal"] = {"current": current,
                       "apps": sorted(({"id": a["id"][:-8] if a["id"].endswith(".desktop") else a["id"], "name": a["name"]}
                                       for a in terms), key=lambda x: x["name"].lower())}
    return out


def set_default(cat, app_id):
    if cat == "terminal":
        cfg = read_config()
        cfg.setdefault("general", {})["terminal"] = app_id
        os.makedirs(os.path.dirname(CONFIG), exist_ok=True)
        json.dump(cfg, open(CONFIG, "w", encoding="utf-8"), indent=2)
        return "ok"
    if cat not in CATEGORIES:
        return "error: unknown category " + cat
    if not any(a["id"] == app_id for a in desktop_files()):
        return "error: app not found: " + app_id
    r = subprocess.run(["xdg-mime", "default", app_id] + CATEGORIES[cat], capture_output=True, text=True)
    if r.returncode != 0:
        return "error: " + (r.stderr or r.stdout).strip()
    return "ok"


if __name__ == "__main__":
    if len(sys.argv) == 4 and sys.argv[1] == "set":
        print(set_default(sys.argv[2], sys.argv[3]))
    else:
        json.dump(listing(), sys.stdout)
