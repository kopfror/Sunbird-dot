#!/usr/bin/env python3
"""Sunbird key bindings: list them (for Settings > Keybinds) and change them.

  keybinds.py                 print JSON [{group, label, keys, bind, action, opts, editable}]
  keybinds.py set OLD NEW     rebind: OLD and NEW are Hyprland key strings
                              ("SUPER + Q"); prints "ok" or "error: ..."

Bindings come from ~/.config/hypr/hyprland.lua and Sunbird's hypr/sunbird.lua
(read-only here). User changes are kept in ~/.config/sunbird/keybinds.json and
rendered to ~/.config/sunbird/keybinds.lua, which sunbird.lua loads last; "set"
also applies the change live with `hyprctl eval`.
"""
import json
import os
import re
import subprocess
import sys

HOME = os.path.expanduser("~")
SOURCES = [
    os.path.join(HOME, ".config/hypr/hyprland.lua"),
    os.path.join(HOME, ".config/quickshell/sunbird/hypr/sunbird.lua"),
]
STATE = os.path.join(HOME, ".config/sunbird/keybinds.json")
OVERRIDES = os.path.join(HOME, ".config/sunbird/keybinds.lua")
CUSTOM = os.path.join(HOME, ".config/sunbird/keybinds-custom.json")

# (pattern on the action text, group, label); first match wins.
RULES = [
    (r"launcher toggle", "Apps", "App launcher"),
    (r"settings(\.sh)? toggle", "Apps", "Settings"),
    (r"game-mode\.sh toggle", "Apps", "Game mode"),
    (r"big-picture\.sh", "Apps", "Steam Big Picture"),
    (r"pkill -x qs|reload-shell\.sh", "Session", "Reload the shell"),
    (r'wallpaper\.sh" \.\. " ui"', "Apps", "Wallpaper center"),
    (r'wallpaper\.sh" \.\. " random"', "Apps", "Random wallpaper"),
    (r'open-terminal\.sh', "Apps", "Terminal"),
    (r'xdg-open', "Apps", "File manager"),
    (r"ryoshot", "Screenshots", "Screenshot tool (select, annotate, record)"),
    (r'screenshot\.sh" \.\. " region"', "Screenshots", "Quick area screenshot"),
    (r'screenshot\.sh" \.\. " screen"', "Screenshots", "Whole screen screenshot"),
    (r"lock\.sh", "Session", "Lock screen"),
    (r"hyprshutdown|dsp\.exit", "Session", "Log out / session menu"),
    (r"session toggle", "Session", "Power menu"),
    (r"switcher next", "Windows", "Switch windows"),
    (r"dashboard toggle", "Apps", "Dashboard"),
    (r"power-action\.sh.*powerkey", "Session", "Power button"),
    (r"welcome toggle", "Apps", "Shortcuts page"),
    (r"^group_focused", "Windows", "Group windows"),
    (r"^group_all", "Windows", "Group all windows"),
    (r"^ungroup_focused", "Windows", "Take window out of group"),
    (r"^ungroup_all", "Windows", "Break up all groups"),
    (r"group\.next", "Windows", "Next window in group"),
    (r"group\.prev", "Windows", "Previous window in group"),
    (r"overview next", "Workspaces", "Workspace overview"),
    (r"overview prev", "Workspaces", "Workspace overview (back)"),
    (r"switcher prev", "Windows", "Switch windows (back)"),
    (r"window\.close|killactive", "Windows", "Close window"),
    (r"window\.float", "Windows", "Float / tile window"),
    (r"window\.pseudo", "Windows", "Pseudo-tile window"),
    (r"togglesplit", "Windows", "Switch split direction"),
    (r'focus\(\{ direction = "(\w+)"', "Windows", "Focus window {0}"),
    (r"window\.drag", "Windows", "Move window (drag)"),
    (r"window\.resize", "Windows", "Resize window (drag)"),
    (r'toggle_special\("(\w+)"\)', "Workspaces", "Scratchpad workspace"),
    (r'workspace = "e\+1"', "Workspaces", "Next workspace"),
    (r'workspace = "e-1"', "Workspaces", "Previous workspace"),
    (r"set-volume -l 1 @DEFAULT_AUDIO_SINK@ 5%\+", "Media keys", "Volume up"),
    (r"set-volume @DEFAULT_AUDIO_SINK@ 5%-", "Media keys", "Volume down"),
    (r"set-mute @DEFAULT_AUDIO_SINK@", "Media keys", "Mute"),
    (r"set-mute @DEFAULT_AUDIO_SOURCE@", "Media keys", "Mute microphone"),
    (r"brightnessctl.*\+", "Media keys", "Brightness up"),
    (r"brightnessctl.*-", "Media keys", "Brightness down"),
    (r"playerctl next", "Media keys", "Next"),
    (r"playerctl previous", "Media keys", "Previous"),
    (r"playerctl play-pause", "Media keys", "Play / pause"),
]

