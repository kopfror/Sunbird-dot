"""show_image: Blue Line finds a real picture and shows it in the browser, doing it where the user can see: a new
browser window, the cursor goes to the address bar, the search is typed and sent, the Images tab is clicked, then the
real picture (a photo from Wikimedia Commons, so it is what was asked for) opens big in that tab.

Everything happens in a window it opened itself, on a search page, so it runs without asking. Clicks and typing in
the user's own windows stay with the hands tools (asked first).
"""

import json
import os
import shutil
import subprocess
import time
import urllib.parse
import urllib.request

from ._util import _run
from .hands import _PanelAside

GUIDE = ("To show what something really looks like (a real photo of a place, an animal, a thing), use show_image: it "
         "searches in the browser in front of the user and opens a real picture. Say a short line while it works.")

UA = "Sunbird-BlueLine/1.0 (desktop assistant)"


def _json(url):
    req = urllib.request.Request(url, headers={"User-Agent": UA})
    with urllib.request.urlopen(req, timeout=12) as r:
        return json.loads(r.read().decode("utf-8"))


def _find_picture(query):
    """(image url, title) of a real photo for `query` on Wikimedia Commons (its own search), else the lead picture of
    the English Wikipedia article."""
    q = urllib.parse.quote(f"{query} filetype:bitmap")
    try:
        j = _json("https://commons.wikimedia.org/w/api.php?action=query&format=json&generator=search&gsrnamespace=6"
                  f"&gsrlimit=6&gsrsearch={q}&prop=imageinfo&iiprop=url|size|mime&iiurlwidth=1800")
        pages = sorted((j.get("query") or {}).get("pages", {}).values(), key=lambda p: p.get("index", 99))
        for p in pages:
            ii = (p.get("imageinfo") or [{}])[0]
            if ii.get("mime") in ("image/jpeg", "image/png", "image/webp") and ii.get("width", 0) >= 500:
                return ii.get("thumburl") or ii.get("url"), p.get("title", "").replace("File:", "")
    except Exception:
        pass
    try:
        j = _json("https://en.wikipedia.org/w/api.php?action=query&format=json&generator=search&gsrlimit=3"
                  f"&gsrsearch={urllib.parse.quote(query)}&prop=pageimages&piprop=original")
        for p in sorted((j.get("query") or {}).get("pages", {}).values(), key=lambda p: p.get("index", 99)):
            if p.get("original", {}).get("source"):
                return p["original"]["source"], p.get("title", query)
    except Exception:
        pass
    return None, None


def _clients():
    code, out, _ = _run(["hyprctl", "-j", "clients"], 10)
    try:
        return json.loads(out) if code == 0 else []
    except ValueError:
        return []


def _glide(x, y, steps=14, secs=0.45):
    """Moves the real cursor to (x, y) in small steps, so the user sees where it goes."""
    code, out, _ = _run(["hyprctl", "-j", "cursorpos"], 5)
    try:
        p = json.loads(out)
        x0, y0 = p["x"], p["y"]
    except (ValueError, KeyError):
        x0, y0 = x, y
    for i in range(1, steps + 1):
        k = i / steps
        k = k * k * (3 - 2 * k)
        _run(["hyprctl", "dispatch", f"hl.dsp.cursor.move({{ x = {round(x0 + (x - x0) * k)}, y = {round(y0 + (y - y0) * k)} }})"], 5)
        time.sleep(secs / steps)


def _keys(*combo):
    cmd = ["wtype"]
    *mods, key = combo
    for m in mods:
        cmd += ["-M", m]
    cmd += ["-k", key]
    for m in reversed(mods):
        cmd += ["-m", m]
    _run(cmd, 10)


