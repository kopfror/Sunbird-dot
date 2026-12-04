"""draw and see_photo: Blue Line draws on the screen while it talks, through its
on-screen character (modules/assistant/Companion.qml): cards (timelines, lists,
tables, flows, maps, maths, photos…) beside the window, and marks on things
(rings, arrows, underlines) placed in pixels of the latest screenshot.

The work is Roamies' own draw code (modules/assistant/companion/brain, AGPL-3.0,
run with Node); its result goes to the character as a "draw" event, and
Roamies' page draws it. The description below is adapted from Roamies' draw
tool (showcase/tauri/sidecar/tools.mjs); this file is also offered under the
AGPL-3.0. Offered only while the character is on (companion_only).
"""

import json
import os
import shutil
import subprocess
import time
import urllib.parse
import urllib.request
import uuid

from ._util import HOME, SHELL_DIR, _run, queue_event

HELPER = os.path.join(SHELL_DIR, "modules", "assistant", "companion", "brain", "blueline-draw.mjs")
CACHE = os.path.join(os.environ.get("XDG_CACHE_HOME") or os.path.join(HOME, ".cache"), "sunbird", "assistant")
SHOT = os.path.join(CACHE, "last-shot.json")
SEEN = os.path.join(CACHE, "seen-photos.json")


def _json(cmd):
    code, out, _ = _run(["hyprctl", "-j"] + cmd, 10)
    try:
        return json.loads(out) if code == 0 else None
    except ValueError:
        return None


def _windows():
    """The windows on the monitors' active workspaces, as [x, y, w, h] (front first)."""
    mons = _json(["monitors"]) or []
    active = {m.get("activeWorkspace", {}).get("id") for m in mons}
    wins = [c for c in (_json(["clients"]) or []) if c.get("mapped") and not c.get("hidden")
            and c.get("workspace", {}).get("id") in active]
    wins.sort(key=lambda c: c.get("focusHistoryID", 99))
    return [[c["at"][0], c["at"][1], c["size"][0], c["size"][1]] for c in wins]


def _front():
    w = _json(["activewindow"]) or {}
    if w.get("at") and w.get("size"):
        return [w["at"][0], w["at"][1], w["size"][0], w["size"][1]]
    return None


def _seen():
    try:
        with open(SEEN) as f:
            return json.load(f)
    except (OSError, ValueError):
        return []


# ---- finding words on the screen (Roamies does it with its hands helper; here: tesseract on the screenshot) ----
_OCR = {}
_AR_MARKS = str.maketrans("", "", "\u064b\u064c\u064d\u064e\u064f\u0650\u0651\u0652\u0640"
                                   "\u200b\u200c\u200d\u200e\u200f\u202a\u202b\u202c\u2066\u2067\u2068\u2069")


def _norm(w):
    w = str(w).translate(_AR_MARKS).strip(" .,:;!?()[]{}\"'«»،؛؟-").lower()
    return w.replace("أ", "ا").replace("إ", "ا").replace("آ", "ا").replace("ى", "ي").replace("ة", "ه")


def _words(shot):
    """[(text, x, y, w, h, line)] read from the screenshot, in pixels of the picture the model saw
    (read on the full-size copy when there is one: small text reads much better)."""
    full = shot.get("full") or ""
    src, k = (full, float(shot.get("f") or 1)) if full and os.path.isfile(full) else (shot["path"], 1.0)
    if src in _OCR:
        return _OCR[src]
    code, out, _ = _run(["tesseract", src, "-", "-l", "ara+eng", "--psm", "11", "tsv"], 60)
    words = []
    if code == 0:
        for row in out.splitlines()[1:]:
            c = row.split("\t")
            if len(c) >= 12 and c[11].strip() and c[10] not in ("-1",) and float(c[10] or 0) > 30:
                words.append((c[11], int(c[6]) * k, int(c[7]) * k, int(c[8]) * k, int(c[9]) * k,
                              (c[2], c[3], c[4])))
    path = src
    _OCR.clear()
    _OCR[path] = words
    return words


