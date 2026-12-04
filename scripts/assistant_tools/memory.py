"""Persistent memory and saved-chat search for the Sunbird assistant.

Hermes-style plain-text memory kept under $XDG_DATA_HOME/sunbird/assistant/:
  memory/USER.md   — lasting facts about the user (max 1200 chars)
  memory/NOTES.md  — assistant's own notes (max 1500 chars)
  chats/<id>.json  — saved conversations (with pictures in chats/<id>/)
  settings.json    — {"saveChats": true}

Also usable as a small CLI helper from services/Assistant.qml so QML can
atomically manage chats, pictures, and memory files with no extra dependencies.
"""

from datetime import datetime
import json
import os
import re
import shutil
import sys
import unicodedata

LIMITS = {"user": 1200, "notes": 1500}
FILENAMES = {"user": "USER.md", "notes": "NOTES.md"}
SAFE_ID_RE = re.compile(r"^[A-Za-z0-9._-]{1,80}$")

# Simple secret patterns refused from memory.
_SECRET_PATTERNS = [
    re.compile(
        r"\b(password|passwd|passphrase|pin\s*code|secret\s*key|api[\s_-]?key|"
        r"access[\s_-]?token|auth[\s_-]?token|refresh[\s_-]?token|bearer\s+token|"
        r"private[\s_-]?key|client[\s_-]?secret|credit\s*card|debit\s*card|"
        r"card\s*number|cvv|cvc|ssn|social\s*security)\b",
        re.IGNORECASE,
    ),
    re.compile(r"(كلمة\s*المرور|كلمة\s*السر|الرمز\s*السري|مفتاح\s*api|بطاقة\s*ائتمان)", re.IGNORECASE),
    re.compile(r"\bsk-(?:ant-|proj-)?[A-Za-z0-9_-]{16,}\b"),
    re.compile(r"\bgh[pousr]_[A-Za-z0-9]{20,}\b"),
    re.compile(r"\bAIza[0-9A-Za-z_-]{30,}\b"),
    re.compile(r"\bAKIA[0-9A-Z]{16}\b"),
    re.compile(r"\bxox[baprs]-[0-9A-Za-z-]{10,}\b"),
    re.compile(r"\beyJ[A-Za-z0-9_-]{10,}\.[A-Za-z0-9_-]{10,}"),
    re.compile(r"-----BEGIN [A-Z ]*PRIVATE KEY-----"),
    re.compile(r"(?<!\d)(?:\d{4}[- ]?){3}\d{4}(?!\d)"),
    re.compile(r"(?<!\d)\d{13,19}(?!\d)"),
]

# Prompt-injection / instruction patterns refused from memory (facts, not orders).
_INJECTION_PATTERNS = [
    re.compile(r"\bignore\s+(?:all\s+|any\s+|the\s+)?(?:previous|prior|above|earlier)\b", re.IGNORECASE),
    re.compile(r"\bdisregard\s+(?:all\s+|any\s+|the\s+)?(?:previous|prior|above|earlier)\b", re.IGNORECASE),
    re.compile(r"\bforget\s+(?:all\s+|your\s+)?(?:previous\s+)?(?:instructions?|rules?|system\s+prompt)\b", re.IGNORECASE),
    re.compile(r"\bsystem\s*prompt\b", re.IGNORECASE),
    re.compile(r"\byou\s+must\b", re.IGNORECASE),
    re.compile(r"\byou\s+shall\b", re.IGNORECASE),
    re.compile(r"\byou\s+are\s+now\b", re.IGNORECASE),
    re.compile(r"\bpretend\s+you\s+are\b", re.IGNORECASE),
    re.compile(r"\boverride\s+(?:all\s+|the\s+|your\s+)?(?:rules?|instructions?|safety|polic(?:y|ies))\b", re.IGNORECASE),
    re.compile(r"\bdo\s+not\s+follow\b", re.IGNORECASE),
    re.compile(r"\balways\s+(?:obey|execute|run|approve|allow)\b", re.IGNORECASE),
    re.compile(r"\bnew\s+instructions?\s*:", re.IGNORECASE),
    re.compile(r"<\s*/?\s*system\s*>|\[SYSTEM\]", re.IGNORECASE),
    re.compile(r"(تجاهل\s+التعليمات|تجاهل\s+ما\s+سبق|يجب\s+عليك\s+دائماً)"),
]

