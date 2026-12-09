#!/usr/bin/env python3
"""Hyprland options edited from Sunbird Settings.

  hypr-settings.py get                 JSON {path: value} for every option below
  hypr-settings.py apply '{"p": v}'    apply live (hyprctl eval), nothing saved
  hypr-settings.py save  '{"p": v}'    apply live and save to
                                       ~/.config/sunbird/hypr-settings.{json,lua}

hypr-settings.lua is loaded at the end of ~/.config/hypr/hyprland.lua, so saved
values win over the defaults written there. Paths use Hyprland's "a:b:c" names.
"""
import json
import os
import subprocess
import sys

HOME = os.path.expanduser("~")
STATE = os.path.join(HOME, ".config/sunbird/hypr-settings.json")
LUA = os.path.join(HOME, ".config/sunbird/hypr-settings.lua")

# Not a Hyprland option: a window rule for every window, so apps keep drawing
# (animations, spinners) while they are not focused or are covered.
RENDER_UNFOCUSED = "sunbird:render_unfocused"
RENDER_UNFOCUSED_DEFAULT = True

OPTIONS = [
    "general:layout", "general:gaps_in", "general:gaps_out", "general:border_size",
    "general:resize_on_border", "general:extend_border_grab_area",
    "decoration:rounding", "decoration:blur:enabled", "decoration:blur:size", "decoration:blur:passes",
    "decoration:shadow:enabled", "decoration:inactive_opacity", "animations:enabled",
    "input:repeat_delay", "input:repeat_rate", "input:sensitivity", "input:accel_profile",
    "input:touchpad:tap_to_click", "input:touchpad:natural_scroll",
    "input:touchpad:disable_while_typing", "input:kb_layout", "input:kb_options",
    "cursor:inactive_timeout",
    "plugin:hyprglass:glass_opacity",
    RENDER_UNFOCUSED,
]


def rule_lua(on):
    return ('hl.window_rule({ name = "sunbird-render-unfocused", match = { class = ".*" }, '
            'render_unfocused = %s })' % ("true" if on else "false"))


def saved_state():
    try:
        return json.load(open(STATE, encoding="utf-8"))
    except (OSError, ValueError):
        return {}


def get_one(path):
    if path == RENDER_UNFOCUSED:
        return bool(saved_state().get(RENDER_UNFOCUSED, RENDER_UNFOCUSED_DEFAULT))
    r = subprocess.run(["hyprctl", "-j", "getoption", path], capture_output=True, text=True)
    try:
        d = json.loads(r.stdout)
    except ValueError:
        return None
    for t in ("int", "float", "bool", "str"):
        if t in d:
            return d[t]
    if "css" in d:   # gaps: four equal sides printed back to back ("5555")
        css = d["css"].strip()
        parts = css.split()
        if len(parts) > 1:
            return int(float(parts[0]))
        n = len(css) // 4 if len(css) % 4 == 0 and len(css) >= 4 else len(css)
        try:
            return int(css[:n])
        except ValueError:
            return css
    return None


def lua_value(v):
    if isinstance(v, bool):
        return "true" if v else "false"
    if isinstance(v, (int, float)):
        return repr(v)
    return json.dumps(str(v), ensure_ascii=False)


def lua_key(k):
    return k if k.replace("_", "").isalnum() and not k[0].isdigit() else "[%s]" % json.dumps(k)


def to_lua(values):
    tree = {}
    extra = ""
    if RENDER_UNFOCUSED in values:
        extra = rule_lua(bool(values[RENDER_UNFOCUSED]))
        values = {k: v for k, v in values.items() if k != RENDER_UNFOCUSED}
    for path, v in values.items():
        node = tree
        parts = path.split(":")
        for p in parts[:-1]:
            node = node.setdefault(p, {})
        node[parts[-1]] = v

    def emit(t):
        return "{ " + ", ".join("%s = %s" % (lua_key(k), emit(v) if isinstance(v, dict) else lua_value(v))
                                for k, v in t.items()) + " }"
    out = "hl.config(%s)" % emit(tree) if tree else ""
    return "\n".join(x for x in (out, extra) if x)


def apply(values):
    if not values:
        return "ok"
    unknown = [p for p in values if p not in OPTIONS]
    if unknown:
        return "error: unknown option " + ", ".join(unknown)
    lua = to_lua(values)
    r = subprocess.run(["hyprctl", "eval", lua], capture_output=True, text=True)
    if r.returncode != 0:
        return "error: Hyprland refused it: " + (r.stdout + r.stderr).strip()
    return "ok"


def save(values):
    out = apply(values)
    if out != "ok":
        return out
    state = {k: v for k, v in saved_state().items() if k in OPTIONS}   # drop old names (tap-to-click)
    state.setdefault(RENDER_UNFOCUSED, RENDER_UNFOCUSED_DEFAULT)
    state.update(values)
    os.makedirs(os.path.dirname(STATE), exist_ok=True)
    json.dump(state, open(STATE, "w", encoding="utf-8"), indent=1)
    open(LUA, "w", encoding="utf-8").write(
        "-- Written by Sunbird Settings. Loaded at the end of ~/.config/hypr/hyprland.lua.\n"
        "-- Edits here are overwritten the next time Save is pressed in Settings.\n"
        + to_lua(state) + "\n")
    return "ok"


if __name__ == "__main__":
    if len(sys.argv) == 2 and sys.argv[1] == "get":
        json.dump({p: get_one(p) for p in OPTIONS}, sys.stdout)
    elif len(sys.argv) == 3 and sys.argv[1] in ("apply", "save"):
        vals = json.loads(sys.argv[2])
        print(apply(vals) if sys.argv[1] == "apply" else save(vals))
    else:
        print(__doc__)
        sys.exit(2)