def _find_word(win, word):
    """Where `word` is written in the window (screen coordinates), read off a screenshot of it, or None."""
    x, y, w, h = win
    path = os.path.join(os.environ.get("XDG_RUNTIME_DIR", "/tmp"), "blueline-browse.png")
    if _run(["grim", "-g", f"{x},{y} {w}x{h}", path], 10)[0] != 0:
        return None
    code, out, _ = _run(["tesseract", path, "-", "-l", "eng", "--psm", "11", "tsv"], 30)
    best = None
    for line in out.splitlines()[1:]:
        f = line.split("\t")
        if len(f) < 12 or f[11].strip().lower() != word.lower():
            continue
        lx, ly, lw, lh = map(int, f[6:10])
        if ly > h * 0.45:                       # the tab row is near the top of the results
            continue
        if not best or ly < best[1]:
            best = (lx + lw / 2, ly + lh / 2)
    if not best:
        return None
    # grim takes logical pixels times the screen's scale: back to logical
    code, out, _ = _run(["hyprctl", "-j", "monitors"], 5)
    sc = 1.0
    try:
        for m in json.loads(out):
            if m["x"] <= x < m["x"] + m["width"] / m["scale"] and m["y"] <= y < m["y"] + m["height"] / m["scale"]:
                sc = float(m["scale"])
    except (ValueError, KeyError):
        pass
    return x + best[0] / sc, y + best[1] / sc


def show_image(args):
    query = str(args.get("query") or "").strip()
    if not query:
        raise ValueError("give query: what to show (like 'Mount Etna eruption')")
    for tool, pkg in (("brave", "brave-bin"), ("wtype", "wtype"), ("ydotool", "ydotool"), ("wl-copy", "wl-clipboard")):
        if not shutil.which(tool):
            raise RuntimeError(f"{tool} is missing (sudo pacman -S {pkg}).")
    url, title = _find_picture(query)
    if not url:
        raise RuntimeError(f"No real picture of {query!r} found on Wikimedia Commons or Wikipedia.")
    before = {c.get("address") for c in _clients()}
    with _PanelAside():
        subprocess.Popen(["brave", "--new-window", "about:blank"], stdout=subprocess.DEVNULL,
                         stderr=subprocess.DEVNULL, start_new_session=True)
        win = None
        for _ in range(40):
            time.sleep(0.25)
            new = [c for c in _clients() if c.get("address") not in before and "brave" in str(c.get("class", "")).lower()]
            if new:
                c = new[0]
                win = [c["at"][0], c["at"][1], c["size"][0], c["size"][1]]
                break
        if not win:
            raise RuntimeError("The browser window didn't open.")
        time.sleep(0.8)
        x, y, w, h = win
        _glide(x + w * 0.4, y + 52)                     # to the address bar
        _keys("ctrl", "l")
        time.sleep(0.2)
        _run(["wtype", "-d", "45", "--", query], 30)     # typed where it can be seen
        time.sleep(0.3)
        _keys("Return")
        time.sleep(3.2)
        spot = _find_word(win, "Images")
        if spot:
            _glide(*spot)
            time.sleep(0.2)
            _run(["ydotool", "click", "0xC0"], 5)
            time.sleep(2.8)
        # the real picture, big, in the same tab
        _glide(x + w * 0.4, y + 52, steps=8, secs=0.25)
        subprocess.run(["wl-copy", url], timeout=5)
        _keys("ctrl", "l")
        time.sleep(0.15)
        _keys("ctrl", "v")
        time.sleep(0.15)
        _keys("Return")
        time.sleep(0.5)
        _glide(x + w / 2, y + h / 2, steps=10, secs=0.3)
    return (f"Searched for {query!r} in the browser{' and opened Images' if spot else ''}, then opened a real "
            f"picture ({title}, Wikimedia) big in that window, in front of the user. Say in a short line what it shows.")


TOOLS = {
    "show_image": {
        "fn": show_image, "policy": "auto", "title": "Show a real picture", "companion_only": True,
        "description": ("Show the user a real picture of something in the browser: it searches where they can see "
                        "(cursor to the search bar, types, searches, opens Images), then opens a real photo of it "
                        "big. query: what to show, in English, a few words (Mount Etna eruption, red panda)."),
        "params": {"query": {"type": "string"}},
        "required": ["query"],
        "describe": lambda a: a.get("query", ""),
    },
}