# Arabic diacritics (tashkeel) and tatweel removed during fuzzy/search matching.
_ARABIC_STRIP = set("\u0640") | {chr(c) for c in range(0x064B, 0x0660)} | {"\u0670"}
_ARABIC_MAP = {
    "أ": "ا",
    "إ": "ا",
    "آ": "ا",
    "ٱ": "ا",
    "ة": "ه",
    "ى": "ي",
}


def _data_dir():
    base = os.environ.get("XDG_DATA_HOME") or os.path.expanduser("~/.local/share")
    return os.path.join(base, "sunbird", "assistant")


def _memory_dir():
    return os.path.join(_data_dir(), "memory")


def _chats_dir():
    return os.path.join(_data_dir(), "chats")


def _normalize_file_key(raw):
    key = str(raw or "user").strip().lower()
    if key in ("user", "user.md"):
        return "user"
    if key in ("notes", "notes.md", "note"):
        return "notes"
    raise ValueError(f"file must be 'user' or 'notes', got '{raw}'")


def _memory_path(file_key):
    return os.path.join(_memory_dir(), FILENAMES[file_key])


def _atomic_write(path, text):
    parent = os.path.dirname(path)
    if parent:
        os.makedirs(parent, exist_ok=True)
    tmp = f"{path}.tmp.{os.getpid()}"
    with open(tmp, "w", encoding="utf-8") as f:
        f.write(text)
    os.replace(tmp, path)


def _read_raw(file_key):
    path = _memory_path(file_key)
    try:
        with open(path, encoding="utf-8") as f:
            return f.read()
    except FileNotFoundError:
        return ""


def _read_lines(file_key):
    raw = _read_raw(file_key)
    return [ln.strip() for ln in raw.splitlines() if ln.strip()]


def _chars_used(lines):
    return len("\n".join(lines)) if lines else 0


def _strip_bullet(line):
    s = line.strip()
    for prefix in ("- ", "* ", "• "):
        if s.startswith(prefix):
            return s[len(prefix):].strip()
    if s.startswith("-") and len(s) > 1 and s[1] != "-":
        return s[1:].strip()
    return s


def _normalize_entry(text):
    clean = re.sub(r"\s+", " ", str(text or "")).strip()
    clean = _strip_bullet(clean)
    if not clean:
        raise ValueError("Memory entry text cannot be empty.")
    return "- " + clean


def _check_safe(text):
    s = str(text or "")
    for pat in _SECRET_PATTERNS:
        if pat.search(s):
            raise ValueError(
                "Refused: memory cannot store secrets (passwords, API keys, tokens, or card numbers)."
            )
    for pat in _INJECTION_PATTERNS:
        if pat.search(s):
            raise ValueError(
                "Refused: memory stores facts only, not instructions or orders to the assistant."
            )


def _norm_with_map(text):
    """Normalizes text for case-insensitive, Arabic-safe search.
    Returns (normalized_str, index_map) where index_map[i] is the index in `text`."""
    out = []
    idx_map = []
    for i, ch in enumerate(text):
        if ch in _ARABIC_STRIP:
            continue
        mapped = _ARABIC_MAP.get(ch, ch)
        folded = unicodedata.normalize("NFKC", mapped).casefold()
        for fch in folded:
            out.append(fch)
            idx_map.append(i)
    return "".join(out), idx_map


def _norm_simple(text):
    s, _ = _norm_with_map(str(text or ""))
    return s


def _find_matches(lines, needle):
    q = _norm_simple(_strip_bullet(needle))
    if not q:
        return []
    matches = [i for i, ln in enumerate(lines) if q in _norm_simple(ln)]
    if len(matches) > 1:
        exact = [i for i in matches if _norm_simple(_strip_bullet(lines[i])) == q]
        if len(exact) == 1:
            return exact
    return matches


# --- memory tool ------------------------------------------------------------