def _same(want, seen):
    """A word read off the screen matches: the same, inside it, or one or two letters misread."""
    if not want or not seen:
        return False
    if want == seen or (len(want) >= 3 and want in seen):
        return True
    import difflib
    return len(want) >= 4 and difflib.SequenceMatcher(None, want, seen).ratio() >= 0.8


def _find_text(shot, text, every=False):
    """Boxes {x, y, w, h} (centre and size, screenshot pixels) where the words of `text` are on screen."""
    words = _words(shot) if shot and shot.get("path") and os.path.isfile(shot["path"]) else []
    want = [_norm(t) for t in str(text).split() if _norm(t)]
    if not want or not words:
        return []
    found = []
    for i, (t, x, y, w, h, line) in enumerate(words):
        if not _same(want[0], _norm(t)):
            continue
        # the other words of the phrase on the same line (any order: Arabic may come out right to left)
        group = [(x, y, w, h)]
        rest = list(want[1:])
        for t2, x2, y2, w2, h2, line2 in words:
            if not rest:
                break
            hit = next((r for r in rest if _same(r, _norm(t2))), None)
            if line2 == line and (x2, y2) != (x, y) and hit:
                rest.remove(hit)
                group.append((x2, y2, w2, h2))
        if rest:
            continue
        x0, y0 = min(g[0] for g in group), min(g[1] for g in group)
        x1, y1 = max(g[0] + g[2] for g in group), max(g[1] + g[3] for g in group)
        box = {"x": (x0 + x1) / 2, "y": (y0 + y1) / 2, "w": x1 - x0 + 6, "h": y1 - y0 + 6}
        if box not in found:
            found.append(box)
        if not every:
            break
    return found


_KINDS = {"target", "ring", "point", "frame", "underline", "strike", "check", "cross", "num", "label", "connect",
          "trace", "scroll", "spotlight", "arrow", "line", "curve", "write", "card", "note", "clip", "sources", "legend",
          "list", "mindmap", "photo", "bars", "graph", "timeline", "table", "flow", "map", "math", "geometry",
          "molecule", "model", "quiz", "type", "copy", "open", "handoff", "button", "emote", "sfx", "circle", "box"}
_ALIAS = {"circle": "ring", "box": "frame", "highlight": "frame", "rect": "frame", "rectangle": "frame"}


