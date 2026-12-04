#!/usr/bin/env python3
"""Offers the assistant's help when something breaks.

Follows the system journal (one `journalctl -f` process, filtered by the
journal itself, so it costs nothing while all is well) and reacts to:
  - an app crashing (systemd-coredump),
  - a service failing (user or system unit entering the failed state),
  - the out-of-memory killer closing an app.
For each real problem it shows a notification with "Ask the assistant";
clicking it opens the assistant panel with the problem already described
(what, when, program and version, the related log lines), and the
assistant answers.

Quiet by design: things stopped on purpose (SIGTERM/SIGKILL/SIGINT),
Sunbird's own test windows (`qs -p …`), reminder timers and test units are
ignored; the same problem is not reported again for 30 minutes; at most 3
notifications an hour. Only runs its checks when Settings have the
assistant on and "watch" on (re-read on every event).

Run by the systemd user unit extras/assistant/sunbird-assistant-watch.service.
"""

import json
import os
import re
import subprocess
import sys
import threading
import time
from datetime import datetime

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)

COREDUMP = "fc2e22bc6ee647b6b90729ab34a250b1"     # systemd-coredump: process dumped core
UNIT_FAILED = "d9b373ed55a64feb8242e02dbe79a49c"  # systemd: unit entered failed state
OOMD_KILL = "f10f1d06d0d64cdf8b7a6e3fb3b54b2a"    # systemd-oomd killed a cgroup (may vary)

QUIET_SIGNALS = {"SIGTERM", "SIGKILL", "SIGINT", "SIGHUP", "SIGPIPE"}
IGNORE_UNITS = re.compile(r"^(sunbird-reminder-|sunbird-watch-test|run-u\d|systemd-coredump@)")
SAME_AGAIN_S = 30 * 60
MAX_PER_HOUR = 3

STATE = os.path.join(os.environ.get("XDG_STATE_HOME") or os.path.expanduser("~/.local/state"),
                     "sunbird", "assistant-watch.json")
CONFIG = os.path.join(os.environ.get("XDG_CONFIG_HOME") or os.path.expanduser("~/.config"),
                      "sunbird", "config.json")
DRY = "--dry-run" in sys.argv          # print instead of notifying (tests)


def log(*a):
    print(datetime.now().strftime("%H:%M:%S"), *a, flush=True)


# --- settings and state ---------------------------------------------------------

def enabled():
    try:
        with open(CONFIG) as f:
            a = json.load(f).get("assistant") or {}
        return bool(a.get("enabled")) and bool(a.get("watch", True))
    except (OSError, ValueError):
        return False


def load_state():
    try:
        with open(STATE) as f:
            return json.load(f)
    except (OSError, ValueError):
        return {"seen": {}, "sent": []}


def save_state(st):
    os.makedirs(os.path.dirname(STATE), exist_ok=True)
    with open(STATE + ".tmp", "w") as f:
        json.dump(st, f)
    os.replace(STATE + ".tmp", STATE)


def should_report(key):
    """Not the same problem within 30 min, and at most 3 an hour."""
    now = time.time()
    st = load_state()
    st["seen"] = {k: t for k, t in st.get("seen", {}).items() if now - t < SAME_AGAIN_S}
    st["sent"] = [t for t in st.get("sent", []) if now - t < 3600]
    if key in st["seen"] or len(st["sent"]) >= MAX_PER_HOUR:
        save_state(st)
        return False
    st["seen"][key] = now
    st["sent"].append(now)
    save_state(st)
    return True


# --- helpers ----------------------------------------------------------------------

def arabic_user():
    """Arabic is one of the keyboard layouts: write the prepared question in Arabic."""
    try:
        out = subprocess.run(["hyprctl", "getoption", "input:kb_layout", "-j"],
                             capture_output=True, text=True, timeout=5).stdout
        return "ara" in json.loads(out).get("str", "")
    except Exception:
        return False


