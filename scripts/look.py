#!/usr/bin/env python3
"""Icon and cursor themes for Settings > Appearance.

  look.py list    JSON {icons: [...], cursors: [...]} of installed themes
  look.py apply   apply appearance.iconTheme / cursorTheme / cursorSize from
                  ~/.config/sunbird/config.json (gsettings, hyprctl setcursor,
                  qt6ct, kdeglobals). Run at login by hypr/sunbird.lua.
"""
import glob
import json
import os
import re
import subprocess
import sys

HOME = os.path.expanduser("~")
DIRS = [os.path.join(HOME, ".local/share/icons"), os.path.join(HOME, ".icons"), "/usr/share/icons"]
SKIP = {"default", "hicolor", "locolor"}


def themes():
    icons, cursors = set(), set()
    for d in DIRS:
        for t in glob.glob(os.path.join(d, "*")):
            name = os.path.basename(t)
            if name in SKIP or not os.path.isdir(t):
                continue
            if os.path.isdir(os.path.join(t, "cursors")):
                cursors.add(name)
            # An icon theme has app/place/action icons, not only cursors.
            if os.path.isfile(os.path.join(t, "index.theme")) and any(
                    glob.glob(os.path.join(t, pat)) for pat in ("*/apps", "apps", "*/places", "places", "*/actions", "actions")):
                icons.add(name)
    # Offer a family once: "Papirus" stands for Papirus / -Dark / -Light (picked by the colour mode).
    families = sorted({re.sub(r"[-_](Dark|Light|dark|light)$", "", i) for i in icons} & icons | {i for i in icons
                       if not re.search(r"[-_](Dark|Light|dark|light)$", i)}, key=str.lower)
    return {"icons": families, "cursors": sorted(cursors, key=str.lower)}


def cfg():
    try:
        return json.load(open(os.path.join(HOME, ".config/sunbird/config.json"), encoding="utf-8")).get("appearance") or {}
    except (OSError, ValueError):
        return {}


def run(*cmd):
    subprocess.run(cmd, capture_output=True)


def apply():
    a = cfg()
    cursor = a.get("cursorTheme") or "breeze_cursors"
    size = int(a.get("cursorSize") or 24)
    run("hyprctl", "setcursor", cursor, str(size))
    run("gsettings", "set", "org.gnome.desktop.interface", "cursor-theme", cursor)
    run("gsettings", "set", "org.gnome.desktop.interface", "cursor-size", str(size))
    # Icons follow the colour mode through apply-colors.sh (it picks -Dark / -Light).
    mode = a.get("mode") or "dark"
    repo = os.path.dirname(os.path.dirname(os.path.realpath(__file__)))
    run(os.path.join(repo, "scripts/apply-colors.sh"), "light" if mode == "light" else "dark")
    icons = a.get("iconTheme") or "Papirus"
    variant = icons + ("-Light" if mode == "light" else "-Dark")
    chosen = variant if any(os.path.isdir(os.path.join(d, variant)) for d in DIRS) else icons
    # Papirus-Sunbird (folder-color.py) = Papirus-Dark + the file manager's Hatter
    # folders and file icons; keep it instead of plain Papirus-Dark.
    if chosen == "Papirus-Dark" and os.path.isfile(os.path.join(HOME, ".local/share/icons/Papirus-Sunbird/index.theme")):
        chosen = "Papirus-Sunbird"
    run("gsettings", "set", "org.gnome.desktop.interface", "icon-theme", chosen)
    return "ok"


if __name__ == "__main__":
    if len(sys.argv) == 2 and sys.argv[1] == "list":
        json.dump(themes(), sys.stdout)
    elif len(sys.argv) == 2 and sys.argv[1] == "apply":
        print(apply())
    else:
        print(__doc__)
        sys.exit(2)