KEY_NAMES = {
    "mouse_down": "Scroll down", "mouse_up": "Scroll up",
    "mouse:272": "Left drag", "mouse:273": "Right drag",
    "XF86AudioRaiseVolume": "Volume Up key", "XF86AudioLowerVolume": "Volume Down key",
    "XF86AudioMute": "Mute key", "XF86AudioMicMute": "Mic Mute key",
    "XF86MonBrightnessUp": "Brightness Up key", "XF86MonBrightnessDown": "Brightness Down key",
    "XF86AudioNext": "Next key", "XF86AudioPrev": "Previous key",
    "XF86AudioPlay": "Play key", "XF86AudioPause": "Pause key",
    "left": "←", "right": "→", "up": "↑", "down": "↓",
}

BIND = re.compile(r'^\s*(?:local\s+\w+\s*=\s*)?hl\.bind\((.*)\)\s*$')
UNBIND = re.compile(r'^\s*hl\.unbind\(\s*"([^"]+)"\s*\)')
LOCAL = re.compile(r'^(?:local\s+([A-Za-z_]\w*)|(M\.\w+))\s*=\s*(.+?)\s*$')


def split_args(s):
    """Split a Lua argument list on top-level commas."""
    out, depth, cur, q = [], 0, "", None
    for ch in s:
        if q:
            cur += ch
            if ch == q:
                q = None
            continue
        if ch in "\"'":
            q = ch
        elif ch in "([{":
            depth += 1
        elif ch in ")]}":
            depth -= 1
        elif ch == "," and depth == 0:
            out.append(cur.strip())
            cur = ""
            continue
        cur += ch
    if cur.strip():
        out.append(cur.strip())
    return out


def substitute(expr, variables):
    """Inline known variables so the action works outside its source file."""
    for name in sorted(variables, key=len, reverse=True):
        expr = re.sub(r'(?<![\w."])' + re.escape(name) + r'(?![\w"])', variables[name], expr)
    return expr


def lua_string_value(expr, variables):
    """Evaluate a key expression made of "strings" .. vars to plain text."""
    out = ""
    for p in (p.strip() for p in expr.split("..")):
        if p.startswith('"') and p.endswith('"'):
            out += p[1:-1]
        elif p in variables and variables[p].startswith('"'):
            out += variables[p].strip('"')
        else:
            return None
    return out


def normalize(keys):
    return " + ".join(k.strip() for k in keys.split("+") if k.strip())


def pretty(keys):
    # the laptop Copilot key sends Shift+Super+F23 (keycode 201)
    if normalize(keys).upper() == "SUPER + SHIFT + CODE:201":
        return "COPILOT KEY"
    return " + ".join(KEY_NAMES.get(k, k.upper() if len(k) == 1 else k) for k in normalize(keys).split(" + "))


# The layout switch key chosen on Settings > Input (an xkb grp:* option in input:kb_options).
SWITCH_KEYS = {"grp:alt_shift_toggle": "ALT + SHIFT", "grp:ctrl_shift_toggle": "CTRL + SHIFT",
               "grp:caps_toggle": "CAPS LOCK", "grp:toggle": "RIGHT ALT", "grp:win_space_toggle": "SUPER + SPACE",
               "grp:alt_space_toggle": "ALT + SPACE", "grp:ctrl_alt_toggle": "CTRL + ALT"}


def layout_switch_key():
    """Pretty name of the layout switch key, or None. Live value first, then the
    value saved by Settings (hypr-settings.json), then hyprland.lua."""
    opts = None
    try:
        r = subprocess.run(["hyprctl", "-j", "getoption", "input:kb_options"], capture_output=True, text=True, timeout=3)
        opts = json.loads(r.stdout).get("str")
    except (OSError, ValueError, subprocess.SubprocessError, AttributeError):
        pass
    if opts is None:
        try:
            opts = json.load(open(os.path.join(HOME, ".config/sunbird/hypr-settings.json"), encoding="utf-8")).get("input:kb_options")
        except (OSError, ValueError, AttributeError):
            pass
    if opts is None:
        try:
            m = re.search(r'kb_options\s*=\s*"([^"]*)"', open(SOURCES[0], encoding="utf-8").read())
            opts = m.group(1) if m else ""
        except OSError:
            opts = ""
    for o in str(opts).split(","):
        o = o.strip()
        if o.startswith("grp:"):
            return SWITCH_KEYS.get(o, o[4:].replace("_toggle", "").replace("_", " + ").upper())
    return None


