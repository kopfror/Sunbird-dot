#!/usr/bin/env python3
"""Sunbird notes vault parser, semantic index, and graph generator.

Vault:
  Default ~/Notes (created on first use), overridable with SUNBIRD_NOTES_DIR
  or ~/.config/sunbird/config.json ("notes.vaultDir"). Plain Obsidian-compatible
  Markdown (.md) with [[wikilinks]], #tags, optional YAML front matter,
  subfolders, and full UTF-8 / Arabic support.

Index:
  Stored in ~/.local/share/sunbird/notes-index/ (one SQLite DB per vault path).
  Embeddings come from Ollama /api/embed using `embeddinggemma` (L2-normalized
  float32 vectors). Only changed files (mtime + size) are re-indexed.
  Falls back to plain keyword search when Ollama or the model is unavailable.

CLI:
  notes-index.py index [--full] [--note ID]
  notes-index.py search "query" [-k 5] [--no-sync]
  notes-index.py graph
  notes-index.py stats
  notes-index.py note "Note name"
"""

import argparse
import hashlib
import json
import math
import operator
import os
import re
import sqlite3
import struct
import sys
import time
import unicodedata
import urllib.error
import urllib.request

try:
    import numpy as _np
except ImportError:
    _np = None

DEFAULT_MODEL = "embeddinggemma"
DEFAULT_OLLAMA_URL = "http://localhost:11434"
EMBED_BATCH_SIZE = 32
EMBED_TIMEOUT = 120
CHUNK_TARGET_WORDS = 260
CHUNK_MAX_WORDS = 380
CHUNK_OVERLAP_WORDS = 40

_NON_NOTE_EXTS = {
    ".png", ".jpg", ".jpeg", ".gif", ".webp", ".svg", ".bmp", ".avif", ".ico",
    ".pdf", ".mp3", ".mp4", ".wav", ".ogg", ".flac", ".mov", ".mkv", ".webm",
    ".zip", ".tar", ".gz", ".7z", ".canvas", ".excalidraw",
}

_FENCE_RE = re.compile(r"(^|\n)[ \t]*(`{3,}|~{3,})[^\n]*\n.*?(?:\n[ \t]*\2[ \t]*(?=\n|$)|\Z)", re.DOTALL)
_INLINE_CODE_RE = re.compile(r"`[^`\n]+`")
_WIKILINK_RE = re.compile(r"(!?)\[\[([^\[\]\n]+)\]\]")
_INLINE_TAG_RE = re.compile(r"(?:^|(?<=[\s,(]))#([^\s#,.;:!?()\[\]{}\"'`<>\\]+)")
_HEADING_RE = re.compile(r"^\s*(#{1,6})\s+(.*)$")
_FRONTMATTER_RE = re.compile(r"\A---[ \t]*\r?\n(.*?)\r?\n---[ \t]*(?:\r?\n|\Z)", re.DOTALL)

# Arabic diacritics (tashkeel), tatweel, and letter normalization for fallback search
_ARABIC_STRIP = set("\u0640") | {chr(c) for c in range(0x064B, 0x0660)} | {"\u0670"}
_ARABIC_MAP = {
    "أ": "ا",
    "إ": "ا",
    "آ": "ا",
    "ٱ": "ا",
    "ة": "ه",
    "ى": "ي",
}


# --- paths & config ---------------------------------------------------------

def _load_sunbird_config():
    try:
        base = os.environ.get("XDG_CONFIG_HOME") or os.path.expanduser("~/.config")
        with open(os.path.join(base, "sunbird", "config.json"), encoding="utf-8") as f:
            data = json.load(f)
            return data if isinstance(data, dict) else {}
    except (OSError, ValueError):
        return {}


def get_vault_dir(create=True):
    """Resolve the vault directory: SUNBIRD_NOTES_DIR > config.json > ~/Notes."""
    env_dir = os.environ.get("SUNBIRD_NOTES_DIR", "").strip()
    if env_dir:
        path = os.path.abspath(os.path.expanduser(env_dir))
    else:
        cfg = _load_sunbird_config()
        cfg_dir = str((cfg.get("notes") or {}).get("vaultDir") or "").strip()
        path = os.path.abspath(os.path.expanduser(cfg_dir or "~/Notes"))
    if create:
        os.makedirs(path, exist_ok=True)
    return path


def get_index_dir():
    env_dir = os.environ.get("SUNBIRD_NOTES_INDEX_DIR", "").strip()
    if env_dir:
        d = os.path.abspath(os.path.expanduser(env_dir))
    else:
        base = os.environ.get("XDG_DATA_HOME") or os.path.expanduser("~/.local/share")
        d = os.path.join(base, "sunbird", "notes-index")
    os.makedirs(d, exist_ok=True)
    return d


def get_db_path(vault_dir):
    real = os.path.realpath(vault_dir)
    key = hashlib.sha256(real.encode("utf-8")).hexdigest()[:16]
    return os.path.join(get_index_dir(), f"vault-{key}.sqlite")


