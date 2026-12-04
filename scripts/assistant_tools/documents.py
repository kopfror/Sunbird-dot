"""Document & lecture search tools for the Sunbird assistant.

Searches PDF, Word (.docx), PowerPoint (.pptx), OpenDocument (.odt/.odp), and
text/Markdown files in the user's configured document folders (default
~/Documents, or SUNBIRD_DOCS_DIRS). Reading/search tools use policy "local"
(auto with Ollama, ask with online providers); indexing uses policy "ask".
"""

import importlib.util
import json
import os
import subprocess
import sys
import time

from ._util import SHELL_DIR, _cut

GUIDE = (
    "Document tools (search_documents, read_document_page, index_documents): "
    "when the user asks about their lectures, courses, books, slides, or documents, "
    "use search_documents first, then call read_document_page on the best pages. "
    "Answer from those pages and ALWAYS cite both the file name and page/slide number "
    "(e.g., `lecture5.pdf`, page 3). If nothing relevant is found, say so — never "
    "invent what a document says."
)

_INDEX_MOD = None


def _idx():
    """Lazily load scripts/docs-index.py as a module."""
    global _INDEX_MOD
    if _INDEX_MOD is None:
        path = os.path.join(SHELL_DIR, "scripts", "docs-index.py")
        spec = importlib.util.spec_from_file_location("_sunbird_docs_index", path)
        mod = importlib.util.module_from_spec(spec)
        spec.loader.exec_module(mod)
        _INDEX_MOD = mod
    return _INDEX_MOD


def _check_file_arg(raw_file):
    """Hard-limit guard check before asking/running: reject paths escaping document folders."""
    s = str(raw_file or "").strip()
    if not s:
        return ""
    if "\x00" in s or "\n" in s or "\r" in s:
        return "contains invalid characters"
    parts = s.replace("\\", "/").split("/")
    if ".." in parts:
        return "escapes outside the configured document folders"
    if s.startswith(("/", "~")):
        idx = _idx()
        folders = idx.get_doc_folders()
        if not idx._is_inside_folders(os.path.expanduser(s), folders):
            return "reads outside the configured document folders"
    return ""


def _fmt_duration(seconds):
    s = max(1, int(round(seconds)))
    if s < 60:
        return f"~{s} second{'s' if s != 1 else ''}"
    mins, rem = divmod(s, 60)
    if rem == 0:
        return f"~{mins} minute{'s' if mins != 1 else ''}"
    return f"~{mins}m {rem}s"


def _pid_alive(pid):
    if not isinstance(pid, int) or pid <= 0:
        return False
    try:
        os.kill(pid, 0)
        return True
    except OSError:
        return False


def _read_bg_status():
    path = _idx().get_status_path()
    try:
        with open(path, encoding="utf-8") as f:
            data = json.load(f)
        return data if isinstance(data, dict) else {}
    except (OSError, ValueError):
        return {}


# --- tool functions ---------------------------------------------------------

def search_documents(args):
    query = str(args.get("query") or "").strip()
    if not query:
        raise ValueError("query is required")

    res = _idx().search_documents(query, k=6, sync=True)
    items = res.get("results") or []
    lines = []
    if res.get("warning"):
        lines.append(f"Note: {res['warning']}")
    if res.get("note"):
        lines.append(f"Note: {res['note']}")

    if not items:
        lines.append(f"No matching passages found in your documents for '{query}'.")
        if res.get("needs_ocr_files"):
            scanned = ", ".join(res["needs_ocr_files"][:8])
            lines.append(
                f"Scanned PDFs without OCR yet: {scanned}. "
                "Call index_documents with ocr=true (or read_document_page on a specific file) to OCR them."
            )
        return "\n".join(lines)

    for i, item in enumerate(items, 1):
        unit = "slide" if item.get("ext") in (".pptx", ".odp") else "page"
        lines.append(
            f"{i}. {item['file']} ({unit} {item['page']}, score {item['score']:.2f})\n"
            f"   {item['snippet']}"
        )

    if res.get("needs_ocr_files"):
        scanned = ", ".join(res["needs_ocr_files"][:5])
        extra = len(res["needs_ocr_files"]) - 5
        suffix = f" (+{extra} more)" if extra > 0 else ""
        lines.append(f"\nNote: scanned PDFs not yet OCR'd: {scanned}{suffix}.")

    return "\n".join(lines)


def read_document_page(args):
    file_ref = str(args.get("file") or "").strip()
    if not file_ref:
        raise ValueError("file is required")
    if "page" not in args or args.get("page") is None:
        raise ValueError("page is required")

    data = _idx().read_document_page(file_ref, args["page"], ocr_on_demand=True)
    unit = "slide" if data.get("ext") in (".pptx", ".odp") else "page"
    ocr_tag = " [OCR]" if data.get("ocr_used") else ""
    header = f"# {data['file']} — {unit} {data['page']} of {data['page_count']}{ocr_tag}"
    body = (data.get("text") or "").strip()
    if not body:
        body = "(No extractable text on this page.)"
    return header + "\n\n" + _cut(body, 4000)


