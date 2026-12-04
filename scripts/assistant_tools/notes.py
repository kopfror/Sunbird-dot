"""Obsidian-compatible notes vault tools for the Sunbird assistant.

Vault defaults to ~/Notes (overridable via SUNBIRD_NOTES_DIR). Reading tools
use policy "local" (auto with Ollama, ask with online providers); writing tools
use policy "ask" and back up replaced/modified files to
~/.local/state/sunbird/assistant-backups before updating the semantic index.
"""

import importlib.util
import os
import re
import shutil
import tempfile
import time
import unicodedata

from ._util import SHELL_DIR, _cut

GUIDE = (
    "Notes vault tools (search_notes, read_note, write_note, append_to_note, link_notes, list_notes): "
    "use search_notes when the user asks about something they may have written; "
    "never invent what a note says — call read_note first. "
    "When saving knowledge, prefer one note per topic, link related notes with [[Note name]], "
    "and keep the user's language."
)

_INDEX_MOD = None


def _idx():
    """Lazily load scripts/notes-index.py as a module."""
    global _INDEX_MOD
    if _INDEX_MOD is None:
        path = os.path.join(SHELL_DIR, "scripts", "notes-index.py")
        spec = importlib.util.spec_from_file_location("_sunbird_notes_index", path)
        mod = importlib.util.module_from_spec(spec)
        spec.loader.exec_module(mod)
        _INDEX_MOD = mod
    return _INDEX_MOD


# --- vault path safety & atomic writes --------------------------------------

def _vault_real(create=True):
    return os.path.realpath(_idx().get_vault_dir(create=create))


def _clean_note_name(raw):
    s = str(raw or "").strip()
    if s.startswith("[[") and s.endswith("]]"):
        s = s[2:-2].strip()
    if "|" in s:
        s = s.split("|", 1)[0].strip()
    if "#" in s:
        s = s.split("#", 1)[0].strip()
    return unicodedata.normalize("NFC", s)


def _safe_note_path(raw_name, *, create_vault=True):
    """Resolve a note name strictly inside the vault; refuse ../ or symlink escapes.
    Returns (abs_path, note_id, title)."""
    name = _clean_note_name(raw_name)
    if not name:
        raise ValueError("note name is required")
    if "\x00" in name or "\n" in name or "\r" in name:
        raise ValueError("invalid characters in note name")
    if name.startswith(("/", "\\", "~")):
        raise ValueError("refused: note path must be relative to the notes vault")

    rel = name.replace("\\", "/").strip("/")
    parts = [p for p in rel.split("/") if p]
    if not parts:
        raise ValueError("note name is required")
    for part in parts:
        if part in (".", ".."):
            raise ValueError("refused: '..' path escapes outside the notes vault are not allowed")
        if part.startswith("."):
            raise ValueError("refused: hidden files and folders inside the vault cannot be accessed")

    if parts[-1].lower().endswith(".md"):
        parts[-1] = parts[-1][:-3]
    if not parts[-1] or parts[-1] in (".", ".."):
        raise ValueError("invalid note name")

    note_id = "/".join(parts)
    rel_md = note_id + ".md"

    vault = _vault_real(create=create_vault)
    joined = os.path.join(vault, *rel_md.split("/"))
    real = os.path.realpath(joined)
    if os.path.commonpath([vault, real]) != vault or real == vault:
        raise ValueError("refused: note path resolves outside the notes vault")

    # Also verify non-existent leaf's parent cannot escape via symlink
    parent_real = os.path.realpath(os.path.dirname(joined))
    if os.path.commonpath([vault, parent_real]) != vault:
        raise ValueError("refused: note folder resolves outside the notes vault")

    return real, note_id, parts[-1]


def _resolve_existing_note(raw_name):
    """Find an existing note by exact relative ID or by note title (basename).
    Returns (abs_path, note_id, title) or raises ValueError."""
    abs_path, note_id, title = _safe_note_path(raw_name, create_vault=True)
    if os.path.isfile(abs_path):
        return abs_path, note_id, title

    # Case-insensitive or title-only lookup inside the vault
    idx = _idx()
    vault = _vault_real(create=True)
    disk = idx.scan_vault(vault)
    target_k = idx.norm_key(note_id)
    for nid, info in disk.items():
        if idx.norm_key(nid) == target_k:
            return info["abs_path"], nid, info["title"]
    if "/" not in note_id:
        matches = [info for info in disk.values() if idx.norm_key(info["title"]) == target_k]
        if matches:
            matches.sort(key=lambda x: len(x["id"]))
            best = matches[0]
            return best["abs_path"], best["id"], best["title"]
    raise ValueError(f"note not found: '{note_id}'")