def get_ollama_url():
    env_url = os.environ.get("SUNBIRD_OLLAMA_URL") or os.environ.get("OLLAMA_HOST")
    if env_url:
        u = env_url.strip()
        if not u.startswith(("http://", "https://")):
            u = "http://" + u
        return u.rstrip("/")
    cfg = _load_sunbird_config()
    asst = cfg.get("assistant") or {}
    if asst.get("provider", "ollama") == "ollama" and asst.get("baseUrl"):
        return str(asst["baseUrl"]).rstrip("/")
    return DEFAULT_OLLAMA_URL


def get_embed_model():
    return os.environ.get("SUNBIRD_NOTES_EMBED_MODEL", "").strip() or DEFAULT_MODEL


# --- text normalization -----------------------------------------------------

def norm_key(text):
    """Canonical note-name key (Unicode NFC, stripped, casefolded)."""
    return unicodedata.normalize("NFC", str(text or "")).strip().casefold()


def norm_search_text(text):
    """Arabic-friendly, case-insensitive normalization for fallback search."""
    out = []
    for ch in str(text or ""):
        if ch in _ARABIC_STRIP:
            continue
        mapped = _ARABIC_MAP.get(ch, ch)
        out.append(unicodedata.normalize("NFKC", mapped).casefold())
    return "".join(out)


def tokenize_search(text):
    norm = norm_search_text(text)
    return [t for t in re.findall(r"[\w]+", norm, flags=re.UNICODE) if len(t) > 1 or not t.isascii()]


# --- Markdown parsing & chunking --------------------------------------------

def split_frontmatter(text):
    """Returns (frontmatter_str, body_str)."""
    m = _FRONTMATTER_RE.match(text)
    if not m:
        return "", text
    return m.group(1), text[m.end():]


def parse_frontmatter_tags(fm):
    """Extract tags from YAML front matter (inline list or block list)."""
    if not fm:
        return []
    tags = []
    lines = fm.splitlines()
    i = 0
    while i < len(lines):
        m = re.match(r"^\s*tags?\s*:\s*(.*)$", lines[i], re.IGNORECASE)
        if not m:
            i += 1
            continue
        rest = m.group(1).strip()
        if rest:
            if rest.startswith("[") and rest.endswith("]"):
                rest = rest[1:-1]
            for part in re.split(r"[,\s]+", rest):
                t = part.strip().strip("\"'").lstrip("#")
                if t:
                    tags.append(t)
            i += 1
        else:
            i += 1
            while i < len(lines):
                item = re.match(r"^\s*-\s+(.+?)\s*$", lines[i])
                if not item:
                    if lines[i].strip() == "":
                        i += 1
                        continue
                    break
                t = item.group(1).strip().strip("\"'").lstrip("#")
                if t:
                    tags.append(t)
                i += 1
    return tags


def _strip_code(text):
    no_fence = _FENCE_RE.sub("\n", text)
    return _INLINE_CODE_RE.sub(" ", no_fence)


def extract_tags(text):
    """Extract unique Obsidian tags from front matter and body (preserving order)."""
    fm, body = split_frontmatter(text)
    seen = set()
    tags = []

    def add(raw):
        t = unicodedata.normalize("NFC", raw.strip().lstrip("#"))
        if not t or t.isdigit():
            return
        if not any(ch.isalpha() for ch in t):
            return
        low = t.casefold()
        if low not in seen:
            seen.add(low)
            tags.append(t)

    for t in parse_frontmatter_tags(fm):
        add(t)

    clean = _strip_code(body)
    for m in _INLINE_TAG_RE.finditer(clean):
        cand = m.group(1).rstrip(".,;:!?")
        if re.fullmatch(r"[0-9a-fA-F]{6}|[0-9a-fA-F]{8}", cand):
            continue
        add(cand)
    return tags


def extract_links(text):
    """Extract unique [[wikilink]] targets (strips |alias and #heading)."""
    _, body = split_frontmatter(text)
    clean = _strip_code(body)
    seen = set()
    links = []
    for m in _WIKILINK_RE.finditer(clean):
        is_embed = bool(m.group(1))
        raw = m.group(2).strip()
        target = raw.split("|", 1)[0].strip()
        note_part = target.split("#", 1)[0].strip()
        if not note_part:
            continue
        note_part = note_part.replace("\\", "/").strip("/")
        if is_embed:
            _, ext = os.path.splitext(note_part.lower())
            if ext in _NON_NOTE_EXTS:
                continue
        if note_part.lower().endswith(".md"):
            note_part = note_part[:-3]
        if not note_part:
            continue
        k = norm_key(note_part)
        if k not in seen:
            seen.add(k)
            links.append(unicodedata.normalize("NFC", note_part))
    return links


def _word_count(text):
    return len(text.split())


def _split_long_paragraph(para, max_words=CHUNK_MAX_WORDS, overlap=CHUNK_OVERLAP_WORDS):
    words = para.split()
    if len(words) <= max_words:
        return [para]
    out = []
    step = max(1, max_words - overlap)
    for i in range(0, len(words), step):
        piece = " ".join(words[i:i + max_words])
        if piece:
            out.append(piece)
        if i + max_words >= len(words):
            break
    return out


