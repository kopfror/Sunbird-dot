#!/usr/bin/env python3
"""At login: put the mouse pointer (and focus) in the middle of the main screen when there are several
monitors: the one chosen in Settings > Display > Main screen, by default the laptop's own (eDP/LVDS/DSI)."""
import json
import os
import re
import subprocess

mons = json.loads(subprocess.run(["hyprctl", "monitors", "-j"], capture_output=True, text=True).stdout or "[]")
try:
    with open(os.path.join(os.environ.get("XDG_CONFIG_HOME") or os.path.expanduser("~/.config"), "sunbird", "config.json")) as f:
        want = (json.load(f).get("display") or {}).get("primary") or ""
except (OSError, ValueError):
    want = ""
home = (next((m for m in mons if want and m.get("name") == want), None)
        or next((m for m in mons if re.match(r"(eDP|LVDS|DSI)", m.get("name", ""))), None))
if home and len(mons) > 1:
    x = home["x"] + int(home["width"] / home["scale"] / 2)
    y = home["y"] + int(home["height"] / home["scale"] / 2)
    subprocess.run(["hyprctl", "dispatch", f'hl.dsp.focus({{ monitor = "{home["name"]}" }})'], capture_output=True)
    subprocess.run(["hyprctl", "dispatch", f"hl.dsp.cursor.move({{ x = {x}, y = {y} }})"], capture_output=True)