def _check_note_arg(raw_name):
    """Hard-limit guard check before asking the user."""
    if not str(raw_name or "").strip():
        return ""
    try:
        _safe_note_path(raw_name, create_vault=False)
    except ValueError as e:
        msg = str(e)
        if "refused:" in msg:
            return "escapes outside the notes vault"
    return ""


def _check_folder_arg(raw_folder):
    s = str(raw_folder or "").strip()
    if not s:
        return ""
    if s.startswith(("/", "\\", "~")) or "\x00" in s:
        return "escapes outside the notes vault"
    for p in s.replace("\\", "/").split("/"):
        if p == ".." or p.startswith("."):
            return "escapes outside the notes vault"
    return ""


def _backup_dir():
    base = os.environ.get("XDG_STATE_HOME") or os.path.expanduser("~/.local/state")
    return os.path.join(base, "sunbird", "assistant-backups")


def _backup(path):
    bdir = _backup_dir()
    os.makedirs(bdir, exist_ok=True)
    stamp = time.strftime("%Y%m%d-%H%M%S")
    name = os.path.basename(path)
    dest = os.path.join(bdir, f"{stamp}-{name}")
    i = 1
    while os.path.exists(dest):
        dest = os.path.join(bdir, f"{stamp}-{i}-{name}")
        i += 1
    shutil.copy2(path, dest)
    return dest


def _atomic_write_utf8(path, text):
    existed = os.path.exists(path)
    mode = os.stat(path).st_mode if existed else None
    parent = os.path.dirname(path)
    os.makedirs(parent, exist_ok=True)
    data = text.encode("utf-8")
    fd, tmp = tempfile.mkstemp(prefix=".sunbird-note-", dir=parent)
    try:
        with os.fdopen(fd, "wb") as f:
            f.write(data)
        if mode is not None:
            os.chmod(tmp, mode & 0o7777)
        os.replace(tmp, path)
    except Exception:
        try:
            os.unlink(tmp)
        except OSError:
            pass
        raise
    return len(data)


def _fmt_size(nbytes):
    if nbytes < 1024:
        return f"{nbytes} B" if nbytes != 1 else "1 B"
    if nbytes < 1024 * 1024:
        return f"{nbytes / 1024:.1f} KB"
    return f"{nbytes / (1024 * 1024):.1f} MB"


def _reindex_single(note_id):
    try:
        _idx().index_vault(only_note_id=note_id, embed=True)
    except Exception:
        # Never fail a completed write if Ollama is temporarily down
        try:
            _idx().index_vault(only_note_id=note_id, embed=False)
        except Exception:
            pass


# --- tool functions ---------------------------------------------------------

def search_notes(args):
    query = str(args.get("query") or "").strip()
    if not query:
        raise ValueError("query is required")
    res = _idx().search_notes(query, k=5, sync=True)
    items = res.get("results") or []
    lines = []
    if res.get("warning"):
        lines.append(f"Note: {res['warning']}")
    if not items:
        lines.append(f"No notes matched '{query}'.")
        return "\n".join(lines)

    for i, item in enumerate(items, 1):
        tags = ("  " + " ".join(f"#{t}" for t in item["tags"])) if item.get("tags") else ""
        lines.append(f"{i}. [[{item['note']}]] (score {item['score']:.2f}){tags}\n   {item['snippet']}")
    return "\n".join(lines)


def read_note(args):
    raw = args.get("name")
    _safe_note_path(raw, create_vault=True)
    details = _idx().get_note_details(_clean_note_name(raw), sync=True)
    if details is None or details.get("ghost"):
        raise ValueError(f"note not found: '{raw}'")

    header = [f"# Note: {details['id']}"]
    if details["tags"]:
        header.append("Tags: " + ", ".join(f"#{t}" for t in details["tags"]))
    header.append(
        "Links: " + (", ".join(f"[[{x}]]" for x in details["links"]) if details["links"] else "(none)")
    )
    header.append(
        "Backlinks: " + (", ".join(f"[[{x}]]" for x in details["backlinks"]) if details["backlinks"] else "(none)")
    )
    body = _cut(details["content"], 16000)
    return "\n".join(header) + "\n\n---\n\n" + body


def write_note(args):
    raw = args.get("name")
    content = args.get("content")
    if not isinstance(content, str):
        raise ValueError("content must be a text string")
    if "\x00" in content:
        raise ValueError("binary data refused")

    path, note_id, _ = _safe_note_path(raw, create_vault=True)
    if os.path.isdir(path):
        raise ValueError(f"a folder already exists at '{note_id}'")

    backup = None
    if os.path.isfile(path):
        backup = _backup(path)

    nbytes = _atomic_write_utf8(path, content)
    _reindex_single(note_id)
    if backup:
        return f"Replaced note [[{note_id}]] ({_fmt_size(nbytes)}).\nBackup saved to: {backup}"
    return f"Created note [[{note_id}]] ({_fmt_size(nbytes)})."


