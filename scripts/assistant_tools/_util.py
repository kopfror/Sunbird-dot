"""Shared helpers for the assistant's tool modules."""

import os
import subprocess

HOME = os.path.expanduser("~")
# repo root: scripts/assistant_tools/_util.py -> ../..
SHELL_DIR = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
MAX_OUT = 6000           # characters of output given back to the model
CMD_TIMEOUT = 60         # seconds


# Events a tool sends to Blue Line's on-screen character (a drawing): assistant.py
# passes them on after the tool has run (take_events).
EVENTS = []


def queue_event(ev):
    EVENTS.append(ev)


def take_events():
    out = EVENTS[:]
    EVENTS.clear()
    return out


def _cut(text, limit=MAX_OUT):
    text = text or ""
    if len(text) <= limit:
        return text
    return text[:limit] + f"\n… ({len(text) - limit} more characters cut)"


def _path(p):
    return os.path.abspath(os.path.expanduser(str(p or "").strip() or "~"))


def _ipc(target, function, *args):
    out = subprocess.run(["qs", "-c", "sunbird", "ipc", "call", target, function, *map(str, args)],
                         capture_output=True, text=True, timeout=15)
    if out.returncode != 0:
        raise RuntimeError((out.stderr or out.stdout).strip() or f"ipc {target}.{function} failed")
    return out.stdout.strip()


def _run(cmd, timeout=CMD_TIMEOUT):
    out = subprocess.run(cmd, capture_output=True, text=True, timeout=timeout, cwd=HOME)
    return out.returncode, out.stdout, out.stderr


