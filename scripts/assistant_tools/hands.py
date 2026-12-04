"""Hands: click, type, press keys and scroll in the user's apps, always after the user approves in the chat.

Clicks go where the model saw something on the last look_at_screen picture (x, y in its pixels, or the words
written on the button: read off the screen like the draw tool does). The cursor is put there with Hyprland
(exact, no mouse acceleration) and ydotool presses the button (/dev/uinput, the user is in the input group).
Typing and keys use wtype (any language, Arabic too). The chat panel is closed while acting, so the keys reach
the app the user was in, and opened again after.
"""

import json
import os
import shutil
import time

from ._util import HOME, _ipc, _run
from .draw import SHOT, _find_text

GUIDE = (
    "You can use the apps for the user with click, type_text, press_keys and scroll (the user approves each "
    "one). Before click, call look_at_screen and give the place on that picture (x, y) or the words written on "
    "what to click. Act one step at a time and look_at_screen again to check what happened before the next "
    "step. Never type passwords, card numbers or other secrets, and never press buy, send, delete or pay "
    "buttons unless the user asked for exactly that.")

_BUTTONS = {"left": "0xC0", "right": "0xC1", "middle": "0xC2"}
_MODS = {"ctrl": "ctrl", "control": "ctrl", "shift": "shift", "alt": "alt", "super": "logo", "win": "logo",
         "meta": "logo", "logo": "logo", "cmd": "logo"}
_KEYS = {"enter": "Return", "return": "Return", "esc": "Escape", "escape": "Escape", "tab": "Tab",
         "space": "space", "backspace": "BackSpace", "delete": "Delete", "del": "Delete", "up": "Up",
         "down": "Down", "left": "Left", "right": "Right", "home": "Home", "end": "End",
         "pageup": "Page_Up", "pagedown": "Page_Down", "insert": "Insert", "menu": "Menu"}


def _need(cmd, pkg):
    if not shutil.which(cmd):
        raise RuntimeError(f"{cmd} is missing (sudo pacman -S {pkg}).")


def _shot():
    try:
        with open(SHOT) as f:
            s = json.load(f)
    except (OSError, ValueError):
        s = None
    if not s or time.time() - s.get("time", 0) > 180:
        raise ValueError("Call look_at_screen first (no recent picture of the screen), then give the place on it.")
    return s


def _place(args):
    """Where to click, in Hyprland's screen coordinates, and a few words saying what was found."""
    s = _shot()
    text = str(args.get("text") or "").strip()
    if text:
        boxes = _find_text(s, text) if shutil.which("tesseract") else []
        if not boxes:
            raise ValueError(f"couldn't find {text!r} on the screen. Look again, or give x and y on the picture.")
        px, py, how = boxes[0]["x"], boxes[0]["y"], f"{text!r} found on the screen"
    else:
        try:
            px, py = float(args["x"]), float(args["y"])
        except (KeyError, TypeError, ValueError):
            raise ValueError("give x and y (pixels of the last look_at_screen picture) or the text to click")
        how = f"({px:.0f}, {py:.0f}) on the picture"
    sw, sh = s["size"]
    if not (0 <= px <= sw and 0 <= py <= sh):
        raise ValueError(f"({px:.0f}, {py:.0f}) is outside the picture ({sw}x{sh}).")
    gx = round(s["x"] + px / sw * s["w"])
    gy = round(s["y"] + py / sh * s["h"])
    return gx, gy, how


class _PanelAside:
    """Closes the chat panel while acting (so clicks and keys reach the app under it), opens it after."""

    def __enter__(self):
        self.was_open = False
        try:
            st = json.loads(_ipc("assistant", "state"))
            if isinstance(st, dict) and st.get("open"):
                _ipc("assistant", "close")
                self.was_open = True
                time.sleep(0.35)
        except Exception:
            pass
        return self

    def __exit__(self, *exc):
        if self.was_open:
            time.sleep(0.4)
            try:
                _ipc("assistant", "open")
            except Exception:
                pass
        return False


def _check(code, err, what):
    if code != 0:
        msg = (err or "").strip()
        if "uinput" in msg or "socket" in msg.lower():
            msg += " (ydotool needs its service: systemctl --user enable --now ydotool)"
        raise RuntimeError(f"{what} failed: {msg or 'no reason given'}")


def click(args):
    _need("ydotool", "ydotool")
    gx, gy, how = _place(args)
    button = str(args.get("button") or "left").lower()
    if button not in _BUTTONS:
        raise ValueError("button must be left, right or middle")
    times = 2 if args.get("double") else 1
    with _PanelAside():
        _run(["hyprctl", "dispatch", f"hl.dsp.cursor.move({{ x = {gx}, y = {gy} }})"], 10)
        time.sleep(0.08)
        code, _, err = _run(["ydotool", "click", "-D", "60", *[_BUTTONS[button]] * times], 10)
        _check(code, err, "the click")
        time.sleep(0.3)
    return (f"{'Double-clicked' if times == 2 else 'Clicked'} ({button}) at {how}. "
            "Call look_at_screen to see what happened before the next step.")