def _describe_write(args):
    raw = str(args.get("name") or "").strip()
    content = args.get("content")
    size = len(content.encode("utf-8")) if isinstance(content, str) else 0
    try:
        path, note_id, _ = _safe_note_path(raw, create_vault=False)
    except ValueError as e:
        return f"{raw}\n({e})"
    if os.path.isfile(path):
        old_size = _fmt_size(os.path.getsize(path))
        return f"{note_id}.md\nreplaces existing note · {_fmt_size(size)} (was {old_size})"
    return f"{note_id}.md\nnew note · {_fmt_size(size)}"


def append_to_note(args):
    raw = args.get("name")
    text = args.get("text")
    if not isinstance(text, str) or not text.strip():
        raise ValueError("text to append must not be empty")
    if "\x00" in text:
        raise ValueError("binary data refused")

    path, note_id, _ = _resolve_existing_note(raw)
    with open(path, encoding="utf-8", errors="replace") as f:
        existing = f.read()

    backup = _backup(path)
    sep = "" if not existing else ("\n" if existing.endswith("\n\n") else ("\n" if existing.endswith("\n") else "\n\n"))
    addition = text if text.endswith("\n") else text + "\n"
    updated = existing + sep + addition
    nbytes = _atomic_write_utf8(path, updated)
    _reindex_single(note_id)
    return f"Appended to note [[{note_id}]] ({_fmt_size(nbytes)} total).\nBackup saved to: {backup}"


def _describe_append(args):
    raw = str(args.get("name") or "").strip()
    text = str(args.get("text") or "").strip()
    preview = text if len(text) <= 400 else text[:399].rstrip() + "…"
    try:
        _, note_id, _ = _resolve_existing_note(raw)
        return f"{note_id}.md\n+ {preview}"
    except ValueError:
        return f"{raw}\n+ {preview}"


def link_notes(args):
    src_raw = args.get("from")
    dst_raw = args.get("to")
    if not str(src_raw or "").strip() or not str(dst_raw or "").strip():
        raise ValueError("'from' and 'to' note names are required")

    src_path, src_id, _ = _resolve_existing_note(src_raw)
    # Validate target name is safe inside the vault too (it may be an existing note or a future/ghost note)
    _, dst_id, dst_title = _safe_note_path(dst_raw, create_vault=True)

    # Prefer existing target's canonical name if it exists in the vault
    idx = _idx()
    try:
        _, resolved_dst_id, resolved_dst_title = _resolve_existing_note(dst_raw)
        link_label = resolved_dst_id if "/" in resolved_dst_id else resolved_dst_title
    except ValueError:
        link_label = dst_id if "/" in dst_id else dst_title

    if idx.norm_key(link_label) == idx.norm_key(src_id):
        raise ValueError("cannot link a note to itself")

    with open(src_path, encoding="utf-8", errors="replace") as f:
        content = f.read()

    existing_links = idx.extract_links(content)
    target_keys = {idx.norm_key(link_label), idx.norm_key(dst_id), idx.norm_key(dst_title)}
    for lk in existing_links:
        if idx.norm_key(lk) in target_keys:
            return f"Already linked: [[{src_id}]] already links to [[{lk}]]."

    backup = _backup(src_path)
    bullet = f"- [[{link_label}]]"

    lines = content.splitlines()
    rel_idx = None
    for i, line in enumerate(lines):
        if re.match(r"^\s*##\s+Related\s*$", line, re.IGNORECASE):
            rel_idx = i
            break

    if rel_idx is not None:
        # Find end of "## Related" section (next heading of level <= 2 or EOF)
        insert_at = len(lines)
        for j in range(rel_idx + 1, len(lines)):
            if re.match(r"^\s*#{1,2}\s+", lines[j]):
                insert_at = j
                break
        # Place right after last non-blank line in the Related section
        pos = insert_at
        while pos > rel_idx + 1 and not lines[pos - 1].strip():
            pos -= 1
        lines.insert(pos, bullet)
        updated = "\n".join(lines) + "\n"
    else:
        trimmed = content.rstrip("\n")
        prefix = (trimmed + "\n\n") if trimmed else ""
        updated = f"{prefix}## Related\n{bullet}\n"

    _atomic_write_utf8(src_path, updated)
    _reindex_single(src_id)
    return f"Linked [[{src_id}]] → [[{link_label}]] under ## Related.\nBackup saved to: {backup}"


def _describe_link(args):
    src = _clean_note_name(args.get("from"))
    dst = _clean_note_name(args.get("to"))
    return f"[[{src}]] → [[{dst}]] (under ## Related)"


