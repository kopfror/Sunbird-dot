"""The assistant's "black box": a plain record of how every request went.

One JSON line per request in
  $XDG_DATA_HOME/sunbird/assistant/blackbox/YYYY-MM-DD.jsonl
with: when, provider/model, what the user asked, every step the assistant
took (its text, each tool call with arguments, the approval, the result,
timings), how it ended, tokens. No model is involved: this is a recorder.
It is the raw material for the learning step ("how could this have been done
better?"), which reads these files later.

Private by design: stays on this computer, secrets are masked before
writing, files older than `blackboxDays` (Settings, default 30; 0 = never) are deleted,
and `blackbox: false` in Settings turns it off.
"""

import json
import os
import re
import time
from datetime import datetime

MAX_TEXT = 4000            # characters kept per text / tool result

_SECRET_PATTERNS = [
    (re.compile(r"\bsk-(?:ant-|proj-)?[A-Za-z0-9_\-]{16,}"), "[key]"),
    (re.compile(r"\b(?:ghp|gho|ghu|ghs|ghr)_[A-Za-z0-9]{20,}|\bgithub_pat_[A-Za-z0-9_]{20,}"), "[token]"),
    (re.compile(r"\bAKIA[0-9A-Z]{16}\b"), "[key]"),
    (re.compile(r"\bxox[abpr]-[A-Za-z0-9-]{10,}"), "[token]"),
    (re.compile(r"\bAIza[0-9A-Za-z_\-]{30,}"), "[key]"),
    (re.compile(r"\beyJ[A-Za-z0-9_\-]{10,}\.[A-Za-z0-9_\-]{10,}\.[A-Za-z0-9_\-]{5,}"), "[token]"),
    (re.compile(r"(?i)\b(password|passwd|pass|pwd|كلمة السر|كلمة المرور|secret|token|api[_ -]?key)"
                r"(\s*[:=]\s*|\s+(?:is|هي)\s+)(\S+)"), r"\1\2[hidden]"),
    (re.compile(r"\b(?:\d[ -]?){13,19}\b"), "[number]"),          # card-like numbers
    (re.compile(r"-----BEGIN [A-Z ]*PRIVATE KEY-----[\s\S]*?-----END [A-Z ]*PRIVATE KEY-----"),
     "[private key]"),
]


def redact(text):
    s = str(text or "")
    for rx, rep in _SECRET_PATTERNS:
        s = rx.sub(rep, s)
    if len(s) > MAX_TEXT:
        s = s[:MAX_TEXT] + f" …[{len(s) - MAX_TEXT} more characters]"
    return s


def _redact_obj(obj):
    if isinstance(obj, dict):
        return {k: _redact_obj(v) for k, v in obj.items()}
    if isinstance(obj, list):
        return [_redact_obj(v) for v in obj]
    if isinstance(obj, str):
        return redact(obj)
    return obj


def _settings():
    try:
        base = os.environ.get("XDG_CONFIG_HOME") or os.path.expanduser("~/.config")
        with open(os.path.join(base, "sunbird", "config.json")) as f:
            return json.load(f).get("assistant") or {}
    except (OSError, ValueError):
        return {}


def folder():
    base = os.environ.get("XDG_DATA_HOME") or os.path.expanduser("~/.local/share")
    return os.path.join(base, "sunbird", "assistant", "blackbox")


class BlackBox:
    """Collects one request. Call event() with every emitted event, the
    tool hooks from run_calls, then close(outcome)."""

    def __init__(self, req):
        cfg = _settings()
        self.on = bool(cfg.get("blackbox", True))
        days = cfg.get("blackboxDays", 30)
        self.days = 30 if days is None else max(0, int(days))      # 0 = never delete
        self.t0 = time.monotonic()
        self.closed = False
        if not self.on:
            return
        msgs = req.get("messages") or []
        last_user = next((m for m in reversed(msgs) if m.get("role") == "user"), {})
        self.rec = {
            "time": datetime.now().astimezone().isoformat(timespec="seconds"),
            "provider": req.get("provider"), "model": req.get("model"),
            "tools": bool(req.get("tools")),
            "history": max(0, len(msgs) - 1),            # earlier messages in the chat
            "user": redact(last_user.get("content", "")),
            "pictures": len(last_user.get("images") or []),
            "steps": [], "outcome": "", "tokens": 0, "seconds": 0,
        }
        self._text = ""

    # --- hooks ---------------------------------------------------------------

    def event(self, ev):
        if not self.on or self.closed:
            return
        t = ev.get("t")
        if t == "delta":
            self._text += ev.get("text", "")
        elif t in ("step", "done", "error"):
            self._flush_text()
            if t in ("done", "error"):
                self.rec["outcome"] = t
            if t == "done":
                self.rec["tokens"] = ev.get("tokens", 0)
                if ev.get("note"):
                    self.rec["note"] = ev["note"]
            elif t == "error":
                self.rec["error"] = redact(ev.get("msg", ""))
        elif t == "notice":
            self.rec.setdefault("notices", []).append(ev.get("msg", ""))

    def tool_call(self, call):
        if not self.on or self.closed:
            return
        self._flush_text()
        self.rec["steps"].append({"tool": call.get("name"), "args": _redact_obj(call.get("args")),
                                  "at": round(time.monotonic() - self.t0, 1)})

    def tool_result(self, call, outcome, text="", pictures=0):
        """outcome: done | error | denied | timeout | blocked"""
        if not self.on or self.closed:
            return
        for step in reversed(self.rec["steps"]):
            if step.get("tool") == call.get("name") and "outcome" not in step:
                step.update({"outcome": outcome, "result": redact(text),
                             "took": round(time.monotonic() - self.t0 - step["at"], 1)})
                if pictures:
                    step["pictures"] = pictures
                break

    def _flush_text(self):
        if self._text.strip():
            self.rec["steps"].append({"say": redact(self._text.strip())})
        self._text = ""

    # --- end -----------------------------------------------------------------

    def close(self):
        """Writes the record. Outcome: done | error | stopped (by the user)."""
        if not self.on or self.closed:
            return
        self.closed = True
        self._flush_text()
        self.rec["outcome"] = self.rec.get("outcome") or "stopped"
        self.rec["seconds"] = round(time.monotonic() - self.t0, 1)
        try:
            d = folder()
            os.makedirs(d, mode=0o700, exist_ok=True)
            path = os.path.join(d, datetime.now().strftime("%Y-%m-%d") + ".jsonl")
            fd = os.open(path, os.O_WRONLY | os.O_CREAT | os.O_APPEND, 0o600)
            with os.fdopen(fd, "a", encoding="utf-8") as f:
                f.write(json.dumps(self.rec, ensure_ascii=False) + "\n")
            self._prune(d)
        except OSError:
            pass                                       # never break a chat over the log

    def _prune(self, d):
        if self.days == 0:              # "Never": the user keeps every record
            return
        cutoff = time.time() - self.days * 86400
        for name in os.listdir(d):
            p = os.path.join(d, name)
            if name.endswith(".jsonl") and os.path.getmtime(p) < cutoff:
                try:
                    os.remove(p)
                except OSError:
                    pass
