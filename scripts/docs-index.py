#!/usr/bin/env python3
"""Sunbird document parser and semantic search index (PDF, Word, PowerPoint, OpenDocument, text).

Folders:
  Read from ~/.config/sunbird/config.json ("documents.folders"), default
  ["~/Documents"]. Overridable with SUNBIRD_DOCS_DIRS (colon-separated) for
  testing. Skips hidden folders/files, node_modules, .git, and files > 100 MB.

Index:
  Stored in ~/.local/share/sunbird/docs-index/ (one SQLite DB per folder set).
  Reuses Ollama `embeddinggemma` embeddings and Arabic-friendly fallback search
  from scripts/notes-index.py. Only changed files (mtime + size) are re-indexed.
  Indexing runs at low CPU priority (nice), emits progress lines, commits per
  file, and can be safely interrupted and resumed.

CLI:
  docs-index.py index [--ocr] [--full] [--no-embed] [--file PATH] [--quiet]
  docs-index.py search "query" [-k 6] [--no-sync]
  docs-index.py stats
  docs-index.py files
  docs-index.py page "file" PAGE
"""

import argparse
import hashlib
import importlib.util
import json
import math
import operator
import os
import re
import shutil
import signal
import sqlite3
import struct
import subprocess
import sys
import tempfile
import time
import unicodedata
import xml.etree.ElementTree as ET
import zipfile

try:
    import numpy as _np
except ImportError:
    _np = None

# --- load shared helpers from notes-index.py without modifying it -----------

_NOTES_MOD = None


def _notes():
    global _NOTES_MOD
    if _NOTES_MOD is None:
        here = os.path.dirname(os.path.abspath(__file__))
        path = os.path.join(here, "notes-index.py")
        spec = importlib.util.spec_from_file_location("_sunbird_notes_index_shared", path)
        mod = importlib.util.module_from_spec(spec)
        spec.loader.exec_module(mod)
        _NOTES_MOD = mod
    return _NOTES_MOD


# --- constants --------------------------------------------------------------

MAX_FILE_BYTES = 100 * 1024 * 1024   # 100 MB
MAX_OCR_PAGES = 50
SKIP_DIRS = {"node_modules", ".git"}
SUPPORTED_EXTS = {".pdf", ".docx", ".pptx", ".odt", ".odp", ".txt", ".md"}

CHUNK_TARGET_WORDS = 280
CHUNK_MAX_WORDS = 380
CHUNK_OVERLAP_WORDS = 40
SYNTHETIC_PAGE_WORDS = 400
SYNTHETIC_PAGE_THRESHOLD = 650

PDF_TIMEOUT = 120
OCR_PAGE_TIMEOUT = 60

# Bidi control characters stripped after visual->logical normalization
_BIDI_CTRL_RE = re.compile(r"[\u200e\u200f\u202a-\u202e\u2066-\u2069\ufeff]")
_ARABIC_LETTER_RE = re.compile(r"[\u0621-\u064a\u0671-\u06d3]")
_ARABIC_PRES_RE = re.compile(r"[\ufb50-\ufdff\ufe70-\ufeff]")
_LTR_RUN_RE = re.compile(r"[A-Za-z0-9][A-Za-z0-9_.:/+%-]*[A-Za-z0-9]|[A-Za-z0-9]")

# Common Arabic function words (normal vs reversed) for visual-order detection
_AR_NORMAL_WORDS = {
    "في", "من", "إلى", "الى", "على", "أن", "ان", "هذا", "هذه",
    "التي", "الذي", "مع", "عن", "قد", "ما", "هو", "هي", "كان",
    "تكون", "يكون", "بين", "كل", "أو", "او", "عند", "بعد", "قبل",
}
_AR_REVERSED_WORDS = {w[::-1] for w in _AR_NORMAL_WORDS if w != w[::-1]}

_BRACKET_MIRROR = str.maketrans("()[]{}<>«»", ")(][}{><»«")

# Presentation Forms-B positional tables (Final vs Initial/Medial)
# U+FE80..U+FEFC: standard Arabic letters have known positional offsets.
_PRES_FINAL = set()
_PRES_INITIAL = set()
_PRES_MEDIAL = set()


def _init_pres_tables():
    # Dual-joining letters (4 forms: isolated, final, initial, medial)
    dual_starts = [
        0xFE89,  # ي hamza
        0xFE8F,  # ب
        0xFE95,  # ت
        0xFE99,  # ث
        0xFE9D,  # ج
        0xFEA1,  # ح
        0xFEA5,  # خ
        0xFEB1,  # س
        0xFEB5,  # ش
        0xFEB9,  # ص
        0xFEBD,  # ض
        0xFEC1,  # ط
        0xFEC5,  # ظ
        0xFEC9,  # ع
        0xFECD,  # غ
        0xFED1,  # ف
        0xFED5,  # ق
        0xFED9,  # ك
        0xFEDD,  # ل
        0xFEE1,  # م
        0xFEE5,  # ن
        0xFEE9,  # ه
        0xFEF1,  # ي
    ]
    for base in dual_starts:
        _PRES_FINAL.add(chr(base + 1))
        _PRES_INITIAL.add(chr(base + 2))
        _PRES_MEDIAL.add(chr(base + 3))
    # Right-joining only letters (2 forms: isolated, final)
    right_starts = [
        0xFE81, 0xFE83, 0xFE85, 0xFE87, 0xFE8D, 0xFE93,
        0xFEA9, 0xFEAB, 0xFEAD, 0xFEAF, 0xFEED, 0xFEEF,
        0xFEF5, 0xFEF7, 0xFEF9, 0xFEFB,
    ]
    for base in right_starts:
        _PRES_FINAL.add(chr(base + 1))


_init_pres_tables()


# --- paths & config ---------------------------------------------------------

def get_doc_folders():
    """Resolve document folders: SUNBIRD_DOCS_DIRS > config.json documents.folders > ['~/Documents']."""
    env_dirs = os.environ.get("SUNBIRD_DOCS_DIRS", "").strip()
    if env_dirs:
        raw = [p.strip() for p in env_dirs.split(os.pathsep) if p.strip()]
    else:
        cfg = _notes()._load_sunbird_config()
        docs_cfg = cfg.get("documents") or {}
        folders_cfg = docs_cfg.get("folders")
        if isinstance(folders_cfg, list) and folders_cfg:
            raw = [str(p).strip() for p in folders_cfg if str(p or "").strip()]
        elif isinstance(folders_cfg, str) and folders_cfg.strip():
            raw = [folders_cfg.strip()]
        else:
            raw = ["~/Documents"]

    out = []
    seen = set()
    for p in raw:
        ap = os.path.abspath(os.path.expanduser(p))
        rp = os.path.realpath(ap)
        if rp not in seen:
            seen.add(rp)
            out.append(ap)
    return out or [os.path.abspath(os.path.expanduser("~/Documents"))]


def get_index_dir():
    env_dir = os.environ.get("SUNBIRD_DOCS_INDEX_DIR", "").strip()
    if env_dir:
        d = os.path.abspath(os.path.expanduser(env_dir))
    else:
        base = os.environ.get("XDG_DATA_HOME") or os.path.expanduser("~/.local/share")
        d = os.path.join(base, "sunbird", "docs-index")
    os.makedirs(d, exist_ok=True)
    return d


def get_db_path(folders=None):
    folders = folders or get_doc_folders()
    canon = sorted(os.path.realpath(f) for f in folders)
    key = hashlib.sha256("\n".join(canon).encode("utf-8")).hexdigest()[:16]
    return os.path.join(get_index_dir(), f"docs-{key}.sqlite")


def get_status_path():
    return os.path.join(get_index_dir(), "index.status.json")


def get_log_path():
    return os.path.join(get_index_dir(), "index.log")


# --- system tool checks -----------------------------------------------------

_TESS_LANGS_CACHE = None


def tesseract_langs():
    global _TESS_LANGS_CACHE
    if _TESS_LANGS_CACHE is not None:
        return _TESS_LANGS_CACHE
    if not shutil.which("tesseract"):
        _TESS_LANGS_CACHE = set()
        return _TESS_LANGS_CACHE
    try:
        out = subprocess.run(
            ["tesseract", "--list-langs"],
            capture_output=True, text=True, timeout=10,
        )
        langs = set()
        for line in (out.stdout + "\n" + out.stderr).splitlines():
            s = line.strip()
            if s and " " not in s and not s.startswith("List"):
                langs.add(s)
        _TESS_LANGS_CACHE = langs
    except Exception:
        _TESS_LANGS_CACHE = set()
    return _TESS_LANGS_CACHE