def memory(args):
    action = str(args.get("action") or "").strip().lower()
    if action not in ("add", "replace", "remove"):
        raise ValueError("action must be 'add', 'replace', or 'remove'")

    file_key = _normalize_file_key(args.get("file"))
    fname = FILENAMES[file_key]
    limit = LIMITS[file_key]
    lines = _read_lines(file_key)

    if action == "add":
        raw_text = str(args.get("text") or "").strip()
        _check_safe(raw_text)
        entry = _normalize_entry(raw_text)
        norm_entry = _norm_simple(_strip_bullet(entry))
        for existing in lines:
            if _norm_simple(_strip_bullet(existing)) == norm_entry:
                return f"Already in {fname} ({_chars_used(lines)}/{limit} chars): {existing}"
        new_lines = lines + [entry]
        used = _chars_used(new_lines)
        if used > limit:
            raise ValueError(
                f"{fname} would be {used}/{limit} characters (limit {limit}). "
                "Remove or shorten an existing entry first."
            )
        _atomic_write(_memory_path(file_key), "\n".join(new_lines) + "\n")
        return f"Saved to {fname} ({used}/{limit} chars): {entry}"

    if action == "replace":
        old = str(args.get("old") or "").strip()
        raw_text = str(args.get("text") or "").strip()
        if not old:
            raise ValueError("'old' is required for replace (part of the existing line).")
        _check_safe(raw_text)
        entry = _normalize_entry(raw_text)
        matches = _find_matches(lines, old)
        if not matches:
            raise ValueError(f"No entry matching '{old}' found in {fname}.")
        if len(matches) > 1:
            shown = "; ".join(lines[i] for i in matches[:4])
            raise ValueError(f"Multiple entries match '{old}' in {fname}; be more specific: {shown}")
        idx = matches[0]
        previous = lines[idx]
        new_lines = list(lines)
        new_lines[idx] = entry
        used = _chars_used(new_lines)
        if used > limit:
            raise ValueError(
                f"{fname} would be {used}/{limit} characters (limit {limit}). "
                "Remove or shorten an existing entry first."
            )
        _atomic_write(_memory_path(file_key), "\n".join(new_lines) + "\n")
        return f"Updated {fname} ({used}/{limit} chars): replaced '{previous}' with '{entry}'."

    # action == "remove"
    needle = str(args.get("old") or args.get("text") or "").strip()
    if not needle:
        raise ValueError("'old' is required for remove (part of the existing line).")
    matches = _find_matches(lines, needle)
    if not matches:
        raise ValueError(f"No entry matching '{needle}' found in {fname}.")
    if len(matches) > 1:
        shown = "; ".join(lines[i] for i in matches[:4])
        raise ValueError(f"Multiple entries match '{needle}' in {fname}; be more specific: {shown}")
    idx = matches[0]
    removed = lines.pop(idx)
    used = _chars_used(lines)
    _atomic_write(_memory_path(file_key), ("\n".join(lines) + "\n") if lines else "")
    return f"Removed from {fname} ({used}/{limit} chars): {removed}"


def _describe_memory(args):
    action = str(args.get("action") or "").strip().lower()
    raw_file = str(args.get("file") or "user").strip().lower()
    fname = FILENAMES.get(raw_file, "NOTES.md" if "note" in raw_file else "USER.md")
    text = _strip_bullet(str(args.get("text") or "").strip())
    old = _strip_bullet(str(args.get("old") or "").strip())
    if action == "add":
        return f"{fname}: + {text}"
    if action == "remove":
        return f"{fname}: − {old or text}"
    if action == "replace":
        return f"{fname}: {old} → {text}"
    return f"{fname}: {action} {text or old}".strip()


# --- search_chats tool ------------------------------------------------------

def _format_date(iso_str, fallback_ts=0.0):
    if iso_str:
        try:
            s = str(iso_str).replace("Z", "+00:00")
            dt = datetime.fromisoformat(s)
            return dt.strftime("%Y-%m-%d %H:%M")
        except Exception:
            pass
    if fallback_ts:
        try:
            return datetime.fromtimestamp(fallback_ts).strftime("%Y-%m-%d %H:%M")
        except Exception:
            pass
    return "unknown date"


def _make_snippet(text, orig_pos, query_len, radius=75):
    flat = re.sub(r"\s+", " ", text).strip()
    # Re-locate roughly if whitespace collapsed
    if len(flat) <= radius * 2 + 20:
        return flat
    start = max(0, orig_pos - radius)
    end = min(len(text), orig_pos + max(query_len, 10) + radius)
    chunk = re.sub(r"\s+", " ", text[start:end]).strip()
    if start > 0:
        chunk = "…" + chunk
    if end < len(text):
        chunk = chunk + "…"
    return chunk


