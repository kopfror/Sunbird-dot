"""Tools that read, write, edit, organize, and trash files inside the user's home folder."""

import difflib
import glob
import os
import shutil
import tempfile
import time

from ._util import _cut, _path, _run

MAX_TEXT_BYTES = 2 * 1024 * 1024
MAX_DIFF_LINES = 60

GUIDE = (
    "For files in ~, use write_file, edit_file, make_folder, move_path, and trash_path instead of "
    "run_command; read_file before editing, prefer edit_file for small changes, and tell the user "
    "the backup path. "
    "For multi-step tasks: plan in one sentence, check each result before the next step, stop and "
    "ask if unsure, and summarise what was done at the end."
)


def _home():
    return os.path.realpath(os.path.expanduser("~"))


def _blocked_dirs(home):
    dirs = [
        os.path.join(home, ".ssh"),
        os.path.join(home, ".gnupg"),
        os.path.join(home, ".mozilla"),
        os.path.join(home, ".config", "BraveSoftware"),
        os.path.join(home, ".config", "chromium"),
        os.path.join(home, ".config", "google-chrome"),
        os.path.join(home, ".local", "share", "sunbird", "keys"),
    ]
    xdg_cfg = os.environ.get("XDG_CONFIG_HOME")
    if xdg_cfg:
        for name in ("BraveSoftware", "chromium", "google-chrome"):
            dirs.append(os.path.join(xdg_cfg, name))
    xdg_data = os.environ.get("XDG_DATA_HOME")
    if xdg_data:
        dirs.append(os.path.join(xdg_data, "sunbird", "keys"))

    out = []
    for d in dirs:
        d = os.path.expanduser(d)
        for candidate in (os.path.normpath(d), os.path.realpath(d)):
            if candidate not in out:
                out.append(candidate)
    return out


def _safe_path(raw, *, protect_ancestors=False, keep_leaf_symlink=False):
    """Resolve symlinks and '..' and ensure the path is safely inside $HOME."""
    s = str(raw or "").strip()
    if not s:
        raise ValueError("path is required")
    home = _home()
    expanded = os.path.expanduser(s)
    if not os.path.isabs(expanded):
        expanded = os.path.join(home, expanded)
    real = os.path.realpath(expanded)

    if os.path.commonpath([home, real]) != home:
        raise ValueError(f"refused: path is outside your home folder ({home})")
    if real == home:
        raise ValueError("refused: cannot modify the home folder itself")

    blocked = _blocked_dirs(home)
    for b in blocked:
        if real == b or real.startswith(b + os.sep):
            raise ValueError(f"refused: '{s}' is inside a protected folder")
        if protect_ancestors and b.startswith(real + os.sep):
            raise ValueError(f"refused: '{s}' contains a protected folder")

    if keep_leaf_symlink:
        norm = os.path.normpath(expanded)
        parent_real = os.path.realpath(os.path.dirname(norm))
        leaf = os.path.join(parent_real, os.path.basename(norm))
        if os.path.commonpath([home, leaf]) != home or leaf == home:
            raise ValueError(f"refused: path is outside your home folder ({home})")
        for b in blocked:
            if leaf == b or leaf.startswith(b + os.sep):
                raise ValueError(f"refused: '{s}' is inside a protected folder")
            if protect_ancestors and b.startswith(leaf + os.sep):
                raise ValueError(f"refused: '{s}' contains a protected folder")
        return leaf

    return real


def _check_path(raw, *, protect_ancestors=False, keep_leaf_symlink=False):
    """Hard-limit check run before asking the user (returns a reason or '')."""
    if not str(raw or "").strip():
        return ""
    try:
        _safe_path(raw, protect_ancestors=protect_ancestors, keep_leaf_symlink=keep_leaf_symlink)
    except ValueError as e:
        msg = str(e)
        if "outside your home folder" in msg:
            return "touches a path outside your home folder"
        if "home folder itself" in msg:
            return "modifies your home folder itself"
        if "protected folder" in msg:
            return "touches a protected folder"
    return ""


def _check_move(args):
    return (
        _check_path(args.get("src"), protect_ancestors=True, keep_leaf_symlink=True)
        or _check_path(args.get("dst"), keep_leaf_symlink=True)
    )


def _backup_dir():
    base = os.environ.get("XDG_STATE_HOME") or os.path.join(_home(), ".local", "state")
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


def _fmt_size(nbytes):
    if nbytes < 1024:
        return f"{nbytes} B" if nbytes != 1 else "1 B"
    if nbytes < 1024 * 1024:
        return f"{nbytes / 1024:.1f} KB"
    return f"{nbytes / (1024 * 1024):.1f} MB"


def _read_utf8_text(path):
    if not os.path.isfile(path):
        raise ValueError(f"no such file: {path}")
    if os.path.getsize(path) > MAX_TEXT_BYTES:
        raise ValueError("file is larger than 2 MB")
    with open(path, "rb") as f:
        data = f.read()
    if b"\0" in data[:4096]:
        raise ValueError("this is not a text file")
    try:
        return data.decode("utf-8")
    except UnicodeDecodeError:
        raise ValueError("file is not valid UTF-8 text")