def pick_ocr_lang():
    langs = tesseract_langs()
    chosen = [l for l in ("ara", "eng") if l in langs]
    return "+".join(chosen) if chosen else "eng"


def available_tools():
    return {
        "pdftotext": bool(shutil.which("pdftotext")),
        "pdfinfo": bool(shutil.which("pdfinfo")),
        "pdftoppm": bool(shutil.which("pdftoppm")),
        "tesseract": bool(shutil.which("tesseract")),
        "tesseract_langs": sorted(tesseract_langs()),
    }


# --- Arabic PDF text order & cleanup ----------------------------------------

def _pres_forms_reversed(text):
    """Detect whether Arabic Presentation Forms appear in visual (reversed) order."""
    fwd = 0
    rev = 0
    prev = ""
    for ch in text:
        if prev and ch:
            if (prev in _PRES_INITIAL and ch in (_PRES_MEDIAL | _PRES_FINAL)) or (
                prev in _PRES_MEDIAL and ch in (_PRES_MEDIAL | _PRES_FINAL)
            ):
                fwd += 1
            elif (prev in _PRES_FINAL and ch in (_PRES_MEDIAL | _PRES_INITIAL)) or (
                prev in _PRES_MEDIAL and ch in _PRES_INITIAL
            ):
                rev += 1
        prev = ch if (ch in _PRES_FINAL or ch in _PRES_INITIAL or ch in _PRES_MEDIAL) else ""
    if rev >= 2 and rev > fwd * 1.5:
        return True
    if fwd >= 2 and fwd > rev * 1.5:
        return False
    return None


def _normalize_pres_forms(text):
    """Normalize only Arabic Presentation Forms to standard Arabic letters."""
    if not _ARABIC_PRES_RE.search(text):
        return text
    return _ARABIC_PRES_RE.sub(lambda m: unicodedata.normalize("NFKC", m.group(0)), text)


def _line_arabic_reversed(line):
    """Heuristic check: is Arabic text on this line in visual (left-to-right reversed) order?"""
    if not _ARABIC_LETTER_RE.search(line) and not _ARABIC_PRES_RE.search(line):
        return False

    pres_verdict = _pres_forms_reversed(line)
    if pres_verdict is not None:
        return pres_verdict

    clean = _normalize_pres_forms(_BIDI_CTRL_RE.sub("", line))
    words = re.findall(r"[\u0621-\u064a]+", clean)
    if not words:
        return False

    rev_score = 0
    norm_score = 0
    for w in words:
        if len(w) >= 2:
            if w[0] in ("ة", "ى"):
                rev_score += 3
            if w[0] in ("ئ", "ؤ", "ء"):
                rev_score += 2
            if w[-1] == "ة" and len(w) >= 3:
                norm_score += 3
            if w[-1] == "ى" and len(w) >= 3:
                norm_score += 2
        if len(w) >= 4:
            if w.startswith("ال"):
                norm_score += 2
            if w.endswith("لا") and not w.startswith("ال"):
                rev_score += 2
        if w in _AR_NORMAL_WORDS:
            norm_score += 2
        if w in _AR_REVERSED_WORDS:
            rev_score += 2

    return rev_score >= 3 and rev_score > norm_score * 1.5


def _reverse_visual_rtl_line(line):
    """Convert a visual-order RTL line back to logical order while preserving LTR runs."""
    core = _normalize_pres_forms(_BIDI_CTRL_RE.sub("", line)).strip()
    if not core:
        return ""
    rev = core[::-1].translate(_BRACKET_MIRROR)
    # Restore embedded LTR words/numbers (English, digits, codes like 3NF)
    rev = _LTR_RUN_RE.sub(lambda m: m.group(0)[::-1], rev)
    return rev


def fix_arabic_pdf_text(text):
    """Clean poppler/PDF text: fix visual-order reversed Arabic, strip bidi
    control chars, normalize Presentation Forms, and repair common poppler
    Arabic ligature/spacing artifacts."""
    if not text:
        return ""
    lines = text.replace("\r\n", "\n").replace("\r", "\n").split("\n")
    out = []
    for line in lines:
        if _line_arabic_reversed(line):
            cleaned = _reverse_visual_rtl_line(line)
        else:
            cleaned = _normalize_pres_forms(_BIDI_CTRL_RE.sub("", line))
        # Repair poppler's reversed lam-alef ligatures (e.g. األول -> الأول, واالنتظار -> والانتظار, لألنظمة -> للأنظمة)
        cleaned = re.sub(r"(?<![\u0621-\u064a])([وفبك]?)ا([أإآا])ل", r"\1ال\2", cleaned)
        cleaned = re.sub(r"(?<![\u0621-\u064a])ل([أإآ])ل", r"لل\1", cleaned)
        # Repair poppler's stray space before word-final ta marbuta (ة never starts an Arabic word)
        cleaned = re.sub(r"([\u0621-\u064a]) ة(?![\u0621-\u064a])", r"\1ة", cleaned)
        # Collapse excessive layout indentation/columns while keeping paragraph structure
        cleaned = re.sub(r"[ \t]{3,}", "  ", cleaned).strip()
        out.append(cleaned)
    # Collapse >2 consecutive blank lines
    joined = "\n".join(out)
    joined = re.sub(r"\n{3,}", "\n\n", joined)
    return joined.strip()


# --- document extractors (page by page) -------------------------------------

def _split_synthetic_pages(text, max_words=SYNTHETIC_PAGE_WORDS, threshold=SYNTHETIC_PAGE_THRESHOLD):
    """Keep short unbroken docs on page 1; split long unbroken docs into ~400-word pages."""
    text = text.strip()
    if not text:
        return [(1, "")]
    if len(text.split()) <= threshold:
        return [(1, text)]
    paras = [p.strip() for p in re.split(r"\n{2,}", text) if p.strip()]
    pages = []
    buf = []
    wc = 0
    for p in paras:
        pw = len(p.split())
        if buf and wc + pw > max_words and wc >= 150:
            pages.append((len(pages) + 1, "\n\n".join(buf)))
            buf = [p]
            wc = pw
        else:
            buf.append(p)
            wc += pw
    if buf:
        pages.append((len(pages) + 1, "\n\n".join(buf)))
    return pages or [(1, text)]


def _pdf_page_count(path):
    if not shutil.which("pdfinfo"):
        return None
    try:
        out = subprocess.run(
            ["pdfinfo", path],
            capture_output=True, text=True, timeout=15,
        )
        if out.returncode == 0:
            m = re.search(r"^Pages:\s*(\d+)", out.stdout, re.MULTILINE)
            if m:
                return int(m.group(1))
    except Exception:
        pass
    return None


def extract_pdf_page_ocr(path, page_num):
    """Run tesseract OCR on a single 1-indexed PDF page."""
    if not shutil.which("pdftoppm"):
        raise RuntimeError("pdftoppm (poppler) is not installed; cannot render PDF page for OCR")
    if not shutil.which("tesseract"):
        raise RuntimeError("tesseract is not installed; cannot OCR scanned PDF")
    lang = pick_ocr_lang()
    with tempfile.TemporaryDirectory(prefix="sunbird-ocr-") as tmp:
        prefix = os.path.join(tmp, "page")
        r = subprocess.run(
            ["pdftoppm", "-png", "-r", "200", "-f", str(page_num), "-l", str(page_num), path, prefix],
            capture_output=True, text=True, timeout=OCR_PAGE_TIMEOUT,
        )
        if r.returncode != 0:
            raise RuntimeError(f"pdftoppm failed on page {page_num}: {r.stderr.strip()}")
        imgs = sorted(f for f in os.listdir(tmp) if f.endswith(".png"))
        if not imgs:
            return ""
        img_path = os.path.join(tmp, imgs[0])
        t = subprocess.run(
            ["tesseract", img_path, "stdout", "-l", lang, "--psm", "3"],
            capture_output=True, text=True, timeout=OCR_PAGE_TIMEOUT,
        )
        if t.returncode != 0:
            raise RuntimeError(f"tesseract failed on page {page_num}: {t.stderr.strip()}")
        return fix_arabic_pdf_text(t.stdout)