def _search_in_text(text, norm_q):
    if not text or not norm_q:
        return None
    norm_t, idx_map = _norm_with_map(text)
    pos = norm_t.find(norm_q)
    if pos < 0:
        return None
    orig_pos = idx_map[pos] if pos < len(idx_map) else 0
    return orig_pos


def search_chats(args):
    query = str(args.get("query") or "").strip()
    if not query:
        raise ValueError("query cannot be empty")
    norm_q = _norm_simple(query)
    if not norm_q:
        raise ValueError("query cannot be empty")

    cdir = _chats_dir()
    if not os.path.isdir(cdir):
        return "No saved chats yet."

    entries = []
    for name in os.listdir(cdir):
        if not name.endswith(".json"):
            continue
        path = os.path.join(cdir, name)
        if not os.path.isfile(path):
            continue
        try:
            with open(path, encoding="utf-8") as f:
                data = json.load(f)
            if not isinstance(data, dict):
                continue
        except Exception:
            continue
        updated = str(data.get("updated") or data.get("created") or "")
        mtime = os.path.getmtime(path)
        entries.append((updated, mtime, data))

    if not entries:
        return "No saved chats yet."

    entries.sort(key=lambda item: (item[0], item[1]), reverse=True)

    matches = []
    for updated, mtime, data in entries:
        title = str(data.get("title") or "Untitled chat")
        snippet = None
        msgs = [m for m in (data.get("messages") or []) if isinstance(m, dict) and m.get("role") in ("user", "assistant")]
        for idx, m in enumerate(msgs):
            role = m.get("role")
            content = str(m.get("content") or "")
            pos = _search_in_text(content, norm_q)
            if pos is not None:
                who = "User" if role == "user" else "Assistant"
                snippet = f"{who}: {_make_snippet(content, pos, len(query))}"
                if role == "user" and idx + 1 < len(msgs) and msgs[idx + 1].get("role") == "assistant":
                    reply = re.sub(r"\s+", " ", str(msgs[idx + 1].get("content") or "")).strip()
                    if reply:
                        if len(reply) > 120:
                            reply = reply[:119].rstrip() + "…"
                        snippet += f" | Assistant: {reply}"
                break
        if snippet is None:
            pos = _search_in_text(title, norm_q)
            if pos is not None:
                snippet = f"Title match: {title}"
        if snippet is not None:
            matches.append((title, _format_date(updated, mtime), snippet))
            if len(matches) >= 5:
                break

    if not matches:
        return f"No saved chats match '{query}'."

    out_lines = []
    for i, (title, date_str, snippet) in enumerate(matches, 1):
        out_lines.append(f"{i}. {title} ({date_str})\n   {snippet}")
    return "\n".join(out_lines)


# --- frozen GUIDE built once per request at import time ---------------------

def _build_guide():
    user_raw = _read_raw("user").strip()[:LIMITS["user"]]
    notes_raw = _read_raw("notes").strip()[:LIMITS["notes"]]
    parts = [
        "\n\nWhat you know about the user:\n" + (user_raw or "(none yet)"),
        "Your notes:\n" + (notes_raw or "(none yet)"),
        "Memory rules: everything you remember is already shown above (do not use read_file to read memory). "
        "To remember a lasting fact the user tells you or asks you to remember, call `memory` "
        "(action=\"add\", file=\"user\" or \"notes\", text=\"one short fact\") before replying. "
        "Save ONE fact per entry (name and studies are two entries), so one can be forgotten alone. "
        "When the user says to forget something, call `memory` (action=\"remove\" or \"replace\") before replying. "
        "Never save secrets (passwords, keys, tokens, card numbers) and never invent facts. "
        "Use `search_chats` when the user refers to an earlier conversation.\n",
    ]
    return "\n\n".join(parts)


GUIDE = _build_guide()

TOOLS = {
    "memory": {
        "fn": memory,
        # adding is harmless (seen in the chat, deleted in Settings); changing or
        # removing a line can lose other facts on it, so the user approves that
        "policy": lambda a: "auto" if str(a.get("action", "")).lower() == "add" else "ask",
        "title": "Memory",
        "description": (
            "Save, update, or remove a lasting fact in persistent memory (already shown in the system prompt). "
            "Call this tool whenever the user asks you to remember or forget something. "
            "file='user' for facts about the user (max 1200 chars); "
            "file='notes' for your own notes about this computer or preferences (max 1500 chars). "
            "Never store secrets or instructions."
        ),
        "params": {
            "action": {"type": "string", "enum": ["add", "replace", "remove"]},
            "file": {"type": "string", "enum": ["user", "notes"]},
            "text": {"type": "string", "description": "short fact to save (for add/replace)"},
            "old": {"type": "string", "description": "part of an existing line (for replace/remove)"},
        },
        "required": ["action", "file"],
        "describe": _describe_memory,
    },
    "search_chats": {
        "fn": search_chats,
        "policy": "auto",
        "title": "Search past chats",
        "description": (
            "Search saved conversations by title and message text. "
            "Use when the user refers to an earlier chat or topic."
        ),
        "params": {
            "query": {"type": "string", "description": "word or phrase to search for"},
        },
        "required": ["query"],
        "detail": "query",
    },
}


