#!/usr/bin/env python3
"""At login: put the mouse pointer (and focus) in the middle of the laptop's own
screen (eDP/LVDS/DSI) when there are several monitors, like the login screen."""
import json
import re
import subprocess

mons = json.loads(subprocess.run(["hyprctl", "monitors", "-j"], capture_output=True, text=True).stdout or "[]")
home = next((m for m in mons if re.match(r"(eDP|LVDS|DSI)", m.get("name", ""))), None)
if home and len(mons) > 1:
    x = home["x"] + int(home["width"] / home["scale"] / 2)
    y = home["y"] + int(home["height"] / home["scale"] / 2)
    subprocess.run(["hyprctl", "dispatch", f'hl.dsp.focus({{ monitor = "{home["name"]}" }})'], capture_output=True)
    subprocess.run(["hyprctl", "dispatch", f"hl.dsp.cursor.move({{ x = {x}, y = {y} }})"], capture_output=True)