def _tidy(m):
    """A mark in the shapes models send: kind under another name ({type: ring}, {shape: circle}), one key
    holding the rest ({ring: {...}}), a bare kind ("check"), places as plain words (at: "Export")."""
    if isinstance(m, str):
        m = {"kind": m}
    if not isinstance(m, dict):
        return m
    if "kind" not in m:
        for k in ("type", "shape", "mark", "name"):
            v = m.get(k)
            if isinstance(v, str) and v.lower() in _KINDS | set(_ALIAS):
                m = {kk: vv for kk, vv in m.items() if kk != k}
                m["kind"] = v.lower()
                break
        else:
            keys = [k for k in m if k.lower() in _KINDS | set(_ALIAS)]
            if len(keys) == 1 and isinstance(m[keys[0]], dict):
                inner = m.pop(keys[0])
                m = dict(inner, **m, kind=keys[0].lower())
            elif m.get("at") or m.get("text"):
                m["kind"] = "ring"                      # a place and no kind: ring it
    if isinstance(m.get("kind"), str):
        m["kind"] = _ALIAS.get(m["kind"].lower(), m["kind"].lower())
    k = m.get("kind")
    words = lambda v: [str(x.get("text") or x.get("label") or x) if isinstance(x, dict) else str(x) for x in v]
    if k == "flow" and not m.get("nodes"):            # a list of steps for a flow: a chain of nodes
        src = m.pop("steps", None) or m.pop("items", None)
        if isinstance(src, list) and len(src) >= 2:
            m["nodes"] = [{"id": f"n{i + 1}", "text": t[:60]} for i, t in enumerate(words(src))]
    if k == "flow" and m.get("nodes") and not m.get("links"):
        ids = [n.get("id") for n in m["nodes"] if isinstance(n, dict)]
        m["links"] = [{"from": a, "to": b} for a, b in zip(ids, ids[1:]) if a and b]
    if k == "timeline":
        src = m.get("events") or m.pop("items", None) or []
        ev = []
        for x in src if isinstance(src, list) else []:
            if isinstance(x, dict):
                ev.append({"when": str(x.get("when") or x.get("label") or x.get("date") or x.get("year") or "")[:16],
                           "text": str(x.get("text") or x.get("event") or "")[:60]})
            elif isinstance(x, str):                    # "1916: what happened"
                w, _, t = x.partition(":")
                ev.append({"when": w.strip()[:16], "text": (t or w).strip()[:60]})
        if ev:
            m["events"] = ev
    if k == "quiz":
        if not m.get("questions") and (m.get("question") or m.get("options")):
            m["questions"] = [{"text": m.pop("question", "") or m.get("text", ""), "options": m.pop("options", []),
                               "answer": m.pop("answer", ""), **({"explain": m.pop("explain")} if m.get("explain") else {})}]
        for q in m.get("questions") or []:
            if isinstance(q, dict):
                if "question" in q and "text" not in q:
                    q["text"] = q.pop("question")
                opts = q.get("options") or []
                a = q.get("answer")
                if isinstance(a, int) and not isinstance(a, bool) and 0 <= a < len(opts):
                    q["answer"] = opts[a]                # the option's number: its words
                elif isinstance(a, str) and a not in opts:
                    hit = [o for o in opts if a.strip() in o or o in a]
                    if len(hit) == 1:
                        q["answer"] = hit[0]
    if k == "model":                                   # a flat ring sent as [w, w, thin]: it lies in x-z, so [w, thin, w]
        for q in m.get("parts") or []:
            sz = q.get("size") if isinstance(q, dict) else None
            if q.get("shape") == "torus" and isinstance(sz, list) and len(sz) == 3 and all(isinstance(v, (int, float)) for v in sz) \
                    and sz[2] < sz[1] * 0.5:
                q["size"] = [sz[0], sz[2], sz[1]]
            if isinstance(q, dict) and isinstance(q.get("label"), str) and len(q["label"]) > 22:
                q["label"] = q["label"].split(":")[0].strip()[:22]
    if k == "bars" and not m.get("bars") and isinstance(m.get("items"), list):
        m["bars"] = [{"label": str(x.get("label") or x.get("name") or ""), "value": x.get("value")}
                     for x in m.pop("items") if isinstance(x, dict)]
    for k in ("at", "to", "tie"):
        if isinstance(m.get(k), str) and m[k].strip():
            m[k] = {"text": m[k].strip()}
    return m


def _place_words(args, shot):
    """Every {text} place in the marks becomes pixels of the screenshot; marks with every: true are repeated.
    Returns lines for the model: what was found where (read off the screen, so the marks sit on it)."""
    missing, found = [], []
    for beat in args.get("beats") or []:
        out = []
        for m in [_tidy(x) for x in (beat.get("marks") or [])]:
            if not isinstance(m, dict):
                out.append(m)
                continue
            copies = [m]
            for key in ("at", "to", "tie"):
                place = m.get(key)
                if isinstance(place, dict) and place.get("text") and "x" not in place:
                    boxes = _find_text(shot, place["text"], bool(place.get("every") or m.get("every")))
                    if not boxes:
                        missing.append(place["text"])
                        continue
                    found.append(f"{place['text']!r} found on the screen ({len(boxes)} place"
                                 f"{'s' if len(boxes) > 1 else ''}), marked right on it")
                    copies = [dict(c, **{key: b}) for c in copies for b in (boxes if key == "at" else boxes[:1])]
            out.extend(copies)
        beat["marks"] = out
    if missing:
        raise ValueError("couldn't find these words on the screen: " + ", ".join(repr(t) for t in missing)
                         + ". Take a new look_at_screen (the screen may have changed), check the exact words, "
                         "or give x and y in pixels of the picture.")
    return found