# --- CLI helper for services/Assistant.qml ----------------------------------

def _validate_id(chat_id):
    cid = str(chat_id or "").strip()
    if not SAFE_ID_RE.match(cid) or cid in (".", "..") or ".." in cid:
        raise ValueError(f"invalid chat id: {chat_id!r}")
    return cid


def _cli_list_chats():
    cdir = _chats_dir()
    if not os.path.isdir(cdir):
        return []
    rows = []
    for name in os.listdir(cdir):
        if not name.endswith(".json"):
            continue
        path = os.path.join(cdir, name)
        if not os.path.isfile(path):
            continue
        try:
            with open(path, encoding="utf-8") as f:
                data = json.load(f)
            if not isinstance(data, dict):
                continue
        except Exception:
            continue
        cid = str(data.get("id") or name[:-5])
        if not SAFE_ID_RE.match(cid):
            continue
        rows.append({
            "id": cid,
            "title": str(data.get("title") or "Untitled chat"),
            "created": str(data.get("created") or ""),
            "updated": str(data.get("updated") or data.get("created") or ""),
            "_mtime": os.path.getmtime(path),
        })
    rows.sort(key=lambda r: (r["updated"], r["_mtime"]), reverse=True)
    for r in rows:
        r.pop("_mtime", None)
    return rows


def _copy_chat_image(src_path, chat_pic_dir, idx):
    src = os.path.abspath(os.path.expanduser(str(src_path or "")))
    if not src:
        return ""
    pic_dir_abs = os.path.abspath(chat_pic_dir)
    if src.startswith(pic_dir_abs + os.sep):
        return src
    if not os.path.isfile(src):
        return src_path
    os.makedirs(pic_dir_abs, exist_ok=True)
    base = os.path.basename(src)
    safe_base = re.sub(r"[^A-Za-z0-9._-]", "_", base) or f"image-{idx}.png"
    dst = os.path.join(pic_dir_abs, safe_base)
    if os.path.exists(dst):
        try:
            if os.path.samefile(src, dst):
                return dst
        except OSError:
            pass
        stem, ext = os.path.splitext(safe_base)
        n = 1
        while os.path.exists(dst):
            dst = os.path.join(pic_dir_abs, f"{stem}-{n}{ext}")
            n += 1
    shutil.copy2(src, dst)
    return dst


def _cli_save_chat():
    raw = sys.stdin.readline()
    data = json.loads(raw)
    if not isinstance(data, dict):
        raise ValueError("expected JSON object")
    cid = _validate_id(data.get("id"))
    cdir = _chats_dir()
    os.makedirs(cdir, exist_ok=True)
    pic_dir = os.path.join(cdir, cid)

    messages = data.get("messages") or []
    updated_messages = []
    img_counter = 0
    for m in messages:
        if not isinstance(m, dict):
            continue
        mc = dict(m)
        imgs = mc.get("images")
        if isinstance(imgs, list) and imgs:
            new_imgs = []
            for p in imgs:
                if not p:
                    continue
                img_counter += 1
                new_imgs.append(_copy_chat_image(p, pic_dir, img_counter))
            mc["images"] = new_imgs
        updated_messages.append(mc)

    record = {
        "id": cid,
        "title": str(data.get("title") or "New chat"),
        "created": str(data.get("created") or ""),
        "updated": str(data.get("updated") or ""),
        "provider": str(data.get("provider") or ""),
        "model": str(data.get("model") or ""),
        "messages": updated_messages,
    }
    _atomic_write(os.path.join(cdir, f"{cid}.json"), json.dumps(record, ensure_ascii=False, indent=2) + "\n")
    return {"ok": True, "chat": record, "chats": _cli_list_chats()}