def chunk_markdown(title, text):
    """Split a Markdown note into ~200-400 word chunks by heading and paragraph.
    Returns [(heading, chunk_text), ...]. Always yields at least 1 chunk."""
    _, body = split_frontmatter(text)
    body = body.replace("\r\n", "\n").strip()
    if not body:
        return [(title, title)]

    # Split into (heading, paragraphs) sections
    sections = []
    cur_heading = title
    cur_lines = []
    in_fence = False
    fence_char = ""

    for line in body.split("\n"):
        stripped = line.lstrip()
        if not in_fence and (stripped.startswith("```") or stripped.startswith("~~~")):
            in_fence = True
            fence_char = stripped[:3]
            cur_lines.append(line)
            continue
        if in_fence:
            cur_lines.append(line)
            if stripped.startswith(fence_char):
                in_fence = False
            continue
        hm = _HEADING_RE.match(line)
        if hm:
            sec_text = "\n".join(cur_lines).strip()
            if sec_text:
                sections.append((cur_heading, sec_text))
            cur_heading = hm.group(2).strip() or title
            cur_lines = [line]
        else:
            cur_lines.append(line)

    tail = "\n".join(cur_lines).strip()
    if tail:
        sections.append((cur_heading, tail))

    chunks = []
    for heading, sec_text in sections:
        paras = [p.strip() for p in re.split(r"\n{2,}", sec_text) if p.strip()]
        buf = []
        buf_words = 0
        for p in paras:
            pieces = _split_long_paragraph(p)
            for piece in pieces:
                pw = _word_count(piece)
                if buf and buf_words + pw > CHUNK_TARGET_WORDS and buf_words >= 80:
                    chunks.append((heading, "\n\n".join(buf)))
                    buf = [piece]
                    buf_words = pw
                else:
                    buf.append(piece)
                    buf_words += pw
                    if buf_words >= CHUNK_MAX_WORDS:
                        chunks.append((heading, "\n\n".join(buf)))
                        buf = []
                        buf_words = 0
        if buf:
            text_piece = "\n\n".join(buf)
            # Merge tiny trailing heading-only chunk into previous if very small & same heading
            if chunks and _word_count(text_piece) < 25 and chunks[-1][0] == heading and _word_count(chunks[-1][1]) < CHUNK_TARGET_WORDS:
                chunks[-1] = (heading, chunks[-1][1] + "\n\n" + text_piece)
            else:
                chunks.append((heading, text_piece))

    if not chunks:
        return [(title, body[:2000] or title)]
    return chunks


# --- vault scanning ---------------------------------------------------------

def scan_vault(vault_dir):
    """Scan all .md files in vault_dir, skipping hidden dirs/files.
    Returns dict {note_id: {id, rel_path, abs_path, title, folder, mtime, size}}."""
    notes = {}
    if not os.path.isdir(vault_dir):
        return notes

    stack = [vault_dir]
    while stack:
        cur = stack.pop()
        try:
            with os.scandir(cur) as it:
                for entry in it:
                    name = entry.name
                    if name.startswith("."):
                        continue
                    try:
                        if entry.is_dir(follow_symlinks=False):
                            stack.append(entry.path)
                        elif entry.is_file(follow_symlinks=True) and name.lower().endswith(".md"):
                            st = entry.stat()
                            rel = os.path.relpath(entry.path, vault_dir).replace(os.sep, "/")
                            rel_nfc = unicodedata.normalize("NFC", rel)
                            note_id = rel_nfc[:-3]  # strip .md
                            folder = os.path.dirname(rel_nfc)
                            title = os.path.basename(note_id)
                            notes[note_id] = {
                                "id": note_id,
                                "rel_path": rel_nfc,
                                "abs_path": entry.path,
                                "title": title,
                                "folder": "" if folder == "." else folder,
                                "mtime": st.st_mtime,
                                "size": st.st_size,
                            }
                    except OSError:
                        continue
        except OSError:
            continue
    return notes


# --- SQLite index -----------------------------------------------------------

def open_db(vault_dir):
    db_path = get_db_path(vault_dir)
    conn = sqlite3.connect(db_path, timeout=30.0)
    conn.execute("PRAGMA journal_mode=WAL")
    conn.execute("PRAGMA synchronous=NORMAL")
    conn.execute("PRAGMA foreign_keys=ON")
    conn.executescript(
        """
        CREATE TABLE IF NOT EXISTS meta (
            key TEXT PRIMARY KEY,
            value TEXT NOT NULL
        );
        CREATE TABLE IF NOT EXISTS notes (
            id TEXT PRIMARY KEY,
            rel_path TEXT NOT NULL,
            title TEXT NOT NULL,
            folder TEXT NOT NULL,
            mtime REAL NOT NULL,
            size INTEGER NOT NULL,
            tags_json TEXT NOT NULL,
            links_json TEXT NOT NULL,
            word_count INTEGER NOT NULL
        );
        CREATE TABLE IF NOT EXISTS chunks (
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            note_id TEXT NOT NULL,
            chunk_idx INTEGER NOT NULL,
            heading TEXT NOT NULL,
            text TEXT NOT NULL,
            vec BLOB,
            FOREIGN KEY(note_id) REFERENCES notes(id) ON DELETE CASCADE
        );
        CREATE INDEX IF NOT EXISTS idx_chunks_note_id ON chunks(note_id);
        """
    )
    conn.execute("INSERT OR REPLACE INTO meta(key, value) VALUES('vault_dir', ?)", (os.path.realpath(vault_dir),))
    return conn


