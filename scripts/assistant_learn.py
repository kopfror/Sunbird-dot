"""Learning from the black box (the user's idea, part 2).

`/learn` (or `/تعلم`) in the chat starts a review: the model gets a short
digest of the recent black-box records (assistant_blackbox.py) and looks
for tasks that could have gone better (many steps, errors, refusals, the
user stopping it, a slow answer). For each real improvement it writes ONE
lesson note in the notes vault (Assistant/Lessons/…, Obsidian-style with
[[links]]) through the normal write_note tool, so the user approves every
lesson before it is saved (no poisoned memory). Only the notes tools are
offered during a review.

Afterwards, before an ordinary request, the lessons that match it by
meaning are found (the notes index) and given to the model in the system
prompt, so it does the task the better way next time.

For the review, the strongest model available can be set in Settings
(assistant.learnProvider / assistant.learnModel); otherwise the chat's
model is used.
"""

import json
import os
import time
from datetime import datetime

LESSONS_FOLDER = "Assistant/Lessons"
DIGEST_CHARS = 9000          # what the review sees at most (small models: 16k context)
REVIEW_TOOLS = {"search_notes", "read_note", "list_notes", "write_note", "append_to_note", "link_notes"}
COMMANDS = ("/learn", "/تعلم", "/تعلّم")


def is_learn(text):
    t = str(text or "").strip().lower()
    return any(t == c or t.startswith(c + " ") for c in COMMANDS)


def _data_dir():
    base = os.environ.get("XDG_DATA_HOME") or os.path.expanduser("~/.local/share")
    return os.path.join(base, "sunbird", "assistant")


def _state_path():
    return os.path.join(_data_dir(), "learn-state.json")


def _last_reviewed():
    try:
        with open(_state_path()) as f:
            return json.load(f).get("reviewedUntil", "")
    except (OSError, ValueError):
        return ""


def mark_reviewed(until):
    try:
        os.makedirs(_data_dir(), exist_ok=True)
        with open(_state_path(), "w") as f:
            json.dump({"reviewedUntil": until, "at": datetime.now().isoformat(timespec="seconds")}, f)
    except OSError:
        pass


def _records(since):
    from assistant_blackbox import folder
    d = folder()
    out = []
    try:
        names = sorted(n for n in os.listdir(d) if n.endswith(".jsonl"))
    except OSError:
        return out
    for name in names[-14:]:                       # two weeks at most
        try:
            with open(os.path.join(d, name), encoding="utf-8") as f:
                for line in f:
                    try:
                        r = json.loads(line)
                    except ValueError:
                        continue
                    if r.get("time", "") > since:
                        out.append(r)
        except OSError:
            continue
    return out


def _interesting(r):
    """Worth reviewing: it used tools, failed, was stopped, refused, or was slow."""
    steps = [s for s in r.get("steps", []) if "tool" in s]
    bad = [s for s in steps if s.get("outcome") in ("error", "denied", "timeout", "blocked")]
    return bool(steps) or r.get("outcome") != "done" or bad or r.get("seconds", 0) > 60


def _digest_one(r):
    lines = [f"[{r.get('time', '')[:16]}] asked: {r.get('user', '')[:300]}"]
    for s in r.get("steps", []):
        if "tool" in s:
            res = str(s.get("result", "")).replace("\n", " ")[:160]
            lines.append(f"  - tool {s['tool']} {json.dumps(s.get('args'), ensure_ascii=False)[:160]}"
                         f" -> {s.get('outcome', '?')} ({s.get('took', '?')} s){': ' + res if res else ''}")
        elif "say" in s:
            lines.append(f"  - said: {str(s['say']).replace(chr(10), ' ')[:200]}")
    lines.append(f"  = {r.get('outcome')} in {r.get('seconds')} s"
                 + (f", error: {r['error'][:150]}" if r.get("error") else ""))
    return "\n".join(lines)