def _atomic_write_utf8(path, text):
    existed = os.path.exists(path)
    mode = os.stat(path).st_mode if existed else None
    parent = os.path.dirname(path)
    os.makedirs(parent, exist_ok=True)
    data = text.encode("utf-8")
    fd, tmp = tempfile.mkstemp(prefix=".sunbird-tmp-", dir=parent)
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


# --- read tools -------------------------------------------------------------

def list_files(args):
    path = _path(args.get("path"))
    pattern = str(args.get("pattern", "") or "*")
    if not os.path.isdir(path):
        raise ValueError(f"not a folder: {path}")
    items = sorted(glob.glob(os.path.join(path, pattern)))
    lines = []
    for p in items[:300]:
        try:
            size = os.path.getsize(p)
        except OSError:
            size = 0
        lines.append(("[dir] " if os.path.isdir(p) else f"{size:>10}  ") + os.path.basename(p))
    more = f"\n… and {len(items) - 300} more" if len(items) > 300 else ""
    return f"{path}:\n" + ("\n".join(lines) or "(empty)") + more


def read_file(args):
    path = _path(args.get("path"))
    if not os.path.isfile(path):
        raise ValueError(f"no such file: {path}")
    if os.path.getsize(path) > MAX_TEXT_BYTES:
        raise ValueError("file is larger than 2 MB")
    with open(path, "rb") as f:
        data = f.read()
    if b"\0" in data[:4096]:
        raise ValueError("this is not a text file")
    return _cut(data.decode("utf-8", "replace"), 20000)


# --- write / edit / organize tools ------------------------------------------

def write_file(args):
    path = _safe_path(args.get("path"))
    content = args.get("content")
    if not isinstance(content, str):
        raise ValueError("content must be a text string")
    if "\x00" in content:
        raise ValueError("only text files are supported (binary data refused)")
    if os.path.isdir(path):
        raise ValueError(f"path is a folder: {path}")

    backup = None
    if os.path.exists(path):
        with open(path, "rb") as f:
            head = f.read(4096)
        if b"\0" in head:
            raise ValueError("refusing to overwrite a non-text (binary) file")
        backup = _backup(path)

    nbytes = _atomic_write_utf8(path, content)
    if backup:
        return f"Replaced {path} ({_fmt_size(nbytes)}).\nBackup saved to: {backup}"
    return f"Created {path} ({_fmt_size(nbytes)})."


def _describe_write(args):
    raw = str(args.get("path") or "").strip()
    content = args.get("content")
    size = len(content.encode("utf-8")) if isinstance(content, str) else 0
    try:
        path = _safe_path(raw)
    except ValueError as e:
        return f"{raw}\n({e})"
    if os.path.isfile(path):
        old_size = _fmt_size(os.path.getsize(path))
        return f"{path}\nreplaces existing file · {_fmt_size(size)} (was {old_size})"
    return f"{path}\nnew file · {_fmt_size(size)}"


def edit_file(args):
    path = _safe_path(args.get("path"))
    old = args.get("old")
    new = args.get("new")
    if not isinstance(old, str) or not isinstance(new, str):
        raise ValueError("'old' and 'new' must be text strings")
    if not old:
        raise ValueError("'old' text must not be empty")
    if "\x00" in old or "\x00" in new:
        raise ValueError("only text files are supported (binary data refused)")
    if old == new:
        raise ValueError("'old' and 'new' are identical; nothing to change")

    text = _read_utf8_text(path)
    count = text.count(old)
    if count == 0:
        raise ValueError("text to replace was not found in the file")
    if count > 1:
        raise ValueError(
            f"ambiguous edit: text to replace appears {count} times; "
            "include more surrounding context so it matches exactly once"
        )

    backup = _backup(path)
    updated = text.replace(old, new, 1)
    _atomic_write_utf8(path, updated)
    return f"Edited {path}.\nBackup saved to: {backup}"


def _describe_edit(args):
    raw = str(args.get("path") or "").strip()
    old = args.get("old")
    new = args.get("new")
    try:
        path = _safe_path(raw)
    except ValueError as e:
        return f"{raw}\n({e})"
    if not isinstance(old, str) or not isinstance(new, str) or not old:
        return f"{path}\n(invalid edit arguments)"
    try:
        text = _read_utf8_text(path)
    except ValueError as e:
        return f"{path}\n({e})"
    count = text.count(old)
    if count == 0:
        return f"{path}\n(text to replace not found in file)"
    if count > 1:
        return f"{path}\n(ambiguous: text to replace appears {count} times)"

    updated = text.replace(old, new, 1)
    name = os.path.basename(path)
    diff = list(difflib.unified_diff(
        text.splitlines(),
        updated.splitlines(),
        fromfile="a/" + name,
        tofile="b/" + name,
        n=3,
        lineterm="",
    ))
    if not diff:
        return f"{path}\n(trailing newline changed)" if text != updated else f"{path}\n(no changes)"
    if len(diff) > MAX_DIFF_LINES:
        extra = len(diff) - MAX_DIFF_LINES
        diff = diff[:MAX_DIFF_LINES] + [f"… ({extra} more diff lines cut)"]
    return path + "\n" + "\n".join(diff)