def _get_meta(conn, key, default=""):
    row = conn.execute("SELECT value FROM meta WHERE key = ?", (key,)).fetchone()
    return row[0] if row else default


def _set_meta(conn, key, value):
    conn.execute("INSERT OR REPLACE INTO meta(key, value) VALUES(?, ?)", (key, str(value)))


# --- Ollama embeddings ------------------------------------------------------

def _normalize_vec(vec):
    norm_sq = sum(x * x for x in vec)
    if norm_sq <= 0.0:
        return [0.0] * len(vec)
    inv = 1.0 / math.sqrt(norm_sq)
    return [x * inv for x in vec]


def _pack_vec(vec):
    normed = _normalize_vec(vec)
    return struct.pack(f"{len(normed)}f", *normed)


def embed_texts(texts, *, model=None, ollama_url=None, timeout=EMBED_TIMEOUT):
    """Call Ollama /api/embed for a list of strings.
    Returns (list_of_vectors | None, error_message | None)."""
    if not texts:
        return [], None
    model = model or get_embed_model()
    url = (ollama_url or get_ollama_url()) + "/api/embed"
    # num_gpu 0: the embedding model runs on the CPU (it is small and fast there),
    # so the graphics card stays free for the chat model; keep_alive keeps it
    # in RAM for 30 s (a search loads it again in ~1 s).
    body = json.dumps({"model": model, "input": texts, "truncate": True,
                       "options": {"num_gpu": 0}, "keep_alive": "30s"}).encode("utf-8")
    req = urllib.request.Request(
        url,
        data=body,
        headers={"Content-Type": "application/json", "Accept": "application/json"},
        method="POST",
    )
    try:
        with urllib.request.urlopen(req, timeout=timeout) as resp:
            data = json.loads(resp.read().decode("utf-8", "replace"))
    except urllib.error.HTTPError as e:
        try:
            raw = e.read().decode("utf-8", "replace")
            msg = json.loads(raw).get("error", raw)
        except Exception:
            msg = str(e)
        return None, f"Ollama embed HTTP {e.code}: {msg}"
    except (urllib.error.URLError, TimeoutError, OSError) as e:
        reason = getattr(e, "reason", e)
        return None, f"Ollama unreachable ({reason})"
    except Exception as e:
        return None, f"Ollama embed error: {e}"

    embs = data.get("embeddings")
    if not isinstance(embs, list) or len(embs) != len(texts):
        return None, "Ollama /api/embed returned unexpected payload"
    return embs, None


def _doc_embed_text(title, heading, chunk_text):
    """Format chunk using EmbeddingGemma's native document prompt."""
    label = title if heading == title else f"{title} — {heading}"
    return f"title: {label} | text: {chunk_text}"


def _query_embed_text(query):
    """Format search query using EmbeddingGemma's native search prompt."""
    return f"task: search result | query: {query}"


# --- indexing ---------------------------------------------------------------