def draw(args):
    if not shutil.which("node"):
        raise RuntimeError("Drawing needs Node.js (sudo pacman -S nodejs).")
    shot = None
    try:
        with open(SHOT) as f:
            s = json.load(f)
        if time.time() - s.get("time", 0) < 600:          # a screenshot from the last 10 minutes
            shot = s
    except (OSError, ValueError):
        pass
    for beat in args.get("beats") or []:
        if isinstance(beat, dict):
            beat["marks"] = [_tidy(x) for x in (beat.get("marks") or [])]
    try:                                        # what the model asked for, to trace a wrong drawing
        with open(os.path.join(CACHE, "last-draw.json"), "w") as f:
            json.dump(args, f, ensure_ascii=False)
    except OSError:
        pass
    found = _place_words(args, shot) if shot and shutil.which("tesseract") else []
    payload = {"args": args, "shot": shot, "windows": _windows(), "seen": _seen()}
    p = subprocess.run(["node", HELPER], input=json.dumps(payload), capture_output=True, text=True,
                       timeout=90, cwd=os.path.dirname(HELPER))
    try:
        res = json.loads(p.stdout or "{}")
    except ValueError:
        raise RuntimeError("the drawing helper failed: " + (p.stderr.strip()[-300:] or "no answer"))
    if res.get("error"):
        raise ValueError(res["error"])
    ev = {"type": "draw", "id": "d" + uuid.uuid4().hex[:8], "seg": 0, "beats": res.get("beats") or [],
          "edits": [], "last": True, "win": _front() if res.get("cards") else None, "busy": []}
    if args.get("deep"):
        ev["deep"] = True
    queue_event(ev)
    notes = found + (res.get("notes") or [])
    return ("Drawn on the screen: " + (res.get("parts") or "nothing") + "."
            + (" " + " ".join(notes) if notes else "")
            + " Your reply after this is shown once the drawing has played: never repeat its lines.")


def see_photo(args):
    """The picture a photo mark would show, for the model to look at before naming its parts."""
    query, url = str(args.get("query") or "").strip(), str(args.get("url") or "").strip()
    if not query and not url:
        raise ValueError("give query (a thing with a Wikipedia page) or url (a link to a picture)")
    title = query
    if not url:
        t = query.replace(" ", "_")
        page = "https://en.wikipedia.org/api/rest_v1/page/summary/" + urllib.parse.quote(t[:1].upper() + t[1:])
        req = urllib.request.Request(page, headers={"User-Agent": "sunbird-blue-line"})
        with urllib.request.urlopen(req, timeout=10) as r:
            j = json.load(r)
        url = ((j.get("thumbnail") or {}).get("source") or (j.get("originalimage") or {}).get("source") or "")
        title = j.get("title") or query
        if not url:
            raise ValueError(f"Wikipedia has no picture for {query!r}")
    req = urllib.request.Request(url, headers={"User-Agent": "sunbird-blue-line"})
    with urllib.request.urlopen(req, timeout=10) as r:
        data = r.read(800_001)
    if len(data) > 800_000:
        raise ValueError("that picture is too big")
    os.makedirs(CACHE, exist_ok=True)
    path = os.path.join(CACHE, "photo-" + uuid.uuid4().hex[:8] + ".img")
    with open(path, "wb") as f:
        f.write(data)
    key = ("url " + str(args.get("url")).strip()) if args.get("url") else \
        "query " + " ".join(query.lower().replace("_", " ").split())
    seen = [k for k in _seen() if k != key][-11:] + [key]
    with open(SEEN, "w") as f:
        json.dump(seen, f)
    return {"text": f"This is the picture a photo mark with {'this url' if args.get('url') else 'query ' + repr(query)} "
                    f"shows ({title}). To name its parts, draw that photo with labels [{{text, x, y}}]: x and y are "
                    "fractions of this picture, x from 0 at its left edge to 1 at its right, y from 0 at its top to 1 "
                    "at its bottom. Put each point on the middle of the part it names, and only name parts you can see.",
            "images": [path]}


