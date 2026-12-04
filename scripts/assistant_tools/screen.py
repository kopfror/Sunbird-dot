"""Tool to capture the screen so the assistant can see what the user sees."""

import json
import shutil
import os
import time

from ._util import _ipc, _run

GUIDE = (
    'When the user refers to "this", "here", "on my screen", or "this error" '
    "without attaching a picture, call look_at_screen first."
)


def _pic_dir():
    base = os.environ.get("XDG_CACHE_HOME") or os.path.expanduser("~/.cache")
    d = os.path.join(base, "sunbird", "assistant")
    os.makedirs(d, exist_ok=True)
    return d


def _panel_is_open():
    try:
        raw = _ipc("assistant", "state")
        data = json.loads(raw)
        return isinstance(data, dict) and bool(data.get("open"))
    except Exception:
        return False


def _focused_monitor_info():
    code, out, _ = _run(["hyprctl", "monitors", "-j"], 10)
    if code != 0 or not out.strip():
        return None
    try:
        monitors = json.loads(out)
    except json.JSONDecodeError:
        return None
    for m in monitors:
        if isinstance(m, dict) and m.get("focused") and m.get("name"):
            return m
    return None


def _focused_monitor():
    m = _focused_monitor_info()
    return str(m["name"]) if m else ""


MAX_SIDE = 1568      # the same as assistant.py: the model sees exactly this picture


def _remember(path, mon):
    """Shrinks the shot to what the model sees and remembers where it came from, so
    places given in its pixels (the draw tool) land on the right spot on the screen."""
    w, h = int(mon["width"]), int(mon["height"])
    f = min(1.0, MAX_SIDE / max(w, h))
    size = [max(1, round(w * f)), max(1, round(h * f))]
    full = ""
    if f < 1.0:
        full = path[:-4] + "-full.png"          # kept for reading words on it (the draw tool), at full size
        shutil.copyfile(path, full)
        _run(["magick", path, "-resize", f"{size[0]}x{size[1]}!", path], 30)
    sc = float(mon.get("scale") or 1)
    info = {"time": time.time(), "monitor": mon["name"], "x": mon["x"], "y": mon["y"],
            "w": w / sc, "h": h / sc, "size": size, "path": path, "full": full, "f": f}
    with open(os.path.join(_pic_dir(), "last-shot.json"), "w") as fh:
        json.dump(info, fh)
    return size


def look_at_screen(args):
    which = str(args.get("which") or "focused").strip().lower()
    if which not in ("focused", "all"):
        raise ValueError("which must be 'focused' or 'all'")

    out_path = os.path.join(_pic_dir(), f"screen-{int(time.time() * 1000)}.png")
    mon = _focused_monitor_info() if which == "focused" else None
    monitor = str(mon["name"]) if mon else ""
    cmd = ["grim", "-o", monitor, out_path] if monitor else ["grim", out_path]

    was_open = _panel_is_open()
    if was_open:
        try:
            _ipc("assistant", "close")
            time.sleep(0.35)
        except Exception:
            was_open = False

    try:
        code, out, err = _run(cmd, 15)
        if code != 0:
            raise RuntimeError((err or out).strip() or "grim failed to capture the screen")
        if not os.path.isfile(out_path) or os.path.getsize(out_path) == 0:
            raise RuntimeError("screenshot file was not created")
    finally:
        if was_open:
            try:
                _ipc("assistant", "open")
            except Exception:
                pass

    target = f"focused monitor ({monitor})" if monitor else (
        "all monitors" if which == "all" else "the screen"
    )
    size_note = ""
    if mon:
        try:
            size = _remember(out_path, mon)
            size_note = f" The picture is {size[0]}x{size[1]} pixels; places on it (x, y) are in these pixels."
        except Exception:
            pass
    return {
        "text": f"Captured {target} to {out_path}.{size_note}",
        "images": [out_path],
    }


def _describe_screen(args):
    which = str(args.get("which") or "focused").strip().lower()
    return "all monitors" if which == "all" else "focused monitor"


TOOLS = {
    "look_at_screen": {
        "fn": look_at_screen,
        "policy": "auto",
        "title": "Look at the screen",
        "description": (
            "Take a screenshot so you can see what is on the user's screen right now. "
            "Use 'focused' (default) for the active monitor or 'all' for all monitors."
        ),
        "params": {
            "which": {
                "type": "string",
                "enum": ["focused", "all"],
                "description": "focused (default) or all monitors",
            }
        },
        "describe": _describe_screen,
    },
}