def sync_metadata(conn, vault_dir, *, full=False, only_note_id=None):
    """Update notes & chunks tables for added/changed/deleted files without calling Ollama.
    Returns (added, updated, removed, changed_note_ids)."""
    disk = scan_vault(vault_dir)

    if only_note_id is not None:
        target_key = norm_key(only_note_id)
        matched_id = None
        for nid, info in disk.items():
            if norm_key(nid) == target_key or norm_key(info["title"]) == target_key:
                matched_id = nid
                break
        if matched_id is None:
            # Remove if deleted
            cur = conn.execute("DELETE FROM notes WHERE id = ?", (only_note_id,))
            conn.commit()
            return 0, 0, cur.rowcount, []
        disk_subset = {matched_id: disk[matched_id]}
        existing = {
            row[0]: (row[1], row[2])
            for row in conn.execute("SELECT id, mtime, size FROM notes WHERE id = ?", (matched_id,))
        }
        to_remove = []
    else:
        disk_subset = disk
        if full:
            conn.execute("DELETE FROM chunks")
            conn.execute("DELETE FROM notes")
            existing = {}
            to_remove = []
        else:
            existing = {
                row[0]: (row[1], row[2])
                for row in conn.execute("SELECT id, mtime, size FROM notes")
            }
            to_remove = [nid for nid in existing if nid not in disk]

    removed = 0
    if to_remove:
        conn.executemany("DELETE FROM notes WHERE id = ?", [(nid,) for nid in to_remove])
        removed = len(to_remove)

    added = 0
    updated = 0
    changed_ids = []

    for nid, info in disk_subset.items():
        prev = existing.get(nid)
        if not full and prev is not None and abs(prev[0] - info["mtime"]) < 1e-6 and prev[1] == info["size"]:
            continue
        try:
            with open(info["abs_path"], encoding="utf-8", errors="replace") as f:
                raw = f.read()
        except OSError:
            continue

        tags = extract_tags(raw)
        links = extract_links(raw)
        chunks = chunk_markdown(info["title"], raw)
        wc = _word_count(raw)

        conn.execute(
            """
            INSERT OR REPLACE INTO notes(id, rel_path, title, folder, mtime, size, tags_json, links_json, word_count)
            VALUES(?, ?, ?, ?, ?, ?, ?, ?, ?)
            """,
            (
                nid,
                info["rel_path"],
                info["title"],
                info["folder"],
                info["mtime"],
                info["size"],
                json.dumps(tags, ensure_ascii=False),
                json.dumps(links, ensure_ascii=False),
                wc,
            ),
        )
        conn.execute("DELETE FROM chunks WHERE note_id = ?", (nid,))
        conn.executemany(
            "INSERT INTO chunks(note_id, chunk_idx, heading, text, vec) VALUES(?, ?, ?, ?, NULL)",
            [(nid, idx, heading, ctext) for idx, (heading, ctext) in enumerate(chunks)],
        )
        if prev is None:
            added += 1
        else:
            updated += 1
        changed_ids.append(nid)

    conn.commit()
    return added, updated, removed, changed_ids


def embed_pending_chunks(conn, *, only_note_id=None, model=None):
    """Embed chunks whose vec IS NULL. Returns (embedded_count, embed_ok, error_msg)."""
    model = model or get_embed_model()
    stored_model = _get_meta(conn, "model", "")
    if stored_model and stored_model != model:
        # Model changed: clear old vectors so dimensions stay consistent
        conn.execute("UPDATE chunks SET vec = NULL")
        conn.commit()

    if only_note_id is not None:
        rows = conn.execute(
            """
            SELECT c.id, n.title, c.heading, c.text
            FROM chunks c JOIN notes n ON n.id = c.note_id
            WHERE c.vec IS NULL AND c.note_id = ?
            ORDER BY c.id
            """,
            (only_note_id,),
        ).fetchall()
    else:
        rows = conn.execute(
            """
            SELECT c.id, n.title, c.heading, c.text
            FROM chunks c JOIN notes n ON n.id = c.note_id
            WHERE c.vec IS NULL
            ORDER BY c.id
            """
        ).fetchall()

    if not rows:
        return 0, True, None

    embedded = 0
    dim = None
    for i in range(0, len(rows), EMBED_BATCH_SIZE):
        batch = rows[i:i + EMBED_BATCH_SIZE]
        inputs = [_doc_embed_text(title, heading, text) for _, title, heading, text in batch]
        vecs, err = embed_texts(inputs, model=model)
        if err is not None:
            return embedded, False, err
        updates = []
        for (cid, _, _, _), v in zip(batch, vecs):
            if dim is None:
                dim = len(v)
            updates.append((_pack_vec(v), cid))
        conn.executemany("UPDATE chunks SET vec = ? WHERE id = ?", updates)
        _set_meta(conn, "model", model)
        if dim is not None:
            _set_meta(conn, "dim", dim)
        conn.commit()
        embedded += len(updates)

    return embedded, True, None


def index_vault(vault_dir=None, *, full=False, only_note_id=None, embed=True):
    t0 = time.perf_counter()
    vault = vault_dir or get_vault_dir(create=True)
    conn = open_db(vault)
    try:
        added, updated, removed, changed_ids = sync_metadata(
            conn, vault, full=full, only_note_id=only_note_id
        )
        embedded = 0
        embed_ok = True
        embed_err = None
        if embed:
            target = changed_ids[0] if (only_note_id is not None and changed_ids) else only_note_id
            embedded, embed_ok, embed_err = embed_pending_chunks(conn, only_note_id=target)
        _set_meta(conn, "last_indexed", time.strftime("%Y-%m-%dT%H:%M:%S"))
        conn.commit()
        total_notes = conn.execute("SELECT COUNT(*) FROM notes").fetchone()[0]
        total_chunks = conn.execute("SELECT COUNT(*) FROM chunks").fetchone()[0]
        embedded_total = conn.execute("SELECT COUNT(*) FROM chunks WHERE vec IS NOT NULL").fetchone()[0]
    finally:
        conn.close()
    res = {
        "vault": vault,
        "total_notes": total_notes,
        "total_chunks": total_chunks,
        "embedded_total": embedded_total,
        "added": added,
        "updated": updated,
        "removed": removed,
        "embedded_chunks": embedded,
        "embed_available": embed_ok,
        "elapsed_ms": round((time.perf_counter() - t0) * 1000, 1),
    }
    if embed_err:
        res["warning"] = embed_err
    return res