def build_review(req):
    """Turns a /learn request into the review request. Returns (req, newest_time)
    or (None, message) when there is nothing to review."""
    since = _last_reviewed()
    recs = [r for r in _records(since) if _interesting(r) and not is_learn(r.get("user"))]
    if not recs:
        return None, ("Nothing new to learn from yet: no requests with tools, errors or "
                      "refusals since the last review.")
    parts, used = [], 0
    for r in reversed(recs):                        # newest first, until the budget is full
        d = _digest_one(r)
        if used + len(d) > DIGEST_CHARS:
            break
        parts.append(d)
        used += len(d)
    parts.reverse()
    newest = recs[-1].get("time", "")
    extra = str(req["messages"][-1].get("content", ""))
    focus = extra.split(None, 1)[1] if len(extra.split(None, 1)) > 1 else ""
    req["system"] = (
        "You are reviewing how you (the Sunbird assistant) handled the user's recent requests, "
        "to learn better ways. Below are records of what was asked and every step you took.\n"
        "Find at most 3 REAL improvements, for example: a task that took many steps but had a "
        "shorter way, a tool that failed and why, something the user refused (do not do it that "
        "way again), a slow answer. Only use what the records show; never invent.\n"
        "For each improvement: first search_notes to see if a lesson about it already exists "
        "(then append_to_note instead of a new note). Otherwise call write_note with name "
        f"'{LESSONS_FOLDER}/Lesson - <short topic>' and content:\n"
        "#lesson\n**When:** <the situation>\n**Better way:** <exact steps or tool to use>\n"
        "**Why:** <what happened in the record>\nRelated: [[<topic>]]\n"
        "Write the lesson in the language the user used in those requests. The user approves each "
        "note. If nothing is worth learning, say so and write nothing. End with a short summary "
        "for the user, written in the same language as the records (Arabic records: Arabic; "
        "otherwise English) — never in any other language."
        + (f"\nThe user asked to focus on: {focus}" if focus else "")
    )
    req["messages"] = [{"role": "user", "content": "Records:\n\n" + "\n\n".join(parts)}]
    req["tools"] = True
    # A stronger model for the review, if one is set in Settings.
    try:
        base = os.environ.get("XDG_CONFIG_HOME") or os.path.expanduser("~/.config")
        with open(os.path.join(base, "sunbird", "config.json")) as f:
            cfg = json.load(f).get("assistant") or {}
        if cfg.get("learnModel"):
            req["provider"] = cfg.get("learnProvider") or req.get("provider")
            req["model"] = cfg["learnModel"]
            req["baseUrl"] = cfg.get("learnUrl") or (req.get("baseUrl") if req["provider"] == req.get("provider") else "")
    except (OSError, ValueError):
        pass
    return req, newest


def lessons_for(text, limit=2, min_score=0.30):
    """Lessons that match this request by meaning, as a short prompt block ("" if none)."""
    text = str(text or "").strip()
    if len(text) < 4:
        return ""
    try:
        from assistant_tools.notes import _idx, _vault_real
        lessons_dir = os.path.join(_vault_real(create=False), *LESSONS_FOLDER.split("/"))
        if not os.path.isdir(lessons_dir) or not any(n.endswith(".md") for n in os.listdir(lessons_dir)):
            return ""                                 # no lessons yet: skip the search entirely
        res = _idx().search_notes(text, k=8, sync=True)
    except Exception:
        return ""
    picked, seen = [], set()
    for item in res.get("results") or []:
        note = item.get("note", "")
        if not note.startswith(LESSONS_FOLDER + "/") or note in seen or item.get("score", 0) < min_score:
            continue
        seen.add(note)
        try:
            with open(os.path.join(_vault_real(create=False), note + ".md"), encoding="utf-8") as f:
                body = f.read().strip()[:700]
        except OSError:
            body = item.get("snippet", "")
        picked.append(f"[[{note}]]\n{body}")
        if len(picked) >= limit:
            break
    if not picked:
        return ""
    return ("Lessons you saved from earlier tasks that may apply here (follow them unless the "
            "situation is different):\n\n" + "\n\n".join(picked))