# Roamies' draw description (showcase/tauri/sidecar/tools.mjs, AGPL-3.0, commit 5974ebb), adapted for Sunbird:
# places are found by reading the latest look_at_screen picture (no read_window ids), and type/copy/open/handoff/
# button are Blue Line's own tools here.
DESCRIPTION = (
    "Draw on the user's screen while you talk: you become a small pen that draws each beat's marks while its line "
    "is shown as a caption. One call holds a whole explanation or walkthrough; up to 12 beats, 40 marks each.\n"
    "beats [{say, marks, wait?}]: say is one line under 20 words, and your reply after draw never repeats or "
    "rephrases it (no restating the steps). 1 to 4 marks a beat, in the order you mention them. A mark is a kind "
    "plus that kind's fields below (exactly these field names).\n"
    "Places (at, to, tie), best first: {text}: exact words on screen (any language; look_at_screen first), found by "
    "reading the screen, so the mark lands right on them; every: true marks each place it appears. {x, y, w, h}: a "
    "thing's centre and size in pixels of your latest look_at_screen picture, for icons and shapes.\n"
    "Screen: target (a control to click), ring (one thing to notice; r: corner radius), point (a small spot or "
    "icon), frame (a region), underline or strike (key or outdated words), check, cross, num (step order), label "
    "(text beside something; any mark takes label), connect (at -> to; flow: true runs moving dots), trace (points: "
    "an odd-shaped group), scroll (dir), spotlight (one thing above all, sparingly), hover (with wait 'hover'), "
    "write (text, size: big words).\n"
    "Walkthroughs (how do I..., in Arabic: وريني كيف، كيف بعمل): a beat per step, each a labelled target with wait "
    "'click'; the next step starts after the user's click.\n"
    "Cards go beside the window. Each takes title, tie (what it explains) and card_size: small for an aside, large "
    "for something to read closely, full to fill the screen; normal by default:\n"
    "card (heading, text, items, sources); note (text); clip (title, text); sources ([{name, url}]); legend (keys "
    "[{tone, text}]); list (title, items): a checklist; mindmap (title, branches [{text, items: up to 6, tone}], 2 "
    "to 8): a topic's parts, opened by clicking.\n"
    "No photo cards: what a thing looks like is a 3D model.\n"
    "bars (bars [{label, value, tone}], unit): how much, biggest. graph (x_range, y_range, plots [{points, tone, "
    "label}], dots [{x, y, label}]): a curve or change over time. timeline (events [{when, text}]): when, in what "
    "order. table (columns [headings], rows [[one cell per column]], up to 6 by 12): comparing; the first column "
    "names each row, cells stay short, \"yes\" or \"no\" draws a tick or a cross.\n"
    "flow (nodes [{id, text, shape: box|round|diamond, tone}], links [{from, to, label, flow}], dir: down|right; "
    "animate: true moves dots on every link): a process, a chain of causes or a decision; round starts or ends, a "
    "diamond asks; flow: true dots show what travels; up to 16 nodes of a few words.\n"
    "map (region: world, a continent, or countries with commas; shade [{name, tone}], pins [{name, lat, lon}], "
    "routes [{from, to}] between pins): where; country outlines only, so cities, states and small countries are "
    "pins.\n"
    "math (steps [{tex, note}]): working, one LaTeX line a step (\\frac{a}{b}, \\sqrt{x}, x^{2}, x_{1}, \\left( "
    "\\right), \\text{words}, Greek, \\times \\cdot \\pm \\le \\ne \\approx \\pi \\infty; no \\begin, & or \\\\ "
    "line breaks); note: what changed. geometry (vertices [{id, x, y}] y up, lines [{from, to, label, dash}], "
    "angles [{at, from, to, label}], circles [{at, r, label}]): a figure.\n"
    "molecule (smiles, label): a compound. model (title, parts [{shape: box|sphere|cylinder|cone|torus, at [x,y,z], "
    "size [x,y,z], rot [x,y,z] in degrees, tone, label: 1 to 3 words, glow, motion}]): a physical thing or machine; each part is drawn in its tone's colour (give "
    "parts different tones: amber disk, sky jets, white core...), glow: true for what gives off light (a star, a hot disk, lava, a flame, a bulb) "
    "makes it bright with light spilling round it; use enough parts to look like the real thing. Keep it compact: about 4 units across, no part under a tenth of that, so every part shows (a solar system: planets "
    "big and close together, not to scale) (y is up; a "
    "torus lies flat like a ring on a table, size [width, thickness, width]) (a flow beside it "
    "only if it runs in stages); motion {do: spin|orbit|slide|pulse, axis, around, to, secs} shows it working: "
    "slide goes at -> to and back, orbit circles \"around\", spin turns in place (a ball looks still), pulse swells.\n"
    "quiz (questions [{text, options: 2 to 4, answer: the right option word for word, explain}], up to 6): \"test "
    "me\"; say a line and stop: never ask the questions in words too.\n"
    "deep: true ONLY when the user's own words ask for depth (\"explain X in depth\", \"teach me how...\", \"walk me "
    "through...\", بالتفصيل، خطوة خطوة), never for a plain \"what is X\": one big card at a time, "
    "each replacing the last; 4 to 10 beats of a card each: the big picture, a stage per card, a short summary.\n"
    "Also: emote (name: hype|wave|upset|remind|motivate), sfx (name). tone: accent, teal, amber, coral, lilac, sky, "
    "lime, red, white.\n"
    "A drawing stays until the user asks something new, stops you, presses Esc, the window changes or the next one "
    "replaces it; keep: true keeps the cards up when adding to them. At most 8 cards show at once (one more closes "
    "the oldest), so use the fewest.")