def extract_pdf(path, *, ocr=False, max_ocr_pages=MAX_OCR_PAGES, progress_cb=None):
    """Extract PDF text page-by-page using pdftotext -layout, with optional tesseract OCR."""
    if not shutil.which("pdftotext"):
        raise RuntimeError(
            "poppler (pdftotext) is not installed; cannot extract text from PDFs. "
            "Install poppler (e.g. `sudo pacman -S poppler`)."
        )
    out = subprocess.run(
        ["pdftotext", "-layout", path, "-"],
        capture_output=True, text=True, errors="replace", timeout=PDF_TIMEOUT,
    )
    if out.returncode != 0:
        err = (out.stderr or "").strip()
        raise RuntimeError(f"pdftotext failed: {err or f'exit {out.returncode}'}")

    raw = out.stdout
    if raw.endswith("\x0c"):
        raw = raw[:-1]
    raw_pages = raw.split("\x0c") if raw else [""]
    info_count = _pdf_page_count(path)
    if info_count and info_count > len(raw_pages):
        raw_pages.extend([""] * (info_count - len(raw_pages)))

    pages = [(i + 1, fix_arabic_pdf_text(p)) for i, p in enumerate(raw_pages)]
    page_count = info_count or len(pages)

    non_ws = sum(len(re.sub(r"\s+", "", txt)) for _, txt in pages)
    is_scanned = page_count > 0 and (non_ws < 30 or (non_ws / max(page_count, 1)) < 15)

    if not is_scanned:
        return {
            "pages": pages,
            "page_count": page_count,
            "ocr_used": False,
            "needs_ocr": False,
            "warning": None,
        }

    if not ocr:
        return {
            "pages": pages,
            "page_count": page_count,
            "ocr_used": False,
            "needs_ocr": True,
            "warning": "scanned PDF (no embedded text); re-index with --ocr or read a page to OCR",
        }

    if not shutil.which("pdftoppm") or not shutil.which("tesseract"):
        missing = [t for t in ("pdftoppm", "tesseract") if not shutil.which(t)]
        return {
            "pages": pages,
            "page_count": page_count,
            "ocr_used": False,
            "needs_ocr": True,
            "warning": f"scanned PDF requires {', '.join(missing)} for OCR",
        }

    limit = min(page_count, max_ocr_pages)
    ocr_pages = []
    for pno in range(1, limit + 1):
        if progress_cb:
            progress_cb(f"    OCR page {pno}/{limit} of {os.path.basename(path)}...")
        try:
            txt = extract_pdf_page_ocr(path, pno)
        except Exception:
            txt = ""
        ocr_pages.append((pno, txt))
    warn = None
    if page_count > limit:
        warn = f"OCR capped at first {limit} of {page_count} pages"
    return {
        "pages": ocr_pages,
        "page_count": page_count,
        "ocr_used": True,
        "needs_ocr": False,
        "warning": warn,
    }


def _local_tag(tag):
    return tag.rsplit("}", 1)[-1] if "}" in tag else tag


def extract_docx(path):
    """Extract Word .docx text page-by-page using zipfile + XML (stdlib only)."""
    with zipfile.ZipFile(path, "r") as zf:
        if "word/document.xml" not in zf.namelist():
            raise RuntimeError("invalid .docx: missing word/document.xml")
        root = ET.fromstring(zf.read("word/document.xml"))

    body = None
    for el in root:
        if _local_tag(el.tag) == "body":
            body = el
            break
    if body is None:
        return {"pages": [(1, "")], "page_count": 1, "ocr_used": False, "needs_ocr": False, "warning": None}

    pages_blocks = [[]]
    explicit_breaks = 0

    def extract_para(p_el):
        nonlocal explicit_breaks
        chunks = []
        has_break_after = False
        for node in p_el.iter():
            t = _local_tag(node.tag)
            if t == "t" and node.text:
                chunks.append(node.text)
            elif t == "tab":
                chunks.append("\t")
            elif t == "br":
                br_type = None
                for k, v in node.attrib.items():
                    if _local_tag(k) == "type":
                        br_type = v
                if br_type == "page":
                    line = "".join(chunks).strip()
                    if line:
                        pages_blocks[-1].append(line)
                    chunks = []
                    pages_blocks.append([])
                    explicit_breaks += 1
                else:
                    chunks.append("\n")
            elif t == "lastRenderedPageBreak":
                line = "".join(chunks).strip()
                if line:
                    pages_blocks[-1].append(line)
                chunks = []
                pages_blocks.append([])
                explicit_breaks += 1
            elif t == "sectPr":
                has_break_after = True
        line = "".join(chunks).strip()
        if line:
            pages_blocks[-1].append(line)
        if has_break_after:
            pages_blocks.append([])
            explicit_breaks += 1

    def extract_table(tbl_el):
        rows_out = []
        for tr in tbl_el:
            if _local_tag(tr.tag) != "tr":
                continue
            cells = []
            for tc in tr:
                if _local_tag(tc.tag) != "tc":
                    continue
                ctext = []
                for p in tc.iter():
                    if _local_tag(p.tag) == "t" and p.text:
                        ctext.append(p.text)
                cells.append("".join(ctext).strip())
            if any(cells):
                rows_out.append(" | ".join(cells))
        if rows_out:
            pages_blocks[-1].append("\n".join(rows_out))

    for child in body:
        t = _local_tag(child.tag)
        if t == "p":
            extract_para(child)
        elif t == "tbl":
            extract_table(child)

    # Drop trailing empty page if caused by final sectPr
    while len(pages_blocks) > 1 and not pages_blocks[-1]:
        pages_blocks.pop()

    if explicit_breaks > 0:
        pages = [(i + 1, "\n\n".join(blocks).strip()) for i, blocks in enumerate(pages_blocks)]
    else:
        full_text = "\n\n".join(pages_blocks[0]).strip()
        pages = _split_synthetic_pages(full_text)

    return {
        "pages": pages,
        "page_count": len(pages),
        "ocr_used": False,
        "needs_ocr": False,
        "warning": None,
    }


def _pptx_slide_paths(zf):
    """Return ordered list of slide XML paths inside a .pptx archive."""
    names = set(zf.namelist())
    ordered = []
    if "ppt/presentation.xml" in names and "ppt/_rels/presentation.xml.rels" in names:
        try:
            rels_root = ET.fromstring(zf.read("ppt/_rels/presentation.xml.rels"))
            rid_to_target = {}
            for rel in rels_root:
                if _local_tag(rel.tag) == "Relationship":
                    rid = rel.attrib.get("Id")
                    target = rel.attrib.get("Target", "")
                    if rid and target:
                        target = target.lstrip("/")
                        if not target.startswith("ppt/"):
                            target = os.path.normpath(os.path.join("ppt", target)).replace("\\", "/")
                        rid_to_target[rid] = target
            pres_root = ET.fromstring(zf.read("ppt/presentation.xml"))
            for el in pres_root.iter():
                if _local_tag(el.tag) == "sldId":
                    rid = None
                    for k, v in el.attrib.items():
                        if _local_tag(k) == "id" and k != "id":
                            rid = v
                    if rid and rid in rid_to_target and rid_to_target[rid] in names:
                        ordered.append(rid_to_target[rid])
        except Exception:
            ordered = []
    if ordered:
        return ordered

    slides = []
    for n in names:
        m = re.fullmatch(r"ppt/slides/slide(\d+)\.xml", n)
        if m:
            slides.append((int(m.group(1)), n))
    slides.sort()
    return [n for _, n in slides]


def _extract_drawingml_text(xml_bytes):
    root = ET.fromstring(xml_bytes)
    lines = []
    for el in root.iter():
        if _local_tag(el.tag) == "p":
            parts = []
            for sub in el.iter():
                st = _local_tag(sub.tag)
                if st == "t" and sub.text:
                    parts.append(sub.text)
                elif st == "br":
                    parts.append("\n")
                elif st == "tab":
                    parts.append("\t")
            txt = "".join(parts).strip()
            if txt:
                lines.append(txt)
    return "\n".join(lines).strip()


def _pptx_notes_for_slide(zf, slide_path):
    names = set(zf.namelist())
    base = os.path.basename(slide_path)
    rels_path = f"ppt/slides/_rels/{base}.rels"
    if rels_path in names:
        try:
            rels_root = ET.fromstring(zf.read(rels_path))
            for rel in rels_root:
                if _local_tag(rel.tag) == "Relationship" and "notesSlide" in rel.attrib.get("Type", ""):
                    target = rel.attrib.get("Target", "")
                    resolved = os.path.normpath(os.path.join("ppt/slides", target)).replace("\\", "/")
                    if resolved in names:
                        return _extract_drawingml_text(zf.read(resolved))
        except Exception:
            pass
    return ""