def label_for(action):
    for pat, group, label in RULES:
        m = re.search(pat, action)
        if m:
            return group, label.format(*m.groups()) if m.groups() else label
    return "Other", re.sub(r"^hl\.dsp\.", "", action)


def load_state():
    try:
        return json.load(open(STATE, encoding="utf-8"))
    except (OSError, ValueError):
        return []


def load_custom():
    try:
        return json.load(open(CUSTOM, encoding="utf-8"))
    except (OSError, ValueError):
        return []


def save_custom(items):
    os.makedirs(os.path.dirname(CUSTOM), exist_ok=True)
    json.dump(items, open(CUSTOM, "w", encoding="utf-8"), indent=1, ensure_ascii=False)


def lua_str(text):
    return json.dumps(text, ensure_ascii=False)


def collect():
    binds = []          # dicts in source order
    variables = {}
    for path in SOURCES:
        try:
            lines = open(path, encoding="utf-8").read().splitlines()
        except OSError:
            continue
        for line in lines:
            if line.lstrip().startswith("--"):
                continue
            code = re.sub(r'\s--\s.*$', "", line)
            if "for i = 1, 10" in code:
                binds.append({"bind": None, "pretty": "SUPER + 1 … 0", "group": "Workspaces",
                              "label": "Go to workspace 1-10", "action": "", "opts": "", "editable": False})
                binds.append({"bind": None, "pretty": "SUPER + SHIFT + 1 … 0", "group": "Workspaces",
                              "label": "Move window to workspace 1-10", "action": "", "opts": "", "editable": False})
                continue
            m = BIND.match(code)
            if m:
                args = split_args(m.group(1))
                if len(args) < 2 or ".. key" in args[0]:
                    continue
                keys = lua_string_value(args[0], variables)
                if keys is None:
                    continue
                # Not shortcuts: the lid switch, and bare Escape (it still reaches the app; non_consuming).
                if normalize(keys).startswith("switch:") or normalize(keys) == "Escape":
                    continue
                action = substitute(args[1], variables)
                opts = substitute(args[2], variables) if len(args) > 2 else ""
                group, label = label_for(action)
                binds.append({"bind": normalize(keys), "pretty": pretty(keys), "group": group,
                              "label": label, "action": action, "opts": opts,
                              "editable": not normalize(keys).split(" + ")[-1].startswith(("mouse", "XF86"))})
                continue
            mv = LOCAL.match(code)
            if mv and not mv.group(3).startswith(("hl.", "{", "function")):
                variables[mv.group(1) or mv.group(2)] = substitute(mv.group(3), variables)
    # Apply the user's changes on top.
    for ch in load_state():
        for b in binds:
            if b["bind"] == ch["from"]:
                b["bind"], b["pretty"] = ch["to"], pretty(ch["to"])
    for c in load_custom():
        binds.append({"bind": normalize(c["keys"]), "pretty": pretty(c["keys"]), "group": "Custom",
                      "label": c["name"], "action": "hl.dsp.exec_cmd(%s)" % lua_str(c["command"]),
                      "opts": "", "editable": True, "custom": True, "command": c["command"]})
    switch = layout_switch_key()
    if switch:
        binds.append({"bind": None, "pretty": switch, "group": "Keyboard",
                      "label": "Switch keyboard layout", "action": "", "opts": "", "editable": False})
    seen, out = set(), []
    for b in binds:
        k = (b["group"], b["label"], b["pretty"])
        if k not in seen:
            seen.add(k)
            out.append(b)
    order = ["Custom", "Apps", "Windows", "Workspaces", "Screenshots", "Session", "Keyboard", "Media keys", "Other"]
    out.sort(key=lambda b: order.index(b["group"]) if b["group"] in order else len(order))
    return out


