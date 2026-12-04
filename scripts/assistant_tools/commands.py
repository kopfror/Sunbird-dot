"""Running shell commands (never with sudo; never the commands in _guard.py)."""

import re
import subprocess

from ._guard import REFUSAL, blocked
from ._util import CMD_TIMEOUT, _cut, _run

_SUDO = re.compile(r"(^|[;&|(`\s])(sudo|doas|pkexec|su)(\s|$)")


def run_command(args):
    cmd = str(args.get("command", "")).strip()
    if not cmd:
        raise ValueError("empty command")
    why = blocked(cmd)          # also checked before asking; this is a second lock
    if why:
        return REFUSAL.format(why=why)
    if _SUDO.search(cmd):
        return ("Not run: commands that need administrator rights (sudo) are never run by the "
                "assistant. Give the user the exact command to run in a terminal.")
    try:
        code, out, err = _run(["bash", "-c", cmd])
    except subprocess.TimeoutExpired:
        return f"Stopped after {CMD_TIMEOUT} s (time limit)."
    text = out + (("\n[stderr]\n" + err) if err.strip() else "")
    return f"exit code {code}\n" + _cut(text.strip() or "(no output)")


TOOLS = {
    "run_command": {
        "fn": run_command, "policy": "ask", "title": "Run a command",
        "description": "Run a bash command as the user (no sudo; 60 s limit) and get its output. "
                       "Use it to inspect or fix things when no other tool fits. The user sees "
                       "and approves the exact command first.",
        "params": {"command": {"type": "string"},
                   "why": {"type": "string", "description": "one short sentence for the user"}},
        "required": ["command"], "detail": "command",
        "check": lambda a: blocked(a.get("command", "")),
    },
}