def package_of(path):
    if not path:
        return ""
    try:
        out = subprocess.run(["pacman", "-Qo", path], capture_output=True, text=True, timeout=10).stdout
        m = re.search(r"is owned by (\S+) (\S+)", out)
        return f"{m.group(1)} {m.group(2)}" if m else ""
    except Exception:
        return ""


def nice_name(exe, comm):
    """'Firefox' for /usr/lib/firefox/firefox, else the command name."""
    base = os.path.basename(exe or comm or "an app")
    pretty = {"firefox": "Firefox", "brave": "Brave", "nautilus": "Files", "kitty": "the terminal",
              "gnome-text-editor": "Text Editor", "clapper": "Clapper", "mpv": "mpv",
              "loupe": "Image Viewer", "file-roller": "Archive Manager", "Hyprland": "Hyprland",
              "quickshell": "the Sunbird shell", "qs": "the Sunbird shell"}
    return pretty.get(base, base)


def log_lines(unit=None, user_unit=None, since_us=None, n=30):
    cmd = ["journalctl", "--no-pager", "-o", "short-iso", "-n", str(n)]
    if unit:
        cmd += ["-u", unit]
    if user_unit:
        cmd += ["--user-unit", user_unit]
    if since_us:
        cmd += ["--since", datetime.fromtimestamp(since_us / 1e6 - 120).strftime("%Y-%m-%d %H:%M:%S")]
    try:
        return subprocess.run(cmd, capture_output=True, text=True, timeout=15).stdout.strip()
    except Exception:
        return ""


def redact(text):
    try:
        from assistant_blackbox import redact as r
        return r(text)
    except Exception:
        return text


# --- the three kinds of problems ---------------------------------------------------

def from_coredump(e):
    sig = e.get("COREDUMP_SIGNAL_NAME", "")
    cmdline = e.get("COREDUMP_CMDLINE", "")
    exe = e.get("COREDUMP_EXE", "")
    comm = e.get("COREDUMP_COMM", "")
    if sig in QUIET_SIGNALS:
        return None
    if re.search(r"(^|/)(qs|quickshell)\s+-p\s", cmdline):      # Sunbird test windows / standalone tests
        return None
    if e.get("COREDUMP_USER_UNIT", "").startswith(("sunbird-watch-test",)):
        return None
    name = nice_name(exe, comm)
    stack = "\n".join(str(e.get("MESSAGE", "")).splitlines()[:25])
    return {
        "key": f"crash:{exe or comm}",
        "title": f"{name[:1].upper() + name[1:]} closed unexpectedly",
        "body": f"It crashed ({sig or 'unknown signal'}). Blue Line can look at why.",
        "what": f"The program {exe or comm} crashed with {sig or 'a signal'}.",
        "details": {"program": exe or comm, "command line": cmdline[:200], "signal": sig,
                    "package": package_of(exe), "unit": e.get("COREDUMP_USER_UNIT") or e.get("COREDUMP_UNIT", "")},
        "log": stack,
    }


def from_failed_unit(e):
    unit = e.get("UNIT") or e.get("USER_UNIT") or ""
    if not unit or IGNORE_UNITS.match(unit):
        return None
    user = bool(e.get("USER_UNIT"))
    lines = log_lines(user_unit=unit if user else None, unit=None if user else unit, n=30)
    m = re.findall(r"Failed with result '([^']+)'", lines)
    result = m[-1] if m else ""
    if result == "core-dump":       # it crashed: the crash notice already covers it
        return None
    label = unit.removesuffix(".service")
    return {
        "key": f"unit:{unit}",
        "title": f"The service {label} failed",
        "body": "It stopped with an error. Blue Line can look at the log and help fix it.",
        "what": f"The {'user ' if user else ''}service {unit} failed" + (f" (result: {result})" if result else "") + ".",
        "details": {"service": unit, "kind": "user service" if user else "system service", "result": result},
        "log": lines,
    }