def render(state, current):
    lines = ["-- Written by Sunbird Settings > Keybinds. Loaded last from hypr/sunbird.lua.",
             "-- Edits here are overwritten the next time a shortcut is changed in Settings.", ""]
    for ch in state:
        b = next((x for x in current if x["bind"] == ch["to"]), None)
        if not b:
            continue
        lines.append('pcall(hl.unbind, "%s")' % ch["from"])
        lines.append('hl.bind("%s", %s%s)' % (ch["to"], b["action"], (", " + b["opts"]) if b["opts"] else ""))
    for c in load_custom():
        lines.append('hl.bind("%s", hl.dsp.exec_cmd(%s))' % (normalize(c["keys"]), lua_str(c["command"])))
    os.makedirs(os.path.dirname(OVERRIDES), exist_ok=True)
    open(OVERRIDES, "w", encoding="utf-8").write("\n".join(lines) + "\n")


def cmd_set(old, new):
    old, new = normalize(old), normalize(new)
    current = collect()
    target = next((b for b in current if b["bind"] == old), None)
    if not target or not target["editable"]:
        return "error: this shortcut cannot be changed here"
    if new == old:
        return "ok"
    clash = next((b for b in current if b["bind"] == new), None)
    if clash:
        return "error: %s is already used by \"%s\"" % (pretty(new), clash["label"])
    if target.get("custom"):
        items = load_custom()
        for c in items:
            if normalize(c["keys"]) == old:
                c["keys"] = new
        lua = 'pcall(hl.unbind, "%s")\nhl.bind("%s", %s)' % (old, new, target["action"])
        r = subprocess.run(["hyprctl", "eval", lua], capture_output=True, text=True)
        if r.returncode != 0:
            return "error: Hyprland refused it: " + (r.stdout + r.stderr).strip()
        save_custom(items)
        render(load_state(), collect())
        return "ok"
    state = load_state()
    entry = next((c for c in state if c["to"] == old), None)
    if entry:
        entry["to"] = new
        if entry["from"] == new:
            state.remove(entry)
    else:
        state.append({"from": old, "to": new})
    lua = 'pcall(hl.unbind, "%s")\nhl.bind("%s", %s%s)' % (
        old, new, target["action"], (", " + target["opts"]) if target["opts"] else "")
    r = subprocess.run(["hyprctl", "eval", lua], capture_output=True, text=True)
    if r.returncode != 0:
        return "error: Hyprland refused it: " + (r.stdout + r.stderr).strip()
    os.makedirs(os.path.dirname(STATE), exist_ok=True)
    json.dump(state, open(STATE, "w", encoding="utf-8"), indent=1)
    target["bind"] = new
    render(state, current)
    return "ok"


def cmd_add(name, keys, command):
    name, keys, command = name.strip(), normalize(keys), command.strip()
    if not name or not command:
        return "error: give the shortcut a name and a command"
    if len(keys.split(" + ")) < 2:
        return "error: use at least one of SUPER / CTRL / ALT / SHIFT with a key"
    clash = next((b for b in collect() if b["bind"] == keys), None)
    if clash:
        return "error: %s is already used by \"%s\"" % (pretty(keys), clash["label"])
    r = subprocess.run(["hyprctl", "eval", 'hl.bind("%s", hl.dsp.exec_cmd(%s))' % (keys, lua_str(command))],
                       capture_output=True, text=True)
    if r.returncode != 0:
        return "error: Hyprland refused it: " + (r.stdout + r.stderr).strip()
    items = load_custom()
    items.append({"name": name, "keys": keys, "command": command})
    save_custom(items)
    render(load_state(), collect())
    return "ok"


def cmd_remove(keys):
    keys = normalize(keys)
    items = load_custom()
    rest = [c for c in items if normalize(c["keys"]) != keys]
    if len(rest) == len(items):
        return "error: no custom shortcut on " + pretty(keys)
    subprocess.run(["hyprctl", "eval", 'pcall(hl.unbind, "%s")' % keys], capture_output=True, text=True)
    save_custom(rest)
    render(load_state(), collect())
    return "ok"


def main():
    if len(sys.argv) == 5 and sys.argv[1] == "add":
        print(cmd_add(sys.argv[2], sys.argv[3], sys.argv[4]))
        return
    if len(sys.argv) == 3 and sys.argv[1] == "remove":
        print(cmd_remove(sys.argv[2]))
        return
    if len(sys.argv) == 2 and sys.argv[1] == "render":
        render(load_state(), collect())
        print("ok")
        return
    if len(sys.argv) == 4 and sys.argv[1] == "set":
        print(cmd_set(sys.argv[2], sys.argv[3]))
        return
    json.dump([{"group": b["group"], "label": b["label"], "keys": b["pretty"],
                "bind": b["bind"] or "", "editable": b["editable"], "custom": b.get("custom", False),
                "command": b.get("command", "")} for b in collect()], sys.stdout)


if __name__ == "__main__":
    main()