def type_text(args):
    _need("wtype", "wtype")
    text = str(args.get("text") or "")
    if not text:
        raise ValueError("nothing to type")
    with _PanelAside():
        code, _, err = _run(["wtype", "-d", "8", "--", text], 60)
        _check(code, err, "typing")
        if args.get("enter"):
            _run(["wtype", "-k", "Return"], 10)
    return f"Typed {len(text)} characters{' and pressed Enter' if args.get('enter') else ''}."


def _key_cmd(combo):
    parts = [p.strip() for p in str(combo).replace(" ", "").split("+") if p.strip()]
    if not parts:
        raise ValueError("no keys given")
    mods, key = [], parts[-1]
    for p in parts[:-1]:
        m = _MODS.get(p.lower())
        if not m:
            raise ValueError(f"{p!r} is not a modifier (ctrl, shift, alt, super)")
        mods.append(m)
    if key.lower() in _MODS and len(parts) == 1:
        raise ValueError("a modifier alone does nothing; give a key with it, like ctrl+s")
    key = _KEYS.get(key.lower(), key if len(key) > 1 else key.lower())
    if len(key) > 1 and key[0] in "fF" and key[1:].isdigit():
        key = "F" + key[1:]
    cmd = ["wtype"]
    for m in mods:
        cmd += ["-M", m]
    cmd += ["-k", key]
    for m in reversed(mods):
        cmd += ["-m", m]
    return cmd


def press_keys(args):
    _need("wtype", "wtype")
    combos = args.get("keys")
    combos = combos if isinstance(combos, list) else [combos]
    cmds = [_key_cmd(c) for c in combos]
    with _PanelAside():
        for cmd in cmds:
            code, _, err = _run(cmd, 10)
            _check(code, err, "the key press")
            time.sleep(0.12)
    return "Pressed " + ", ".join(map(str, combos)) + "."


def scroll(args):
    _need("ydotool", "ydotool")
    way = str(args.get("direction") or "down").lower()
    steps = max(1, min(30, int(args.get("amount") or 5)))
    if way not in ("up", "down", "left", "right"):
        raise ValueError("direction must be up, down, left or right")
    dy = {"up": steps, "down": -steps}.get(way, 0)
    dx = {"left": -steps, "right": steps}.get(way, 0)
    with _PanelAside():
        if args.get("x") is not None or args.get("text"):
            gx, gy, _ = _place(args)
            _run(["hyprctl", "dispatch", f"hl.dsp.cursor.move({{ x = {gx}, y = {gy} }})"], 10)
            time.sleep(0.08)
        code, _, err = _run(["ydotool", "mousemove", "-w", "-x", str(dx), "-y", str(dy)], 10)
        _check(code, err, "scrolling")
    return f"Scrolled {way} {steps} steps."


def _where(a):
    if a.get("text"):
        return f"on {a['text']!r}"
    if a.get("x") is not None:
        return f"at ({a.get('x')}, {a.get('y')}) on the screenshot"
    return ""


TOOLS = {
    "click": {
        "fn": click, "policy": "ask", "title": "Click on the screen",
        "description": ("Click in the user's apps. Give the place on the last look_at_screen picture (x, y in its "
                        "pixels) or the words written on what to click (text). Call look_at_screen before."),
        "params": {
            "x": {"type": "number", "description": "pixels of the last look_at_screen picture"},
            "y": {"type": "number"},
            "text": {"type": "string", "description": "the words written on the button or link, instead of x, y"},
            "button": {"type": "string", "enum": ["left", "right", "middle"]},
            "double": {"type": "boolean", "description": "double-click"},
        },
        "describe": lambda a: (("Double-click " if a.get("double") else "Click ")
                               + (f"({a['button']}) " if a.get("button") not in (None, "left") else "") + _where(a)),
    },
    "type_text": {
        "fn": type_text, "policy": "ask", "title": "Type in the app",
        "description": ("Type text into the app the user is in, where its cursor is (click the field first if "
                        "needed). Any language. enter: press Enter after."),
        "params": {"text": {"type": "string"}, "enter": {"type": "boolean"}},
        "required": ["text"],
        "describe": lambda a: (str(a.get("text") or "")[:200] + (" ⏎" if a.get("enter") else "")),
    },
    "press_keys": {
        "fn": press_keys, "policy": "ask", "title": "Press keys",
        "description": ("Press a key or shortcut in the app the user is in, like ctrl+s, alt+tab, enter, esc, f5, "
                        "ctrl+shift+t. Several in a row: a list."),
        "params": {"keys": {"anyOf": [{"type": "string"}, {"type": "array", "items": {"type": "string"}}]}},
        "required": ["keys"],
        "describe": lambda a: ", ".join(map(str, a.get("keys") if isinstance(a.get("keys"), list) else [a.get("keys")])),
    },
    "scroll": {
        "fn": scroll, "policy": "ask", "title": "Scroll",
        "description": ("Scroll the app under the mouse (or at x, y / text on the last look_at_screen picture). "
                        "amount: steps, 5 by default."),
        "params": {
            "direction": {"type": "string", "enum": ["up", "down", "left", "right"]},
            "amount": {"type": "integer"},
            "x": {"type": "number"}, "y": {"type": "number"}, "text": {"type": "string"},
        },
        "required": ["direction"],
        "describe": lambda a: f"{a.get('direction', 'down')} {a.get('amount') or 5} {_where(a)}".strip(),
    },
}