# --- search -----------------------------------------------------------------

def _make_snippet(text, query="", max_len=240):
    flat = re.sub(r"\s+", " ", str(text or "")).strip()
    if len(flat) <= max_len:
        return flat
    tokens = tokenize_search(query)
    if tokens:
        low = norm_search_text(flat)
        for tok in tokens:
            pos = low.find(tok)
            if pos >= 0:
                start = max(0, pos - 70)
                end = min(len(flat), start + max_len)
                chunk = flat[start:end].strip()
                if start > 0:
                    chunk = "…" + chunk
                if end < len(flat):
                    chunk = chunk + "…"
                return chunk
    return flat[:max_len - 1].rstrip() + "…"


def _fallback_search(conn, vault, query, k):
    """Plain keyword search when Ollama / embeddinggemma is unavailable."""
    norm_q = norm_search_text(query).strip()
    q_tokens = tokenize_search(query)
    if not norm_q and not q_tokens:
        return []

    rows = conn.execute(
        """
        SELECT c.note_id, n.title, n.rel_path, n.tags_json, c.heading, c.text
        FROM chunks c JOIN notes n ON n.id = c.note_id
        """
    ).fetchall()
    if not rows:
        return []

    # Document frequency for simple IDF weighting
    n_docs = len(rows)
    df = {t: 0 for t in q_tokens}
    norm_rows = []
    for note_id, title, rel_path, tags_json, heading, text in rows:
        ntitle = norm_search_text(title)
        nhead = norm_search_text(heading)
        ntext = norm_search_text(text)
        combined = ntitle + " " + nhead + " " + ntext
        for t in df:
            if t in combined:
                df[t] += 1
        norm_rows.append((note_id, title, rel_path, tags_json, heading, text, ntitle, nhead, ntext))

    best_by_note = {}
    for note_id, title, rel_path, tags_json, heading, text, ntitle, nhead, ntext in norm_rows:
        score = 0.0
        if norm_q and norm_q in ntitle:
            score += 4.0
        if norm_q and norm_q in ntext:
            score += 2.5
        for t in q_tokens:
            idf = math.log((n_docs + 1.0) / (df[t] + 1.0)) + 1.0
            if t in ntitle:
                score += 2.0 * idf
            if t in nhead:
                score += 1.2 * idf
            cnt = ntext.count(t)
            if cnt:
                score += (1.0 + math.log(cnt)) * idf
        if score <= 0.0:
            continue
        prev = best_by_note.get(note_id)
        if prev is None or score > prev[0]:
            best_by_note[note_id] = (score, note_id, title, rel_path, tags_json, text)

    ranked = sorted(best_by_note.values(), key=lambda x: x[0], reverse=True)[:k]
    max_s = ranked[0][0] if ranked else 1.0
    results = []
    for score, note_id, title, rel_path, tags_json, text in ranked:
        results.append({
            "note": note_id,
            "title": title,
            "path": os.path.join(vault, rel_path),
            "score": round(score / max(max_s, 1e-6), 4),
            "snippet": _make_snippet(text, query),
            "tags": json.loads(tags_json),
        })
    return results


def search_notes(query, k=5, vault_dir=None, sync=True):
    """Semantic search over the vault; falls back to keyword search if Ollama is unavailable."""
    t0 = time.perf_counter()
    vault = vault_dir or get_vault_dir(create=True)
    k = max(1, min(int(k or 5), 50))
    conn = open_db(vault)
    try:
        if sync:
            sync_metadata(conn, vault)
            _, embed_ok, embed_err = embed_pending_chunks(conn)
        else:
            embed_ok, embed_err = True, None

        total_notes = conn.execute("SELECT COUNT(*) FROM notes").fetchone()[0]
        if total_notes == 0:
            return {
                "query": query,
                "mode": "semantic" if embed_ok else "fallback",
                "results": [],
                "elapsed_ms": round((time.perf_counter() - t0) * 1000, 1),
            }

        q_vecs, q_err = embed_texts([_query_embed_text(query)])
        if q_err is not None or not q_vecs:
            reason = q_err or embed_err or "Ollama unavailable"
            res = _fallback_search(conn, vault, query, k)
            return {
                "query": query,
                "mode": "fallback",
                "warning": f"Meaning search unavailable ({reason}); used plain keyword search instead.",
                "results": res,
                "elapsed_ms": round((time.perf_counter() - t0) * 1000, 1),
            }

        q_norm = _normalize_vec(q_vecs[0])
        dim = len(q_norm)

        rows = conn.execute(
            """
            SELECT c.note_id, n.title, n.rel_path, n.tags_json, c.text, c.vec
            FROM chunks c JOIN notes n ON n.id = c.note_id
            WHERE c.vec IS NOT NULL
            """
        ).fetchall()

        if not rows:
            res = _fallback_search(conn, vault, query, k)
            return {
                "query": query,
                "mode": "fallback",
                "warning": "No embeddings stored yet; used plain keyword search instead.",
                "results": res,
                "elapsed_ms": round((time.perf_counter() - t0) * 1000, 1),
            }

        expected_bytes = dim * 4
        best_by_note = {}

        if _np is not None:
            valid = [r for r in rows if len(r[5]) == expected_bytes]
            if valid:
                mat = _np.frombuffer(b"".join(r[5] for r in valid), dtype=_np.float32).reshape(len(valid), dim)
                qv = _np.asarray(q_norm, dtype=_np.float32)
                scores = mat @ qv
                for idx, s in enumerate(scores.tolist()):
                    note_id, title, rel_path, tags_json, text, _ = valid[idx]
                    prev = best_by_note.get(note_id)
                    if prev is None or s > prev[0]:
                        best_by_note[note_id] = (s, note_id, title, rel_path, tags_json, text)
        else:
            q_tuple = tuple(q_norm)
            unpack = struct.Struct(f"{dim}f").unpack
            mul = operator.mul
            for note_id, title, rel_path, tags_json, text, blob in rows:
                if len(blob) != expected_bytes:
                    continue
                s = sum(map(mul, q_tuple, unpack(blob)))
                prev = best_by_note.get(note_id)
                if prev is None or s > prev[0]:
                    best_by_note[note_id] = (s, note_id, title, rel_path, tags_json, text)

        ranked = sorted(best_by_note.values(), key=lambda x: x[0], reverse=True)[:k]
        results = [
            {
                "note": note_id,
                "title": title,
                "path": os.path.join(vault, rel_path),
                "score": round(float(score), 4),
                "snippet": _make_snippet(text, query),
                "tags": json.loads(tags_json),
            }
            for score, note_id, title, rel_path, tags_json, text in ranked
        ]
        return {
            "query": query,
            "mode": "semantic",
            "results": results,
            "elapsed_ms": round((time.perf_counter() - t0) * 1000, 1),
        }
    finally:
        conn.close()