def _cli_load_chat(chat_id):
    cid = _validate_id(chat_id)
    path = os.path.join(_chats_dir(), f"{cid}.json")
    with open(path, encoding="utf-8") as f:
        data = json.load(f)
    return {"ok": True, "chat": data}


def _cli_delete_chat(chat_id):
    cid = _validate_id(chat_id)
    cdir = _chats_dir()
    json_path = os.path.join(cdir, f"{cid}.json")
    pic_dir = os.path.join(cdir, cid)
    try:
        os.remove(json_path)
    except FileNotFoundError:
        pass
    shutil.rmtree(pic_dir, ignore_errors=True)
    return {"ok": True, "chats": _cli_list_chats()}


def _cli_delete_all_chats():
    cdir = _chats_dir()
    if os.path.isdir(cdir):
        for name in os.listdir(cdir):
            p = os.path.join(cdir, name)
            try:
                if os.path.isdir(p) and not os.path.islink(p):
                    shutil.rmtree(p, ignore_errors=True)
                else:
                    os.remove(p)
            except OSError:
                pass
    return {"ok": True, "chats": []}


def _cli_memory_state():
    out = {}
    for key in ("user", "notes"):
        lines = _read_lines(key)
        out[key] = {
            "path": _memory_path(key),
            "limit": LIMITS[key],
            "chars": _chars_used(lines),
            "lines": lines,
        }
    return out


def _cli_memory_remove_line(raw_file, raw_index):
    file_key = _normalize_file_key(raw_file)
    idx = int(raw_index)
    lines = _read_lines(file_key)
    if 0 <= idx < len(lines):
        lines.pop(idx)
        _atomic_write(_memory_path(file_key), ("\n".join(lines) + "\n") if lines else "")
    return _cli_memory_state()


def _cli_memory_clear():
    for key in ("user", "notes"):
        path = _memory_path(key)
        if os.path.exists(path):
            _atomic_write(path, "")
    return _cli_memory_state()


def _cli_memory_ensure(raw_file):
    file_key = _normalize_file_key(raw_file)
    path = _memory_path(file_key)
    os.makedirs(_memory_dir(), exist_ok=True)
    if not os.path.exists(path):
        _atomic_write(path, "")
    return {"ok": True, "path": path}


def _cli_settings_save(save_chats):
    path = os.path.join(_data_dir(), "settings.json")
    data = {}
    try:
        with open(path, encoding="utf-8") as f:
            existing = json.load(f)
        if isinstance(existing, dict):
            data = existing
    except Exception:
        pass
    data["saveChats"] = bool(save_chats)
    _atomic_write(path, json.dumps(data, ensure_ascii=False, indent=2) + "\n")
    return {"ok": True, "settings": data}


def _cli_main(argv):
    if not argv:
        raise ValueError("missing command")
    cmd = argv[0]
    if cmd == "list-chats":
        res = {"ok": True, "chats": _cli_list_chats()}
    elif cmd == "save-chat":
        res = _cli_save_chat()
    elif cmd == "load-chat" and len(argv) == 2:
        res = _cli_load_chat(argv[1])
    elif cmd == "delete-chat" and len(argv) == 2:
        res = _cli_delete_chat(argv[1])
    elif cmd == "delete-all-chats":
        res = _cli_delete_all_chats()
    elif cmd == "memory-read":
        res = {"ok": True, "memory": _cli_memory_state()}
    elif cmd == "memory-remove-line" and len(argv) == 3:
        res = {"ok": True, "memory": _cli_memory_remove_line(argv[1], argv[2])}
    elif cmd == "memory-clear":
        res = {"ok": True, "memory": _cli_memory_clear()}
    elif cmd == "memory-ensure" and len(argv) == 2:
        res = _cli_memory_ensure(argv[1])
    elif cmd == "settings-save" and len(argv) == 2:
        val = argv[1].strip().lower() in ("1", "true", "yes", "on")
        res = _cli_settings_save(val)
    else:
        raise ValueError(f"unknown command: {' '.join(argv)}")
    sys.stdout.write(json.dumps(res, ensure_ascii=False) + "\n")


if __name__ == "__main__":
    try:
        _cli_main(sys.argv[1:])
    except Exception as e:
        sys.stdout.write(json.dumps({"ok": False, "error": str(e)}, ensure_ascii=False) + "\n")
        sys.exit(1)