def extract_pptx(path):
    """Extract PowerPoint .pptx text slide-by-slide using zipfile + XML (stdlib only)."""
    with zipfile.ZipFile(path, "r") as zf:
        slide_paths = _pptx_slide_paths(zf)
        if not slide_paths:
            return {"pages": [(1, "")], "page_count": 0, "ocr_used": False, "needs_ocr": False, "warning": "no slides found"}
        pages = []
        for idx, sp in enumerate(slide_paths, 1):
            text = _extract_drawingml_text(zf.read(sp))
            notes = _pptx_notes_for_slide(zf, sp)
            if notes:
                text = f"{text}\n\n[Notes]\n{notes}" if text else f"[Notes]\n{notes}"
            pages.append((idx, text))
    return {
        "pages": pages,
        "page_count": len(pages),
        "ocr_used": False,
        "needs_ocr": False,
        "warning": None,
    }


def _odf_inline_text(el):
    parts = []
    if el.text:
        parts.append(el.text)
    for child in el:
        t = _local_tag(child.tag)
        if t == "s":
            cnt = 1
            for k, v in child.attrib.items():
                if _local_tag(k) == "c":
                    try:
                        cnt = max(1, int(v))
                    except ValueError:
                        cnt = 1
            parts.append(" " * cnt)
        elif t == "tab":
            parts.append("\t")
        elif t == "line-break":
            parts.append("\n")
        elif t == "soft-page-break":
            parts.append("\x0c")
        else:
            parts.append(_odf_inline_text(child))
        if child.tail:
            parts.append(child.tail)
    return "".join(parts)


def extract_odt(path):
    """Extract OpenDocument Text (.odt) page-by-page using zipfile + XML (stdlib only)."""
    with zipfile.ZipFile(path, "r") as zf:
        if "content.xml" not in zf.namelist():
            raise RuntimeError("invalid .odt: missing content.xml")
        root = ET.fromstring(zf.read("content.xml"))

    break_before_styles = set()
    break_after_styles = set()
    for el in root.iter():
        if _local_tag(el.tag) == "style":
            sname = ""
            for k, v in el.attrib.items():
                if _local_tag(k) == "name":
                    sname = v
            if not sname:
                continue
            for sub in el:
                if _local_tag(sub.tag) == "paragraph-properties":
                    for k, v in sub.attrib.items():
                        lk = _local_tag(k)
                        if lk == "break-before" and v == "page":
                            break_before_styles.add(sname)
                        elif lk == "break-after" and v == "page":
                            break_after_styles.add(sname)

    office_text = None
    for el in root.iter():
        if _local_tag(el.tag) == "text":
            office_text = el
            break
    if office_text is None:
        return {"pages": [(1, "")], "page_count": 1, "ocr_used": False, "needs_ocr": False, "warning": None}

    pages_blocks = [[]]
    explicit_breaks = 0

    def walk(parent):
        nonlocal explicit_breaks
        for child in parent:
            t = _local_tag(child.tag)
            if t in ("p", "h"):
                sname = ""
                for k, v in child.attrib.items():
                    if _local_tag(k) == "style-name":
                        sname = v
                if sname in break_before_styles and pages_blocks[-1]:
                    pages_blocks.append([])
                    explicit_breaks += 1
                raw = _odf_inline_text(child)
                if "\x0c" in raw:
                    segs = raw.split("\x0c")
                    for idx, seg in enumerate(segs):
                        s = seg.strip()
                        if s:
                            pages_blocks[-1].append(s)
                        if idx < len(segs) - 1:
                            pages_blocks.append([])
                            explicit_breaks += 1
                else:
                    s = raw.strip()
                    if s:
                        pages_blocks[-1].append(s)
                if sname in break_after_styles:
                    pages_blocks.append([])
                    explicit_breaks += 1
            elif t == "table":
                rows = []
                for tr in child.iter():
                    if _local_tag(tr.tag) == "table-row":
                        cells = []
                        for tc in tr:
                            if _local_tag(tc.tag) == "table-cell":
                                cparts = [_odf_inline_text(p).strip() for p in tc if _local_tag(p.tag) in ("p", "h")]
                                cells.append(" ".join(x for x in cparts if x))
                        if any(cells):
                            rows.append(" | ".join(cells))
                if rows:
                    pages_blocks[-1].append("\n".join(rows))
            elif t in ("list", "list-item", "section"):
                walk(child)

    walk(office_text)
    while len(pages_blocks) > 1 and not pages_blocks[-1]:
        pages_blocks.pop()

    if explicit_breaks > 0:
        pages = [(i + 1, "\n\n".join(b).strip()) for i, b in enumerate(pages_blocks)]
    else:
        pages = _split_synthetic_pages("\n\n".join(pages_blocks[0]).strip())

    return {
        "pages": pages,
        "page_count": len(pages),
        "ocr_used": False,
        "needs_ocr": False,
        "warning": None,
    }


def extract_odp(path):
    """Extract OpenDocument Presentation (.odp) slide-by-slide using zipfile + XML (stdlib only)."""
    with zipfile.ZipFile(path, "r") as zf:
        if "content.xml" not in zf.namelist():
            raise RuntimeError("invalid .odp: missing content.xml")
        root = ET.fromstring(zf.read("content.xml"))

    pages = []
    for el in root.iter():
        if _local_tag(el.tag) == "page":
            lines = []
            for sub in el.iter():
                if _local_tag(sub.tag) in ("p", "h"):
                    txt = _odf_inline_text(sub).replace("\x0c", "").strip()
                    if txt:
                        lines.append(txt)
            pages.append((len(pages) + 1, "\n".join(lines).strip()))

    if not pages:
        pages = [(1, "")]
    return {
        "pages": pages,
        "page_count": len(pages),
        "ocr_used": False,
        "needs_ocr": False,
        "warning": None,
    }


def extract_text_file(path):
    """Extract plain text (.txt) or Markdown (.md)."""
    with open(path, encoding="utf-8", errors="replace") as f:
        raw = f.read().replace("\r\n", "\n")
    if "\x0c" in raw:
        parts = raw.split("\x0c")
        if parts and parts[-1] == "":
            parts.pop()
        pages = [(i + 1, p.strip()) for i, p in enumerate(parts)]
    else:
        pages = _split_synthetic_pages(raw)
    return {
        "pages": pages,
        "page_count": len(pages),
        "ocr_used": False,
        "needs_ocr": False,
        "warning": None,
    }


def extract_document(path, ext, *, ocr=False, progress_cb=None):
    ext = ext.lower()
    if ext == ".pdf":
        return extract_pdf(path, ocr=ocr, progress_cb=progress_cb)
    if ext == ".docx":
        return extract_docx(path)
    if ext == ".pptx":
        return extract_pptx(path)
    if ext == ".odt":
        return extract_odt(path)
    if ext == ".odp":
        return extract_odp(path)
    if ext in (".txt", ".md"):
        return extract_text_file(path)
    raise RuntimeError(f"unsupported file format: {ext}")


# --- chunking (~250-400 words, preserving page/slide numbers) ---------------

def chunk_pages(pages):
    """Split extracted [(page_num, text), ...] into ~250-400 word chunks.
    Returns [(page_num, chunk_idx, chunk_text), ...]."""
    notes = _notes()
    chunks = []
    for page_num, text in pages:
        cleaned = (text or "").strip()
        if not cleaned:
            continue
        paras = [p.strip() for p in re.split(r"\n{2,}", cleaned) if p.strip()]
        buf = []
        buf_words = 0
        cidx = 0
        for p in paras:
            pieces = notes._split_long_paragraph(
                p, max_words=CHUNK_MAX_WORDS, overlap=CHUNK_OVERLAP_WORDS
            )
            for piece in pieces:
                pw = notes._word_count(piece)
                if buf and buf_words + pw > CHUNK_TARGET_WORDS and buf_words >= 120:
                    chunks.append((page_num, cidx, "\n\n".join(buf)))
                    cidx += 1
                    buf = [piece]
                    buf_words = pw
                else:
                    buf.append(piece)
                    buf_words += pw
                    if buf_words >= CHUNK_MAX_WORDS:
                        chunks.append((page_num, cidx, "\n\n".join(buf)))
                        cidx += 1
                        buf = []
                        buf_words = 0
        if buf:
            piece = "\n\n".join(buf)
            if chunks and chunks[-1][0] == page_num and notes._word_count(piece) < 40 and notes._word_count(chunks[-1][2]) < CHUNK_TARGET_WORDS:
                pno, idx0, prev_txt = chunks[-1]
                chunks[-1] = (pno, idx0, prev_txt + "\n\n" + piece)
            else:
                chunks.append((page_num, cidx, piece))
    return chunks


# --- folder scanning --------------------------------------------------------

def _folder_labels(folders):
    """Build concise, collision-free display labels when multiple folders are configured."""
    if len(folders) <= 1:
        return {folders[0]: ""} if folders else {}
    bases = [os.path.basename(f.rstrip(os.sep)) or "root" for f in folders]
    counts = {}
    for b in bases:
        counts[b] = counts.get(b, 0) + 1
    seen = {}
    labels = {}
    for f, b in zip(folders, bases):
        if counts[b] == 1:
            labels[f] = b
        else:
            seen[b] = seen.get(b, 0) + 1
            labels[f] = f"{b}-{seen[b]}"
    return labels