def from_oom(e):
    msg = str(e.get("MESSAGE", ""))
    m = re.search(r"Killed process (\d+) \(([^)]+)\)", msg)
    name = m.group(2) if m else "an app"
    return {
        "key": f"oom:{name}",
        "title": "An app was closed because memory was full",
        "body": f"{nice_name('', name)} was closed to free memory. Blue Line can help find what used it.",
        "what": f"The out-of-memory killer closed {name}: {msg[:200]}",
        "details": {"program": name, "memory now": subprocess.run(["free", "-h"], capture_output=True, text=True).stdout.strip()},
        "log": log_lines(since_us=int(e.get("__REALTIME_TIMESTAMP", "0") or 0), n=20),
    }


# --- notifying and asking ------------------------------------------------------------

def prepared_question(p):
    when = datetime.now().strftime("%Y-%m-%d %H:%M")
    details = "\n".join(f"- {k}: {v}" for k, v in p["details"].items() if v)
    log_text = redact(p["log"])[-3000:]
    if arabic_user():
        head = f"صار خطأ على جهازي ({when}): {p['what']}"
        tail = "شو اللي صار وكيف بقدر أصلّحه؟"
    else:
        head = f"Something went wrong on my computer ({when}): {p['what']}"
        tail = "What happened and how can I fix it?"
    return f"{head}\n\n{details}\n\nLog:\n```\n{log_text}\n```\n\n{tail}"


def notify(p):
    if DRY:
        log("WOULD NOTIFY:", p["title"], "|", p["body"])
        log("QUESTION:\n" + prepared_question(p)[:600])
        return
    try:
        out = subprocess.run(["notify-send", "-a", "Blue Line", "-i", "dialog-warning",
                              "--action=ask=Ask Blue Line", "--action=ignore=Ignore",
                              p["title"], p["body"]], capture_output=True, text=True, timeout=3600)
    except Exception as ex:
        log("notify failed:", ex)
        return
    if out.stdout.strip() == "ask":
        subprocess.run(["qs", "-c", "sunbird", "ipc", "call", "assistant", "ask", prepared_question(p)],
                       capture_output=True, timeout=20)


def handle(e):
    mid = e.get("MESSAGE_ID", "")
    try:
        if mid == COREDUMP:
            p = from_coredump(e)
        elif mid == UNIT_FAILED:
            p = from_failed_unit(e)
        elif mid == OOMD_KILL or (e.get("_TRANSPORT") == "kernel" and "Killed process" in str(e.get("MESSAGE", ""))
                                  and "Out of memory" in str(e.get("MESSAGE", ""))):
            p = from_oom(e)
        else:
            return
    except Exception as ex:
        log("could not read event:", ex)
        return
    if not p:
        return
    if not enabled():
        log("ignored (assistant or watch is off):", p["title"])
        return
    if not should_report(p["key"]):
        log("ignored (reported recently / too many this hour):", p["title"])
        return
    log("reporting:", p["title"])
    threading.Thread(target=notify, args=(p,), daemon=True).start()


def main():
    # One journalctl process; the journal filters (OR between groups), so
    # nothing else reaches us. -n 0: only new events from now on.
    cmd = ["journalctl", "-f", "-n", "0", "-o", "json",
           f"MESSAGE_ID={COREDUMP}", "+", f"MESSAGE_ID={UNIT_FAILED}", "+",
           f"MESSAGE_ID={OOMD_KILL}", "+", "_TRANSPORT=kernel"]
    log("watching the journal")
    proc = subprocess.Popen(cmd, stdout=subprocess.PIPE, text=True, bufsize=1)
    for line in proc.stdout:
        try:
            handle(json.loads(line))
        except ValueError:
            continue
    sys.exit(proc.wait() or 1)       # journalctl ended: let systemd restart us


if __name__ == "__main__":
    main()