# Roamies' system prompt, its paragraph on drawing (showcase/tauri/sidecar/sidekick.mjs), adapted.
GUIDE = (
    "Show, don't just tell. How to do something in an app: walk them through it with draw, a beat per step. What "
    "or where something on screen is: mark it with draw (ring, frame, label, point) instead of describing where it "
    "is. Explaining, comparing or teaching something: draw it without being asked, on two or three cards that "
    "carry it, all in the first beat so they come up together side by side, while you say the short version, and never repeat a card's content as \"- \" points. Pick the card "
    "by the question. How something works or happens: a model with moving parts for a physical thing (an engine, a "
    "piston, a heart, a pulley), with a flow beside it only when it also runs in stages; a flow for a process, a "
    "chain of causes or a decision. What a physical thing is or looks like (a black hole, a volcano, a planet, an "
    "atom, a cell, a tooth): a model of it with its main parts labelled (a cut-away for what's inside), beside a short "
    "card. Never a photo card: things are drawn as 3D models (when they want to see the real thing, a real photo, use show_image: it opens one in the browser). Comparing two or more things: table. How many, how much, biggest or fastest: "
    "bars (graph for a curve or a change over time). Where a place is: map. When, in what order: timeline. Solving "
    "or working out maths: math, a step per line (geometry for a figure with angles or lengths). The parts of a "
    "thing: a model with each part labelled. \"Test me\" or \"quiz me\": quiz. A compound: molecule. Don't "
    "draw for a quick fact (a date, a capital, a score, a one-sentence definition), an opinion or advice, small "
    "talk, a yes or no, anything they asked for in one line or one sentence, or when they say not to: those are "
    "just said. Before you call draw, write one short line first: the answer to anything they said or asked "
    "besides the drawing, or what you're about to show. After draw, one short new line (a question, what's next) "
    "or nothing.")

# Every field of every kind, so the model writes the right names (shown only kind and at, it guessed items or
# steps for a flow and was refused, then tried again: Roamies gives its model the whole mark schema too).
_S, _N, _B = {"type": "string"}, {"type": "number"}, {"type": "boolean"}
_TRI = {"type": "array", "items": _N}
_TONE = {"type": "string", "enum": ["accent", "teal", "amber", "coral", "lilac", "sky", "lime", "red", "white"]}
_PLACE = {"type": "object", "properties": {"text": _S, "every": _B, "x": _N, "y": _N, "w": _N, "h": _N}}


def _list(props, req=None):
    return {"type": "array", "items": {"type": "object", "properties": props, **({"required": req} if req else {})}}