def list_notes(args):
    tag_filter = str(args.get("tag") or "").strip().lstrip("#").casefold()
    folder_filter = str(args.get("folder") or "").strip().replace("\\", "/").strip("/")
    if folder_filter:
        why = _check_folder_arg(folder_filter)
        if why:
            raise ValueError(f"refused: folder {why}")

    idx = _idx()
    graph = idx.build_graph(sync=True)
    real_nodes = [n for n in graph.get("nodes", []) if not n.get("ghost")]

    filtered = []
    for n in real_nodes:
        if folder_filter:
            nf = (n.get("folder") or "").casefold()
            ff = folder_filter.casefold()
            if nf != ff and not nf.startswith(ff + "/"):
                continue
        if tag_filter:
            ntags = [t.casefold() for t in (n.get("tags") or [])]
            if not any(t == tag_filter or t.startswith(tag_filter + "/") for t in ntags):
                continue
        filtered.append(n)

    if not filtered:
        extra = []
        if tag_filter:
            extra.append(f"tag #{tag_filter}")
        if folder_filter:
            extra.append(f"folder '{folder_filter}'")
        suffix = (" matching " + " and ".join(extra)) if extra else ""
        return f"No notes found{suffix} in {graph.get('vault', '~/Notes')}."

    filtered.sort(key=lambda n: n["id"].casefold())
    lines = []
    for n in filtered[:100]:
        tags = ("  " + " ".join(f"#{t}" for t in n["tags"])) if n.get("tags") else ""
        lines.append(f"- [[{n['id']}]]{tags}")
    if len(filtered) > 100:
        lines.append(f"… and {len(filtered) - 100} more notes")
    return f"{len(filtered)} note(s) in vault:\n" + "\n".join(lines)


def _describe_list(args):
    parts = []
    if args.get("tag"):
        parts.append(f"#{str(args['tag']).lstrip('#')}")
    if args.get("folder"):
        parts.append(f"folder: {args['folder']}")
    return ", ".join(parts) if parts else "all notes"


# --- tool registry ----------------------------------------------------------

TOOLS = {
    "search_notes": {
        "fn": search_notes,
        "policy": "auto",
        "title": "Search notes",
        "description": (
            "Search the user's Obsidian notes vault by meaning (multilingual Arabic & English). "
            "Returns the top 5 matching notes with snippets."
        ),
        "params": {
            "query": {"type": "string", "description": "meaning or topic to search for"},
        },
        "required": ["query"],
        "detail": "query",
    },
    "read_note": {
        "fn": read_note,
        "policy": "auto",
        "title": "Read a note",
        "description": "Read a note's Markdown text together with its tags, outgoing [[links]], and backlinks.",
        "params": {
            "name": {"type": "string", "description": "note name (without .md) or relative path in the vault"},
        },
        "required": ["name"],
        "detail": "name",
        "check": lambda a: _check_note_arg(a.get("name")),
    },
    "write_note": {
        "fn": write_note,
        "policy": "ask",
        "title": "Write a note",
        "description": (
            "Create a new Markdown note or replace an existing one in the notes vault. "
            "Existing notes are backed up first. Use [[Note name]] for links and #tags."
        ),
        "params": {
            "name": {"type": "string", "description": "note name (or subfolder/note name, without .md)"},
            "content": {"type": "string", "description": "full Markdown content of the note"},
        },
        "required": ["name", "content"],
        "describe": _describe_write,
        "check": lambda a: _check_note_arg(a.get("name")),
    },
    "append_to_note": {
        "fn": append_to_note,
        "policy": "ask",
        "title": "Append to a note",
        "description": "Append text (e.g. a new section or bullet points) to the end of an existing note.",
        "params": {
            "name": {"type": "string", "description": "existing note name"},
            "text": {"type": "string", "description": "Markdown text to add at the end"},
        },
        "required": ["name", "text"],
        "describe": _describe_append,
        "check": lambda a: _check_note_arg(a.get("name")),
    },
    "link_notes": {
        "fn": link_notes,
        "policy": "ask",
        "title": "Link notes",
        "description": "Add a [[to]] wikilink in the 'from' note under a '## Related' heading (no duplicates).",
        "params": {
            "from": {"type": "string", "description": "source note name where the link will be added"},
            "to": {"type": "string", "description": "target note name to link to"},
        },
        "required": ["from", "to"],
        "describe": _describe_link,
        "check": lambda a: _check_note_arg(a.get("from")) or _check_note_arg(a.get("to")),
    },
    "list_notes": {
        "fn": list_notes,
        "policy": "auto",
        "title": "List notes",
        "description": "List notes in the vault (up to 100) with their tags, optionally filtered by tag or folder.",
        "params": {
            "tag": {"type": "string", "description": "optional tag to filter by (with or without #)"},
            "folder": {"type": "string", "description": "optional subfolder inside the vault"},
        },
        "required": [],
        "describe": _describe_list,
        "check": lambda a: _check_folder_arg(a.get("folder")),
    },
}