def scan_folders(folders):
    """Scan all supported files in folders, skipping hidden entries, node_modules,
    .git, and files > 100 MB. Returns (files_dict, skipped_oversize_count)."""
    files = {}
    skipped_large = 0
    labels = _folder_labels(folders)
    seen_real = set()

    for root_dir in folders:
        if not os.path.isdir(root_dir):
            continue
        prefix = labels.get(root_dir, "")
        stack = [root_dir]
        while stack:
            cur = stack.pop()
            try:
                with os.scandir(cur) as it:
                    entries = sorted(it, key=lambda e: e.name)
            except OSError:
                continue
            for entry in entries:
                name = entry.name
                if name.startswith(".") or name in SKIP_DIRS:
                    continue
                try:
                    if entry.is_dir(follow_symlinks=False):
                        stack.append(entry.path)
                    elif entry.is_file(follow_symlinks=True):
                        _, ext = os.path.splitext(name)
                        ext_low = ext.lower()
                        if ext_low not in SUPPORTED_EXTS:
                            continue
                        st = entry.stat()
                        if st.st_size > MAX_FILE_BYTES:
                            skipped_large += 1
                            continue
                        real_path = os.path.realpath(entry.path)
                        if real_path in seen_real:
                            continue
                        seen_real.add(real_path)
                        rel = os.path.relpath(entry.path, root_dir).replace(os.sep, "/")
                        rel_nfc = unicodedata.normalize("NFC", rel)
                        file_id = f"{prefix}/{rel_nfc}" if prefix else rel_nfc
                        files[file_id] = {
                            "id": file_id,
                            "rel_path": rel_nfc,
                            "abs_path": entry.path,
                            "root_dir": root_dir,
                            "filename": unicodedata.normalize("NFC", name),
                            "ext": ext_low,
                            "mtime": st.st_mtime,
                            "size": st.st_size,
                        }
                except OSError:
                    continue
    return files, skipped_large


# --- SQLite index -----------------------------------------------------------