# --- graph & note lookup ----------------------------------------------------

def _resolve_graph_data(conn, vault):
    """Build resolved nodes, edges, outgoing and backlinks from the SQLite index."""
    rows = conn.execute(
        "SELECT id, rel_path, title, folder, tags_json, links_json, word_count FROM notes ORDER BY id"
    ).fetchall()

    by_id = {}
    by_title = {}
    notes_map = {}

    for nid, rel_path, title, folder, tags_json, links_json, wc in rows:
        notes_map[nid] = {
            "id": nid,
            "rel_path": rel_path,
            "path": os.path.join(vault, rel_path),
            "title": title,
            "folder": folder,
            "tags": json.loads(tags_json),
            "raw_links": json.loads(links_json),
            "word_count": wc,
        }
        by_id[norm_key(nid)] = nid
        tk = norm_key(title)
        # Prefer root note or shorter path on title collision
        if tk not in by_title or len(nid) < len(by_title[tk]):
            by_title[tk] = nid

    ghosts = {}       # norm_key -> display id
    edges = []        # [{"source": ..., "target": ...}]
    outgoing = {nid: [] for nid in notes_map}
    backlinks = {nid: [] for nid in notes_map}
    degree = {nid: 0 for nid in notes_map}

    for nid, info in notes_map.items():
        seen_targets = set()
        for raw_target in info["raw_links"]:
            tk = norm_key(raw_target)
            target_id = by_id.get(tk) or by_title.get(tk)
            if target_id is None:
                # Ghost node (unresolved wikilink)
                if tk not in ghosts:
                    ghosts[tk] = raw_target
                    degree[raw_target] = 0
                    backlinks[raw_target] = []
                target_id = ghosts[tk]
            if target_id == nid or target_id in seen_targets:
                continue
            seen_targets.add(target_id)
            edges.append({"source": nid, "target": target_id})
            outgoing[nid].append(target_id)
            backlinks.setdefault(target_id, []).append(nid)
            degree[nid] = degree.get(nid, 0) + 1
            degree[target_id] = degree.get(target_id, 0) + 1

    nodes = []
    for nid, info in notes_map.items():
        nodes.append({
            "id": nid,
            "title": info["title"],
            "path": info["path"],
            "folder": info["folder"],
            "tags": info["tags"],
            "size": degree.get(nid, 0),
            "ghost": False,
        })
    for gid in ghosts.values():
        nodes.append({
            "id": gid,
            "title": os.path.basename(gid),
            "path": "",
            "folder": "",
            "tags": [],
            "size": degree.get(gid, 0),
            "ghost": True,
        })

    return nodes, edges, notes_map, outgoing, backlinks, by_id, by_title


def build_graph(vault_dir=None, sync=True):
    vault = vault_dir or get_vault_dir(create=True)
    conn = open_db(vault)
    try:
        if sync:
            sync_metadata(conn, vault)
        nodes, edges, _, _, _, _, _ = _resolve_graph_data(conn, vault)
        return {
            "vault": vault,
            "nodes": nodes,
            "edges": edges,
        }
    finally:
        conn.close()