def _describe_read_page(args):
    f = str(args.get("file") or "").strip()
    p = args.get("page", "")
    return f"{f} (page {p})" if p != "" else f


def index_documents(args):
    ocr = bool(args.get("ocr", False))
    full = bool(args.get("full", False))

    status = _read_bg_status()
    if status.get("running") and _pid_alive(status.get("pid")):
        done = status.get("done", 0)
        total = status.get("total", 0)
        cur = status.get("current", "")
        prog = f"{done}/{total} files done" + (f" (now: {cur})" if cur else "")
        return f"Document indexing is already running in the background: {prog}."

    idx = _idx()
    plan = idx.plan_index_work(ocr=ocr, full=full)
    total = plan["total_files"]
    pending = plan["pending_files"]
    removed = plan["removed_files"]
    pending_emb = plan["pending_embed_chunks"]
    folders_str = ", ".join(plan["folders"])

    if total == 0 and removed == 0:
        return f"No supported documents found in {folders_str}."

    if pending == 0 and removed == 0 and pending_emb == 0:
        return f"All {total} document(s) in {folders_str} are already up to date (0 changed)."

    script = os.path.join(SHELL_DIR, "scripts", "docs-index.py")
    status_path = idx.get_status_path()
    log_path = idx.get_log_path()

    cmd = [sys.executable, script, "index", "--status-file", status_path]
    if ocr:
        cmd.append("--ocr")
    if full:
        cmd.append("--full")

    # Record initial running state before spawning so immediate re-calls see it
    idx._write_status(status_path, {
        "running": True,
        "pid": 0,
        "done": 0,
        "total": pending,
        "started": time.strftime("%Y-%m-%dT%H:%M:%S"),
    })

    with open(log_path, "ab") as log_f:
        proc = subprocess.Popen(
            cmd,
            stdin=subprocess.DEVNULL,
            stdout=log_f,
            stderr=log_f,
            start_new_session=True,
            close_fds=True,
        )

    idx._write_status(status_path, {
        "running": True,
        "pid": proc.pid,
        "done": 0,
        "total": pending,
        "started": time.strftime("%Y-%m-%dT%H:%M:%S"),
    })

    est = _fmt_duration(plan["estimated_seconds"])
    parts = [f"Started indexing in the background (low priority, PID {proc.pid})."]
    parts.append(
        f"Folders: {folders_str} — {pending} file(s) to index out of {total} total"
        + (f", {removed} removed" if removed else "")
        + (f", {pending_emb} pending chunk(s) to embed" if pending_emb else "")
        + (" (with OCR)" if ocr else "")
        + "."
    )
    parts.append(f"Estimated time: {est}.")
    if plan.get("skipped_oversize"):
        parts.append(f"Skipped {plan['skipped_oversize']} file(s) over 100 MB.")
    return " ".join(parts)


def _describe_index(args):
    idx = _idx()
    folders = ", ".join(idx.get_doc_folders())
    flags = []
    if args.get("ocr"):
        flags.append("with OCR")
    if args.get("full"):
        flags.append("full rebuild")
    suffix = f" ({', '.join(flags)})" if flags else ""
    return f"{folders}{suffix}"


# --- tool registry ----------------------------------------------------------

TOOLS = {
    "search_documents": {
        "fn": search_documents,
        "policy": "auto",
        "title": "Search documents",
        "description": (
            "Search the user's documents, lectures, books, and slides (PDF, Word, PowerPoint, "
            "OpenDocument, text) by meaning in Arabic and English. Returns the top 6 matching "
            "chunks with file name, page/slide number, and snippet."
        ),
        "params": {
            "query": {"type": "string", "description": "topic, question, or keywords to search for"},
        },
        "required": ["query"],
        "detail": "query",
    },
    "read_document_page": {
        "fn": read_document_page,
        "policy": "auto",
        "title": "Read document page",
        "description": (
            "Read the text of one page or slide from a document (cut to ~4000 characters). "
            "Use after search_documents to read full context around a hit; runs OCR on demand "
            "for scanned PDF pages."
        ),
        "params": {
            "file": {"type": "string", "description": "file name or relative path from search_documents"},
            "page": {"type": "integer", "description": "1-indexed page or slide number"},
        },
        "required": ["file", "page"],
        "describe": _describe_read_page,
        "check": lambda a: _check_file_arg(a.get("file")),
    },
    "index_documents": {
        "fn": index_documents,
        "policy": "ask",
        "title": "Index documents",
        "description": (
            "Index or re-index the user's document folders in the background at low priority. "
            "Reports how many files need indexing and how long it should take."
        ),
        "params": {
            "ocr": {"type": "boolean", "description": "also OCR scanned PDFs (up to 50 pages each)"},
            "full": {"type": "boolean", "description": "rebuild the whole index from scratch"},
        },
        "required": [],
        "describe": _describe_index,
    },
}