def make_folder(args):
    path = _safe_path(args.get("path"))
    if os.path.isdir(path):
        return f"Folder already exists: {path}"
    if os.path.lexists(path):
        raise ValueError(f"a file already exists at {path}")
    os.makedirs(path, exist_ok=True)
    return f"Created folder: {path}"


def move_path(args):
    src = _safe_path(args.get("src"), protect_ancestors=True, keep_leaf_symlink=True)
    dst = _safe_path(args.get("dst"), keep_leaf_symlink=True)
    if not os.path.lexists(src):
        raise ValueError(f"not found: {src}")
    if os.path.lexists(dst):
        raise ValueError(f"refusing to overwrite existing path: {dst}")
    if os.path.isdir(src) and dst.startswith(src + os.sep):
        raise ValueError("cannot move a folder into itself")
    parent = os.path.dirname(dst)
    if not os.path.isdir(parent):
        raise ValueError(f"destination folder does not exist: {parent}")
    shutil.move(src, dst)
    return f"Moved {src} → {dst}"


def _describe_move(args):
    return f"{args.get('src', '')} → {args.get('dst', '')}"


def trash_path(args):
    path = _safe_path(args.get("path"), protect_ancestors=True, keep_leaf_symlink=True)
    if not os.path.lexists(path):
        raise ValueError(f"not found: {path}")
    code, out, err = _run(["gio", "trash", "--", path], 30)
    if code != 0:
        raise RuntimeError((err or out).strip() or "gio trash failed")
    return f"Moved to Trash: {path}"


TOOLS = {
    "list_files": {
        "fn": list_files, "policy": "auto", "title": "Look in a folder",
        "description": "List the files in a folder (optionally matching a glob pattern).",
        "params": {"path": {"type": "string"}, "pattern": {"type": "string"}},
        "required": ["path"], "detail": "path",
    },
    "read_file": {
        "fn": read_file, "policy": "auto", "title": "Read a file",
        "description": "Read a text file (config files, logs, scripts). Up to 20000 characters.",
        "params": {"path": {"type": "string"}},
        "required": ["path"], "detail": "path",
    },
    "write_file": {
        "fn": write_file, "policy": "ask", "title": "Write a file",
        "description": (
            "Create a new UTF-8 text file or replace an existing one inside the home folder. "
            "Existing files are backed up first. Prefer edit_file for small changes."
        ),
        "params": {
            "path": {"type": "string", "description": "file path inside $HOME"},
            "content": {"type": "string", "description": "full UTF-8 text content"},
        },
        "required": ["path", "content"],
        "describe": _describe_write,
        "check": lambda a: _check_path(a.get("path")),
    },
    "edit_file": {
        "fn": edit_file, "policy": "ask", "title": "Edit a file",
        "description": (
            "Replace one exact occurrence of 'old' with 'new' in a UTF-8 text file inside the "
            "home folder (fails if 'old' appears 0 or more than 1 times). Backs up the file first."
        ),
        "params": {
            "path": {"type": "string", "description": "file path inside $HOME"},
            "old": {"type": "string", "description": "exact text to find (must match once)"},
            "new": {"type": "string", "description": "replacement text"},
        },
        "required": ["path", "old", "new"],
        "describe": _describe_edit,
        "check": lambda a: _check_path(a.get("path")),
    },
    "make_folder": {
        "fn": make_folder, "policy": "ask", "title": "Create a folder",
        "description": "Create a folder (and missing parent folders) inside the home folder.",
        "params": {"path": {"type": "string", "description": "folder path inside $HOME"}},
        "required": ["path"], "detail": "path",
        "check": lambda a: _check_path(a.get("path")),
    },
    "move_path": {
        "fn": move_path, "policy": "ask", "title": "Move or rename",
        "description": (
            "Rename or move a file or folder inside the home folder. 'dst' is the full new path; "
            "refuses to overwrite if 'dst' already exists."
        ),
        "params": {
            "src": {"type": "string", "description": "existing file or folder path"},
            "dst": {"type": "string", "description": "new full path (must not already exist)"},
        },
        "required": ["src", "dst"],
        "describe": _describe_move,
        "check": _check_move,
    },
    "trash_path": {
        "fn": trash_path, "policy": "ask", "title": "Move to Trash",
        "description": (
            "Move a file or folder inside the home folder to the Trash (recoverable, never "
            "permanently deleted)."
        ),
        "params": {"path": {"type": "string", "description": "file or folder path inside $HOME"}},
        "required": ["path"], "detail": "path",
        "check": lambda a: _check_path(a.get("path"), protect_ancestors=True, keep_leaf_symlink=True),
    },
}