def open_db(folders=None):
    folders = folders or get_doc_folders()
    db_path = get_db_path(folders)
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
        CREATE TABLE IF NOT EXISTS files (
            id TEXT PRIMARY KEY,
            rel_path TEXT NOT NULL,
            abs_path TEXT NOT NULL,
            root_dir TEXT NOT NULL,
            filename TEXT NOT NULL,
            ext TEXT NOT NULL,
            mtime REAL NOT NULL,
            size INTEGER NOT NULL,
            page_count INTEGER NOT NULL DEFAULT 0,
            word_count INTEGER NOT NULL DEFAULT 0,
            ocr_used INTEGER NOT NULL DEFAULT 0,
            needs_ocr INTEGER NOT NULL DEFAULT 0,
            status TEXT NOT NULL DEFAULT 'ok',
            error TEXT NOT NULL DEFAULT ''
        );
        CREATE TABLE IF NOT EXISTS pages (
            file_id TEXT NOT NULL,
            page_num INTEGER NOT NULL,
            text TEXT NOT NULL,
            PRIMARY KEY (file_id, page_num),
            FOREIGN KEY(file_id) REFERENCES files(id) ON DELETE CASCADE
        );
        CREATE TABLE IF NOT EXISTS chunks (
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            file_id TEXT NOT NULL,
            page_num INTEGER NOT NULL,
            chunk_idx INTEGER NOT NULL,
            text TEXT NOT NULL,
            vec BLOB,
            FOREIGN KEY(file_id) REFERENCES files(id) ON DELETE CASCADE
        );
        CREATE INDEX IF NOT EXISTS idx_chunks_file_id ON chunks(file_id);
        CREATE INDEX IF NOT EXISTS idx_chunks_file_page ON chunks(file_id, page_num);
        """
    )
    conn.execute(
        "INSERT OR REPLACE INTO meta(key, value) VALUES('folders', ?)",
        (json.dumps([os.path.realpath(f) for f in folders], ensure_ascii=False),),
    )
    return conn


def _get_meta(conn, key, default=""):
    row = conn.execute("SELECT value FROM meta WHERE key = ?", (key,)).fetchone()
    return row[0] if row else default


def _set_meta(conn, key, value):
    conn.execute("INSERT OR REPLACE INTO meta(key, value) VALUES(?, ?)", (key, str(value)))


def _doc_embed_text(filename, page_num, chunk_text):
    return f"title: {filename} (page {page_num}) | text: {chunk_text}"


def _lower_priority():
    try:
        cur = os.nice(0)
        if cur < 10:
            os.nice(10 - cur)
    except OSError:
        pass


def _embed_rows(conn, rows, model):
    """Embed [(chunk_id, filename, page_num, text), ...] in batches and commit each batch.
    Returns (embedded_count, embed_ok, error_msg)."""
    if not rows:
        return 0, True, None
    notes = _notes()
    batch_size = notes.EMBED_BATCH_SIZE
    embedded = 0
    dim = None
    for i in range(0, len(rows), batch_size):
        batch = rows[i:i + batch_size]
        inputs = [_doc_embed_text(fn, pno, txt) for _, fn, pno, txt in batch]
        vecs, err = notes.embed_texts(inputs, model=model)
        if err is not None:
            return embedded, False, err
        updates = []
        for (cid, _, _, _), v in zip(batch, vecs):
            if dim is None:
                dim = len(v)
            updates.append((notes._pack_vec(v), cid))
        conn.executemany("UPDATE chunks SET vec = ? WHERE id = ?", updates)
        _set_meta(conn, "model", model)
        if dim is not None:
            _set_meta(conn, "dim", dim)
        conn.commit()
        embedded += len(updates)
    return embedded, True, None


def _write_status(status_path, payload):
    if not status_path:
        return
    try:
        tmp = status_path + ".tmp"
        with open(tmp, "w", encoding="utf-8") as f:
            json.dump(payload, f, ensure_ascii=False)
        os.replace(tmp, status_path)
    except OSError:
        pass


def _store_extracted_file(conn, info, extracted):
    """Save one extracted file, its pages, and unembedded chunks atomically."""
    pages = extracted["pages"]
    chunks = chunk_pages(pages)
    wc = sum(len((txt or "").split()) for _, txt in pages)
    conn.execute(
        """
        INSERT OR REPLACE INTO files(
            id, rel_path, abs_path, root_dir, filename, ext, mtime, size,
            page_count, word_count, ocr_used, needs_ocr, status, error
        ) VALUES(?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
        """,
        (
            info["id"],
            info["rel_path"],
            info["abs_path"],
            info["root_dir"],
            info["filename"],
            info["ext"],
            info["mtime"],
            info["size"],
            extracted["page_count"],
            wc,
            1 if extracted["ocr_used"] else 0,
            1 if extracted["needs_ocr"] else 0,
            "ok",
            extracted.get("warning") or "",
        ),
    )
    conn.execute("DELETE FROM pages WHERE file_id = ?", (info["id"],))
    conn.executemany(
        "INSERT INTO pages(file_id, page_num, text) VALUES(?, ?, ?)",
        [(info["id"], pno, txt) for pno, txt in pages],
    )
    conn.execute("DELETE FROM chunks WHERE file_id = ?", (info["id"],))
    conn.executemany(
        "INSERT INTO chunks(file_id, page_num, chunk_idx, text, vec) VALUES(?, ?, ?, ?, NULL)",
        [(info["id"], pno, cidx, ctxt) for pno, cidx, ctxt in chunks],
    )
    conn.commit()
    return len(chunks)


def index_documents(
    folders=None,
    *,
    ocr=False,
    full=False,
    embed=True,
    only_file=None,
    nice=True,
    progress=False,
    status_path=None,
    max_files=None,
    stop_flag=None,
):
    """Index configured document folders incrementally. Commits per file so
    interrupted runs resume cleanly."""
    t0 = time.perf_counter()
    if nice:
        _lower_priority()

    folders = folders or get_doc_folders()
    notes = _notes()
    model = notes.get_embed_model()
    disk, skipped_large = scan_folders(folders)

    def emit_progress(msg):
        if progress:
            sys.stderr.write(msg + "\n")
            sys.stderr.flush()

    conn = open_db(folders)
    try:
        stored_model = _get_meta(conn, "model", "")
        if embed and stored_model and stored_model != model:
            conn.execute("UPDATE chunks SET vec = NULL")
            conn.commit()

        if only_file:
            target = _match_disk_file(disk, only_file)
            if target is None:
                raise ValueError(f"file not found in configured document folders: {only_file}")
            disk_subset = {target["id"]: target}
            existing = {
                row[0]: row[1:]
                for row in conn.execute(
                    "SELECT id, mtime, size, ocr_used, needs_ocr, status FROM files WHERE id = ?",
                    (target["id"],),
                )
            }
            to_remove = []
        else:
            disk_subset = disk
            if full:
                conn.execute("DELETE FROM chunks")
                conn.execute("DELETE FROM pages")
                conn.execute("DELETE FROM files")
                conn.commit()
                existing = {}
                to_remove = []
            else:
                existing = {
                    row[0]: row[1:]
                    for row in conn.execute(
                        "SELECT id, mtime, size, ocr_used, needs_ocr, status FROM files"
                    )
                }
                to_remove = [fid for fid in existing if fid not in disk]

        removed = 0
        if to_remove:
            conn.executemany("DELETE FROM files WHERE id = ?", [(fid,) for fid in to_remove])
            conn.commit()
            removed = len(to_remove)

        # Determine which files need extraction
        to_process = []
        for fid in sorted(disk_subset):
            info = disk_subset[fid]
            prev = existing.get(fid)
            if prev is None or full:
                to_process.append((fid, info, prev is None))
                continue
            prev_mtime, prev_size, prev_ocr, prev_needs_ocr, prev_status = prev
            changed = abs(prev_mtime - info["mtime"]) >= 1e-6 or prev_size != info["size"]
            wants_ocr = ocr and bool(prev_needs_ocr) and not bool(prev_ocr)
            if changed or wants_ocr or prev_status != "ok":
                to_process.append((fid, info, False))

        remaining_after_cap = 0
        if max_files is not None and len(to_process) > max_files:
            remaining_after_cap = len(to_process) - max_files
            to_process = to_process[:max_files]

        added = 0
        updated = 0
        errors = []
        embedded_total_now = 0
        embed_ok = True
        embed_err = None
        interrupted = False

        total_work = len(to_process)
        if total_work:
            emit_progress(f"Indexing {total_work} file(s) from {len(folders)} folder(s)...")

        for idx, (fid, info, is_new) in enumerate(to_process, 1):
            if stop_flag and stop_flag[0]:
                interrupted = True
                break

            emit_progress(f"[{idx}/{total_work}] Extracting {fid}...")
            _write_status(status_path, {
                "running": True,
                "pid": os.getpid(),
                "done": idx - 1,
                "total": total_work,
                "current": fid,
                "started": _get_meta(conn, "run_started", time.strftime("%Y-%m-%dT%H:%M:%S")),
            })
            try:
                extracted = extract_document(
                    info["abs_path"],
                    info["ext"],
                    ocr=ocr,
                    progress_cb=emit_progress if progress else None,
                )
                n_chunks = _store_extracted_file(conn, info, extracted)
                if is_new:
                    added += 1
                else:
                    updated += 1
                emit_progress(
                    f"[{idx}/{total_work}] {fid}: {extracted['page_count']} page(s), {n_chunks} chunk(s)"
                    + (" (OCR)" if extracted["ocr_used"] else "")
                    + (" [scanned; needs --ocr]" if extracted["needs_ocr"] else "")
                )
            except Exception as e:
                err_msg = f"{type(e).__name__}: {e}"
                errors.append({"file": fid, "error": err_msg})
                conn.execute(
                    """
                    INSERT OR REPLACE INTO files(
                        id, rel_path, abs_path, root_dir, filename, ext, mtime, size,
                        page_count, word_count, ocr_used, needs_ocr, status, error
                    ) VALUES(?, ?, ?, ?, ?, ?, ?, ?, 0, 0, 0, 0, 'error', ?)
                    """,
                    (
                        info["id"], info["rel_path"], info["abs_path"], info["root_dir"],
                        info["filename"], info["ext"], info["mtime"], info["size"], err_msg,
                    ),
                )
                conn.commit()
                emit_progress(f"[{idx}/{total_work}] Error on {fid}: {err_msg}")
                continue

            # Embed this file's chunks immediately so stop/resume never loses work
            if embed and embed_ok and not (stop_flag and stop_flag[0]):
                rows = conn.execute(
                    """
                    SELECT c.id, f.filename, c.page_num, c.text
                    FROM chunks c JOIN files f ON f.id = c.file_id
                    WHERE c.vec IS NULL AND c.file_id = ?
                    ORDER BY c.id
                    """,
                    (fid,),
                ).fetchall()
                if rows:
                    n_emb, ok, err = _embed_rows(conn, rows, model)
                    embedded_total_now += n_emb
                    if not ok:
                        embed_ok = False
                        embed_err = err
                        emit_progress(f"    Warning: embeddings unavailable ({err}); continuing text extraction.")

            # Tiny yield to avoid hogging desktop responsiveness on large folders
            if total_work > 10:
                time.sleep(0.01)

        # Resume any pending unembedded chunks from earlier interrupted runs
        if embed and embed_ok and not interrupted and not (stop_flag and stop_flag[0]):
            pending = conn.execute(
                """
                SELECT c.id, f.filename, c.page_num, c.text
                FROM chunks c JOIN files f ON f.id = c.file_id
                WHERE c.vec IS NULL
                ORDER BY c.id
                """
            ).fetchall()
            if pending:
                emit_progress(f"Embedding {len(pending)} pending chunk(s)...")
                n_emb, ok, err = _embed_rows(conn, pending, model)
                embedded_total_now += n_emb
                if not ok:
                    embed_ok = False
                    embed_err = err

        _set_meta(conn, "last_indexed", time.strftime("%Y-%m-%dT%H:%M:%S"))
        conn.commit()

        total_files = conn.execute("SELECT COUNT(*) FROM files").fetchone()[0]
        total_pages = conn.execute("SELECT COUNT(*) FROM pages").fetchone()[0]
        total_chunks = conn.execute("SELECT COUNT(*) FROM chunks").fetchone()[0]
        embedded_total = conn.execute("SELECT COUNT(*) FROM chunks WHERE vec IS NOT NULL").fetchone()[0]
        needs_ocr_cnt = conn.execute("SELECT COUNT(*) FROM files WHERE needs_ocr = 1").fetchone()[0]
    finally:
        conn.close()

    res = {
        "folders": folders,
        "total_files": total_files,
        "total_pages": total_pages,
        "total_chunks": total_chunks,
        "embedded_total": embedded_total,
        "added": added,
        "updated": updated,
        "removed": removed,
        "embedded_chunks": embedded_total_now,
        "needs_ocr_files": needs_ocr_cnt,
        "skipped_oversize": skipped_large,
        "embed_available": embed_ok,
        "interrupted": interrupted,
        "elapsed_ms": round((time.perf_counter() - t0) * 1000, 1),
    }
    if remaining_after_cap:
        res["remaining_unindexed"] = remaining_after_cap
    if errors:
        res["errors"] = errors
    if embed_err:
        res["warning"] = embed_err

    _write_status(status_path, {
        "running": False,
        "pid": os.getpid(),
        "finished": time.strftime("%Y-%m-%dT%H:%M:%S"),
        "result": res,
    })
    return res


# --- search -----------------------------------------------------------------

def _fallback_search(conn, query, k):
    notes = _notes()
    norm_q = notes.norm_search_text(query).strip()
    q_tokens = notes.tokenize_search(query)
    if not norm_q and not q_tokens:
        return []

    rows = conn.execute(
        """
        SELECT c.file_id, f.abs_path, f.filename, f.ext, c.page_num, c.text
        FROM chunks c JOIN files f ON f.id = c.file_id
        """
    ).fetchall()
    if not rows:
        return []

    n_docs = len(rows)
    df = {t: 0 for t in q_tokens}
    norm_rows = []
    for fid, abs_path, fname, ext, pno, text in rows:
        nname = notes.norm_search_text(fname)
        ntext = notes.norm_search_text(text)
        combined = nname + " " + ntext
        for t in df:
            if t in combined:
                df[t] += 1
        norm_rows.append((fid, abs_path, fname, ext, pno, text, nname, ntext))

    best_by_page = {}
    for fid, abs_path, fname, ext, pno, text, nname, ntext in norm_rows:
        score = 0.0
        if norm_q and norm_q in nname:
            score += 3.0
        if norm_q and norm_q in ntext:
            score += 2.5
        for t in q_tokens:
            idf = math.log((n_docs + 1.0) / (df[t] + 1.0)) + 1.0
            if t in nname:
                score += 1.5 * idf
            cnt = ntext.count(t)
            if cnt:
                score += (1.0 + math.log(cnt)) * idf
        if score <= 0.0:
            continue
        key = (fid, pno)
        prev = best_by_page.get(key)
        if prev is None or score > prev[0]:
            best_by_page[key] = (score, fid, abs_path, ext, pno, text)

    ranked = sorted(best_by_page.values(), key=lambda x: x[0], reverse=True)[:k]
    max_s = ranked[0][0] if ranked else 1.0
    return [
        {
            "file": fid,
            "path": abs_path,
            "page": pno,
            "ext": ext,
            "score": round(score / max(max_s, 1e-6), 4),
            "snippet": notes._make_snippet(text, query, max_len=280),
        }
        for score, fid, abs_path, ext, pno, text in ranked
    ]


def search_documents(query, k=6, folders=None, sync=True, max_inline_sync=25):
    """Semantic search over indexed documents; falls back to keyword search if Ollama is unavailable."""
    t0 = time.perf_counter()
    folders = folders or get_doc_folders()
    k = max(1, min(int(k or 6), 50))
    notes = _notes()

    sync_note = None
    if sync:
        sync_res = index_documents(
            folders, ocr=False, full=False, embed=True, nice=False, progress=False,
            max_files=max_inline_sync,
        )
        if sync_res.get("remaining_unindexed"):
            sync_note = (
                f"{sync_res['remaining_unindexed']} more file(s) are not indexed yet; "
                "run index_documents to index everything in the background."
            )

    conn = open_db(folders)
    try:
        total_files = conn.execute("SELECT COUNT(*) FROM files").fetchone()[0]
        needs_ocr = [
            r[0] for r in conn.execute("SELECT id FROM files WHERE needs_ocr = 1 ORDER BY id").fetchall()
        ]
        if total_files == 0:
            res = {
                "query": query,
                "mode": "semantic",
                "results": [],
                "elapsed_ms": round((time.perf_counter() - t0) * 1000, 1),
            }
            if sync_note:
                res["note"] = sync_note
            return res

        q_vecs, q_err = notes.embed_texts([notes._query_embed_text(query)])
        if q_err is not None or not q_vecs:
            res_list = _fallback_search(conn, query, k)
            out = {
                "query": query,
                "mode": "fallback",
                "warning": f"Meaning search unavailable ({q_err or 'Ollama unavailable'}); used keyword search.",
                "results": res_list,
                "elapsed_ms": round((time.perf_counter() - t0) * 1000, 1),
            }
            if needs_ocr:
                out["needs_ocr_files"] = needs_ocr
            if sync_note:
                out["note"] = sync_note
            return out

        q_norm = notes._normalize_vec(q_vecs[0])
        dim = len(q_norm)
        rows = conn.execute(
            """
            SELECT c.file_id, f.abs_path, f.ext, c.page_num, c.text, c.vec
            FROM chunks c JOIN files f ON f.id = c.file_id
            WHERE c.vec IS NOT NULL
            """
        ).fetchall()

        if not rows:
            res_list = _fallback_search(conn, query, k)
            out = {
                "query": query,
                "mode": "fallback",
                "warning": "No embeddings stored yet; used keyword search.",
                "results": res_list,
                "elapsed_ms": round((time.perf_counter() - t0) * 1000, 1),
            }
            if needs_ocr:
                out["needs_ocr_files"] = needs_ocr
            if sync_note:
                out["note"] = sync_note
            return out

        expected_bytes = dim * 4
        best_by_page = {}

        if _np is not None:
            valid = [r for r in rows if len(r[5]) == expected_bytes]
            if valid:
                mat = _np.frombuffer(b"".join(r[5] for r in valid), dtype=_np.float32).reshape(len(valid), dim)
                qv = _np.asarray(q_norm, dtype=_np.float32)
                scores = mat @ qv
                for idx, s in enumerate(scores.tolist()):
                    fid, abs_path, ext, pno, text, _ = valid[idx]
                    key = (fid, pno)
                    prev = best_by_page.get(key)
                    if prev is None or s > prev[0]:
                        best_by_page[key] = (s, fid, abs_path, ext, pno, text)
        else:
            q_tuple = tuple(q_norm)
            unpack = struct.Struct(f"{dim}f").unpack
            mul = operator.mul
            for fid, abs_path, ext, pno, text, blob in rows:
                if len(blob) != expected_bytes:
                    continue
                s = sum(map(mul, q_tuple, unpack(blob)))
                key = (fid, pno)
                prev = best_by_page.get(key)
                if prev is None or s > prev[0]:
                    best_by_page[key] = (s, fid, abs_path, ext, pno, text)

        ranked = sorted(best_by_page.values(), key=lambda x: x[0], reverse=True)[:k]
        results = [
            {
                "file": fid,
                "path": abs_path,
                "page": pno,
                "ext": ext,
                "score": round(float(score), 4),
                "snippet": notes._make_snippet(text, query, max_len=280),
            }
            for score, fid, abs_path, ext, pno, text in ranked
        ]
        out = {
            "query": query,
            "mode": "semantic",
            "results": results,
            "elapsed_ms": round((time.perf_counter() - t0) * 1000, 1),
        }
        if needs_ocr:
            out["needs_ocr_files"] = needs_ocr
        if sync_note:
            out["note"] = sync_note
        return out
    finally:
        conn.close()


# --- file lookup & page reading ---------------------------------------------

def _is_inside_folders(path, folders):
    real = os.path.realpath(path)
    for f in folders:
        rf = os.path.realpath(f)
        try:
            if os.path.commonpath([rf, real]) == rf:
                return True
        except ValueError:
            continue
    return False


def _match_disk_file(disk, file_ref):
    """Resolve file_ref (file_id, rel_path, basename, or abs_path) within scanned disk files."""
    ref = unicodedata.normalize("NFC", str(file_ref or "").strip())
    if not ref:
        return None
    if ref in disk:
        return disk[ref]
    ref_norm = _notes().norm_key(ref.replace("\\", "/"))
    ref_real = os.path.realpath(os.path.expanduser(ref)) if (ref.startswith("/") or ref.startswith("~")) else None

    for info in disk.values():
        if ref_real and os.path.realpath(info["abs_path"]) == ref_real:
            return info
        if _notes().norm_key(info["id"]) == ref_norm or _notes().norm_key(info["rel_path"]) == ref_norm:
            return info

    # Basename match
    base_matches = [info for info in disk.values() if _notes().norm_key(info["filename"]) == ref_norm]
    if base_matches:
        base_matches.sort(key=lambda x: len(x["id"]))
        return base_matches[0]
    return None


def read_document_page(file_ref, page_num, folders=None, ocr_on_demand=True):
    """Read one 1-indexed page of a document inside configured folders.
    Runs on-demand OCR for scanned PDFs (up to MAX_OCR_PAGES)."""
    folders = folders or get_doc_folders()
    try:
        pno = int(page_num)
    except (TypeError, ValueError):
        raise ValueError(f"page must be a positive integer, got: {page_num!r}")
    if pno < 1:
        raise ValueError("page must be >= 1")

    disk, _ = scan_folders(folders)
    info = _match_disk_file(disk, file_ref)
    if info is None:
        # Check if user passed an absolute path outside configured folders
        raw = str(file_ref or "").strip()
        if raw.startswith(("/", "~")) and not _is_inside_folders(os.path.expanduser(raw), folders):
            raise ValueError("refused: file is outside the configured document folders")
        raise ValueError(f"document not found in configured folders: '{file_ref}'")

    if not _is_inside_folders(info["abs_path"], folders):
        raise ValueError("refused: file resolves outside the configured document folders")

    conn = open_db(folders)
    try:
        row = conn.execute(
            "SELECT mtime, size, page_count, ocr_used, needs_ocr FROM files WHERE id = ?",
            (info["id"],),
        ).fetchone()
        need_extract = (
            row is None
            or abs(row[0] - info["mtime"]) >= 1e-6
            or row[1] != info["size"]
        )
        if need_extract:
            extracted = extract_document(info["abs_path"], info["ext"], ocr=False)
            _store_extracted_file(conn, info, extracted)
            page_count = extracted["page_count"]
            ocr_used = extracted["ocr_used"]
            needs_ocr = extracted["needs_ocr"]
        else:
            page_count = row[2]
            ocr_used = bool(row[3])
            needs_ocr = bool(row[4])

        prow = conn.execute(
            "SELECT text FROM pages WHERE file_id = ? AND page_num = ?",
            (info["id"], pno),
        ).fetchone()

        if prow is None:
            if page_count and pno > page_count:
                raise ValueError(f"page {pno} out of range for '{info['id']}' (has {page_count} page(s))")
            text = ""
        else:
            text = prow[0]

        # On-demand OCR for scanned PDFs when the user specifically asks for a page
        if (
            info["ext"] == ".pdf"
            and ocr_on_demand
            and len(re.sub(r"\s+", "", text)) < 15
            and (needs_ocr or not text.strip())
            and pno <= MAX_OCR_PAGES
            and shutil.which("pdftoppm")
            and shutil.which("tesseract")
        ):
            ocr_text = extract_pdf_page_ocr(info["abs_path"], pno)
            if ocr_text.strip():
                text = ocr_text
                ocr_used = True
                conn.execute(
                    "INSERT OR REPLACE INTO pages(file_id, page_num, text) VALUES(?, ?, ?)",
                    (info["id"], pno, text),
                )
                conn.commit()

        return {
            "file": info["id"],
            "path": info["abs_path"],
            "page": pno,
            "page_count": max(page_count, pno),
            "ext": info["ext"],
            "ocr_used": ocr_used,
            "text": text,
        }
    finally:
        conn.close()


# --- stats & files listing --------------------------------------------------

def get_stats(folders=None):
    folders = folders or get_doc_folders()
    conn = open_db(folders)
    try:
        files_cnt = conn.execute("SELECT COUNT(*) FROM files").fetchone()[0]
        pages_cnt = conn.execute("SELECT COUNT(*) FROM pages").fetchone()[0]
        chunks_cnt = conn.execute("SELECT COUNT(*) FROM chunks").fetchone()[0]
        embedded_cnt = conn.execute("SELECT COUNT(*) FROM chunks WHERE vec IS NOT NULL").fetchone()[0]
        needs_ocr_cnt = conn.execute("SELECT COUNT(*) FROM files WHERE needs_ocr = 1").fetchone()[0]
        ocr_used_cnt = conn.execute("SELECT COUNT(*) FROM files WHERE ocr_used = 1").fetchone()[0]
        err_cnt = conn.execute("SELECT COUNT(*) FROM files WHERE status != 'ok'").fetchone()[0]
        by_ext = {
            row[0]: row[1]
            for row in conn.execute("SELECT ext, COUNT(*) FROM files GROUP BY ext ORDER BY ext")
        }
        return {
            "folders": folders,
            "index_db": get_db_path(folders),
            "files": files_cnt,
            "pages": pages_cnt,
            "chunks": chunks_cnt,
            "embedded_chunks": embedded_cnt,
            "ocr_files": ocr_used_cnt,
            "needs_ocr_files": needs_ocr_cnt,
            "error_files": err_cnt,
            "by_ext": by_ext,
            "model": _get_meta(conn, "model", _notes().get_embed_model()),
            "dim": int(_get_meta(conn, "dim", "0") or 0),
            "last_indexed": _get_meta(conn, "last_indexed", ""),
            "tools": available_tools(),
        }
    finally:
        conn.close()


def list_files(folders=None):
    folders = folders or get_doc_folders()
    conn = open_db(folders)
    try:
        rows = conn.execute(
            """
            SELECT id, abs_path, ext, page_count, word_count, size, ocr_used, needs_ocr, status, error
            FROM files ORDER BY id
            """
        ).fetchall()
        return {
            "folders": folders,
            "files": [
                {
                    "file": r[0],
                    "path": r[1],
                    "ext": r[2],
                    "pages": r[3],
                    "words": r[4],
                    "size": r[5],
                    "ocr_used": bool(r[6]),
                    "needs_ocr": bool(r[7]),
                    "status": r[8],
                    **({"error": r[9]} if r[9] else {}),
                }
                for r in rows
            ],
        }
    finally:
        conn.close()


def plan_index_work(folders=None, *, ocr=False, full=False):
    """Quick scan (no extraction) to report total files, pending files, and estimated seconds."""
    folders = folders or get_doc_folders()
    disk, skipped_large = scan_folders(folders)
    conn = open_db(folders)
    try:
        if full:
            existing = {}
        else:
            existing = {
                row[0]: row[1:]
                for row in conn.execute(
                    "SELECT id, mtime, size, ocr_used, needs_ocr, status FROM files"
                )
            }
        pending = []
        for fid, info in disk.items():
            prev = existing.get(fid)
            if prev is None:
                pending.append(info)
                continue
            prev_mtime, prev_size, prev_ocr, prev_needs_ocr, prev_status = prev
            changed = abs(prev_mtime - info["mtime"]) >= 1e-6 or prev_size != info["size"]
            wants_ocr = ocr and bool(prev_needs_ocr) and not bool(prev_ocr)
            if changed or wants_ocr or prev_status != "ok":
                pending.append(info)
        removed = sum(1 for fid in existing if fid not in disk)
        pending_embed = conn.execute("SELECT COUNT(*) FROM chunks WHERE vec IS NULL").fetchone()[0]
    finally:
        conn.close()

    # Rough conservative estimate: ~0.6s per non-PDF/small PDF, +1.5s per MB for PDFs, extra if OCR
    est_sec = 0.0
    for info in pending:
        mb = info["size"] / (1024 * 1024)
        if info["ext"] == ".pdf":
            est_sec += (4.0 if ocr else 0.8) + mb * 1.2
        else:
            est_sec += 0.4 + mb * 0.5
    if pending_embed:
        est_sec += pending_embed * 0.05
    return {
        "folders": folders,
        "total_files": len(disk),
        "pending_files": len(pending),
        "removed_files": removed,
        "pending_embed_chunks": pending_embed,
        "skipped_oversize": skipped_large,
        "estimated_seconds": max(1, int(round(est_sec))) if (pending or removed or pending_embed) else 0,
    }


# --- CLI --------------------------------------------------------------------

def _print_json(obj):
    sys.stdout.write(json.dumps(obj, ensure_ascii=False) + "\n")
    sys.stdout.flush()


def main(argv=None):
    parser = argparse.ArgumentParser(description="Sunbird document parser & semantic index CLI")
    sub = parser.add_subparsers(dest="cmd", required=True)

    p_idx = sub.add_parser("index", help="Index configured document folders")
    p_idx.add_argument("--ocr", action="store_true", help="Run tesseract OCR on scanned PDFs (up to 50 pages each)")
    p_idx.add_argument("--full", action="store_true", help="Re-index every file from scratch")
    p_idx.add_argument("--no-embed", action="store_true", help="Extract text only, skip Ollama embeddings")
    p_idx.add_argument("--file", default=None, help="Re-index only one file")
    p_idx.add_argument("--quiet", action="store_true", help="Suppress progress lines on stderr")
    p_idx.add_argument("--status-file", default=None, help="Write JSON progress status to this path")

    p_search = sub.add_parser("search", help="Search documents by meaning")
    p_search.add_argument("query", help="Search query")
    p_search.add_argument("-k", type=int, default=6, help="Number of results (default 6)")
    p_search.add_argument("--no-sync", action="store_true", help="Skip checking disk mtimes before searching")

    sub.add_parser("stats", help="Print document index statistics")
    sub.add_parser("files", help="List indexed document files")

    p_page = sub.add_parser("page", help="Read one page of a document")
    p_page.add_argument("file", help="Document name or path")
    p_page.add_argument("page", type=int, help="1-indexed page or slide number")
    p_page.add_argument("--no-ocr", action="store_true", help="Disable on-demand OCR")

    args = parser.parse_args(argv)
    try:
        if args.cmd == "index":
            stop_flag = [False]

            def _handle_stop(signum, _frame):
                stop_flag[0] = True
                if not args.quiet:
                    sys.stderr.write("\nStopping cleanly after current file (re-run to resume)...\n")
                    sys.stderr.flush()

            signal.signal(signal.SIGINT, _handle_stop)
            signal.signal(signal.SIGTERM, _handle_stop)
            res = index_documents(
                ocr=args.ocr,
                full=args.full,
                embed=not args.no_embed,
                only_file=args.file,
                nice=True,
                progress=not args.quiet,
                status_path=args.status_file,
                stop_flag=stop_flag,
            )
            _print_json(res)
            if res.get("interrupted"):
                sys.exit(130)
        elif args.cmd == "search":
            _print_json(search_documents(args.query, k=args.k, sync=not args.no_sync))
        elif args.cmd == "stats":
            _print_json(get_stats())
        elif args.cmd == "files":
            _print_json(list_files())
        elif args.cmd == "page":
            _print_json(read_document_page(args.file, args.page, ocr_on_demand=not args.no_ocr))
    except Exception as e:
        _print_json({"error": f"{type(e).__name__}: {e}"})
        sys.exit(1)


if __name__ == "__main__":
    main()