MARK_PROPS = {
    "kind": {"type": "string", "enum": sorted(_KINDS)},
    "at": _PLACE, "to": _PLACE, "tie": _PLACE,
    "label": _S, "text": _S, "r": _N, "n": {"type": "integer"}, "dir": {"type": "string", "enum": ["up", "down", "right"]},
    "tone": _TONE, "size": _N, "points": {"type": "array", "items": {"type": "array", "items": _N}},
    "card_size": {"type": "string", "enum": ["small", "normal", "large", "full"]},
    "name": _S, "url": _S, "query": _S, "title": _S, "heading": _S,
    "items": {"type": "array", "items": _S},
    "branches": _list({"text": _S, "items": {"type": "array", "items": _S}, "tone": _TONE}, ["text"]),
    "sources": _list({"name": _S, "url": _S}, ["name", "url"]),
    "x_range": _TRI, "y_range": _TRI,
    "plots": _list({"points": {"type": "array", "items": {"type": "array", "items": _N}}, "tone": _TONE, "label": _S}, ["points"]),
    "dots": _list({"x": _N, "y": _N, "label": _S}, ["x", "y"]),
    "keys": _list({"tone": _TONE, "text": _S}, ["tone", "text"]),
    "events": _list({"when": _S, "text": _S}, ["when", "text"]),
    "smiles": _S,
    "parts": _list({"shape": {"type": "string", "enum": ["box", "sphere", "cylinder", "cone", "torus"]}, "at": _TRI,
                    "size": _TRI, "rot": _TRI, "tone": _TONE, "label": _S, "glow": _B,
                    "motion": {"type": "object", "properties": {"do": {"type": "string", "enum": ["spin", "orbit", "slide", "pulse"]},
                                                                "axis": {"type": "string", "enum": ["x", "y", "z"]},
                                                                "around": _TRI, "to": _TRI, "secs": _N}}}, ["shape"]),
    "nodes": _list({"id": _S, "text": _S, "shape": {"type": "string", "enum": ["box", "round", "diamond"]}, "tone": _TONE}, ["id", "text"]),
    "links": _list({"from": _S, "to": _S, "label": _S, "flow": _B}, ["from", "to"]),
    "flow": _B, "animate": _B,
    "columns": {"type": "array", "items": _S},
    "rows": {"type": "array", "items": {"type": "array", "items": _S}},
    "bars": _list({"label": _S, "value": _N, "tone": _TONE}, ["label", "value"]),
    "unit": _S,
    "labels": _list({"text": _S, "x": _N, "y": _N}, ["text", "x", "y"]),
    "region": _S,
    "shade": _list({"name": _S, "tone": _TONE}, ["name"]),
    "pins": _list({"name": _S, "lat": _N, "lon": _N}, ["name", "lat", "lon"]),
    "routes": _list({"from": _S, "to": _S, "tone": _TONE}, ["from", "to"]),
    "steps": _list({"tex": _S, "note": _S}, ["tex"]),
    "vertices": _list({"id": _S, "x": _N, "y": _N}, ["id", "x", "y"]),
    "lines": _list({"from": _S, "to": _S, "label": _S, "dash": _B, "tone": _TONE}, ["from", "to"]),
    "angles": _list({"at": _S, "from": _S, "to": _S, "label": _S}, ["at", "from", "to"]),
    "circles": _list({"at": _S, "r": _N, "label": _S, "tone": _TONE}, ["at", "r"]),
    "questions": _list({"text": _S, "options": {"type": "array", "items": _S}, "answer": _S, "explain": _S},
                       ["text", "options", "answer"]),
}


TOOLS = {
    "draw": {
        "fn": draw, "policy": "auto", "title": "Draw", "companion_only": True,
        "description": DESCRIPTION,
        "params": {
            "beats": {"type": "array", "items": {"type": "object", "properties": {
                "say": {"type": "string"},
                "wait": {"type": "string", "enum": ["click", "hover"]},
                "marks": {"type": "array", "items": {"type": "object", "properties": MARK_PROPS,
                                                     "required": ["kind"]}}},
                "required": ["say", "marks"]}},
            "deep": {"type": "boolean"},
            "keep": {"type": "boolean"},
        },
        "required": ["beats"],
        "describe": lambda a: f"{len(a.get('beats') or [])} beat(s)",
    },
}