def get_note_details(name, vault_dir=None, sync=True):
    """Return full note content, resolved outgoing links, backlinks, tags, and path."""
    vault = vault_dir or get_vault_dir(create=True)
    conn = open_db(vault)
    try:
        if sync:
            sync_metadata(conn, vault)
        _, _, notes_map, outgoing, backlinks, by_id, by_title = _resolve_graph_data(conn, vault)
        cleaned = str(name or "").strip()
        if cleaned.lower().endswith(".md"):
            cleaned = cleaned[:-3]
        k = norm_key(cleaned)
        nid = by_id.get(k) or by_title.get(k)
        if nid is None:
            # Check if it's a known ghost node
            for ghost_id, bls in backlinks.items():
                if ghost_id not in notes_map and norm_key(ghost_id) == k:
                    return {
                        "id": ghost_id,
                        "title": os.path.basename(ghost_id),
                        "path": "",
                        "folder": "",
                        "tags": [],
                        "links": [],
                        "backlinks": sorted(bls),
                        "content": "",
                        "ghost": True,
                    }
            return None
        info = notes_map[nid]
        try:
            with open(info["path"], encoding="utf-8", errors="replace") as f:
                content = f.read()
        except OSError:
            content = ""
        return {
            "id": nid,
            "title": info["title"],
            "path": info["path"],
            "folder": info["folder"],
            "tags": info["tags"],
            "links": outgoing.get(nid, []),
            "backlinks": sorted(backlinks.get(nid, [])),
            "content": content,
            "ghost": False,
        }
    finally:
        conn.close()


def get_stats(vault_dir=None, sync=True):
    vault = vault_dir or get_vault_dir(create=True)
    conn = open_db(vault)
    try:
        if sync:
            sync_metadata(conn, vault)
        nodes, edges, notes_map, _, _, _, _ = _resolve_graph_data(conn, vault)
        chunks = conn.execute("SELECT COUNT(*) FROM chunks").fetchone()[0]
        embedded = conn.execute("SELECT COUNT(*) FROM chunks WHERE vec IS NOT NULL").fetchone()[0]
        all_tags = set()
        for info in notes_map.values():
            for t in info["tags"]:
                all_tags.add(t.casefold())
        ghost_count = sum(1 for n in nodes if n["ghost"])
        return {
            "vault": vault,
            "index_db": get_db_path(vault),
            "notes": len(notes_map),
            "ghost_nodes": ghost_count,
            "edges": len(edges),
            "chunks": chunks,
            "embedded_chunks": embedded,
            "tags": len(all_tags),
            "model": _get_meta(conn, "model", get_embed_model()),
            "dim": int(_get_meta(conn, "dim", "0") or 0),
            "last_indexed": _get_meta(conn, "last_indexed", ""),
            "numpy": _np is not None,
        }
    finally:
        conn.close()


# --- CLI --------------------------------------------------------------------

def _print_json(obj):
    sys.stdout.write(json.dumps(obj, ensure_ascii=False) + "\n")


def main(argv=None):
    parser = argparse.ArgumentParser(description="Sunbird notes vault index & search CLI")
    sub = parser.add_subparsers(dest="cmd", required=True)

    p_idx = sub.add_parser("index", help="Update the semantic index")
    p_idx.add_argument("--full", action="store_true", help="Re-index every note from scratch")
    p_idx.add_argument("--note", default=None, help="Re-index only one note ID")
    p_idx.add_argument("--no-embed", action="store_true", help="Only update metadata/graph, skip embeddings")

    p_search = sub.add_parser("search", help="Search notes by meaning")
    p_search.add_argument("query", help="Search query")
    p_search.add_argument("-k", type=int, default=5, help="Number of results (default 5)")
    p_search.add_argument("--no-sync", action="store_true", help="Skip checking disk mtimes before searching")

    p_graph = sub.add_parser("graph", help="Print graph JSON (nodes and edges)")
    p_graph.add_argument("--no-sync", action="store_true", help="Skip mtime check")

    p_stats = sub.add_parser("stats", help="Print vault and index statistics")
    p_stats.add_argument("--no-sync", action="store_true", help="Skip mtime check")

    p_note = sub.add_parser("note", help="Print full note details, links, and backlinks as JSON")
    p_note.add_argument("name", help="Note name or relative ID")

    args = parser.parse_args(argv)
    try:
        if args.cmd == "index":
            _print_json(index_vault(full=args.full, only_note_id=args.note, embed=not args.no_embed))
        elif args.cmd == "search":
            _print_json(search_notes(args.query, k=args.k, sync=not args.no_sync))
        elif args.cmd == "graph":
            _print_json(build_graph(sync=not args.no_sync))
        elif args.cmd == "stats":
            _print_json(get_stats(sync=not args.no_sync))
        elif args.cmd == "note":
            data = get_note_details(args.name)
            if data is None:
                _print_json({"error": f"note not found: {args.name}"})
                sys.exit(1)
            _print_json(data)
    except Exception as e:
        _print_json({"error": f"{type(e).__name__}: {e}"})
        sys.exit(1)


if __name__ == "__main__":
    main()
