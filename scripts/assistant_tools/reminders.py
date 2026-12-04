"""Reminders: a desktop notification at a time the user asks for.

Each reminder is a transient systemd user timer (systemd-run --user) that runs
notify-send. They keep working when the shell or the assistant restarts, but
not across a reboot or log-out (said so to the user).
"""

import json
import re
import subprocess
import time
from datetime import datetime, timedelta

PREFIX = "sunbird-reminder-"
APP = "Blue Line"


def _systemctl(*args):
    return subprocess.run(["systemctl", "--user", *args], capture_output=True, text=True, timeout=15)


def _parse_when(args):
    """-> datetime (local) of the reminder."""
    mins = args.get("in_minutes")
    at = str(args.get("at", "") or "").strip()
    if mins not in (None, "", 0) and not at:
        m = float(mins)
        if m <= 0 or m > 60 * 24 * 30:
            raise ValueError("in_minutes must be between 1 minute and 30 days")
        return datetime.now() + timedelta(minutes=m)
    if not at:
        raise ValueError("give in_minutes or at")
    at = at.replace("T", " ")
    now = datetime.now()
    for fmt in ("%Y-%m-%d %H:%M", "%Y-%m-%d %H:%M:%S", "%H:%M"):
        try:
            when = datetime.strptime(at, fmt)
        except ValueError:
            continue
        if fmt == "%H:%M":   # today, or tomorrow if that time has passed
            when = now.replace(hour=when.hour, minute=when.minute, second=0, microsecond=0)
            if when <= now:
                when += timedelta(days=1)
        if when <= now:
            raise ValueError(f"{at} is in the past (now is {now:%Y-%m-%d %H:%M})")
        return when
    raise ValueError("at must look like 'YYYY-MM-DD HH:MM' or 'HH:MM' (24-hour, local time)")


def set_reminder(args):
    text = re.sub(r"\s+", " ", str(args.get("text", ""))).strip()[:200]
    if not text:
        raise ValueError("no reminder text")
    when = _parse_when(args)
    unit = f"{PREFIX}{int(time.time() * 1000)}"
    out = subprocess.run([
        "systemd-run", "--user", "--quiet", f"--unit={unit}", "--collect",
        f"--description=Sunbird reminder: {text}",
        f"--on-calendar={when:%Y-%m-%d %H:%M:%S}", "--timer-property=AccuracySec=1s",
        "notify-send", "-a", APP, "-u", "critical", "-i", "alarm-symbolic", "Reminder", text,
    ], capture_output=True, text=True, timeout=15)
    if out.returncode != 0:
        raise RuntimeError((out.stderr or out.stdout).strip() or "systemd-run failed")
    return (f"Reminder set for {when:%A %Y-%m-%d %H:%M}: \"{text}\" "
            "(a notification will pop up; reminders are lost if the computer restarts).")


def _list():
    out = _systemctl("list-timers", "--all", "--output=json", f"{PREFIX}*")
    items = []
    try:
        timers = json.loads(out.stdout or "[]")
    except json.JSONDecodeError:
        timers = []
    for t in timers:
        unit = (t.get("unit") or "").removesuffix(".timer")
        if not unit.startswith(PREFIX):
            continue
        desc = _systemctl("show", "-P", "Description", unit + ".timer").stdout.strip()
        nxt = t.get("next")
        when = datetime.fromtimestamp(nxt / 1e6).strftime("%a %Y-%m-%d %H:%M") if nxt else "?"
        items.append({"id": unit.removeprefix(PREFIX), "when": when,
                      "text": desc.removeprefix("Sunbird reminder: ")})
    return items


def list_reminders(args):
    items = _list()
    if not items:
        return "No reminders are set."
    return "\n".join(f"- [{i['id']}] {i['when']}: {i['text']}" for i in items)


def cancel_reminder(args):
    key = str(args.get("id_or_text", "")).strip().lower()
    if not key:
        raise ValueError("say which reminder (its id or words from it)")
    items = _list()
    match = [i for i in items if i["id"] == key] or [i for i in items if key in i["text"].lower()]
    if not match:
        return "No reminder matches that. " + list_reminders({})
    if len(match) > 1:
        return "More than one reminder matches; say which:\n" + \
            "\n".join(f"- [{i['id']}] {i['when']}: {i['text']}" for i in match)
    i = match[0]
    _systemctl("stop", f"{PREFIX}{i['id']}.timer")
    return f"Cancelled the reminder for {i['when']}: {i['text']}"


GUIDE = ("When the user asks to be reminded of something, use set_reminder with in_minutes "
         "(for 'in 20 minutes', 'in 2 hours') or at (local 'YYYY-MM-DD HH:MM', computed from the "
         "current time given below). Confirm the exact time back to the user.")

TOOLS = {
    "set_reminder": {
        "fn": set_reminder, "policy": "auto", "title": "Set a reminder",
        "description": "Show a desktop notification with a message at a later time.",
        "params": {"text": {"type": "string", "description": "what to remind, in the user's language"},
                   "in_minutes": {"type": "number", "description": "minutes from now"},
                   "at": {"type": "string", "description": "local time 'YYYY-MM-DD HH:MM' or 'HH:MM'"}},
        "required": ["text"],
        "describe": lambda a: (f"in {a.get('in_minutes')} min" if a.get("in_minutes") and not a.get("at")
                               else f"at {a.get('at')}") + f": {a.get('text', '')}",
    },
    "list_reminders": {
        "fn": list_reminders, "policy": "auto", "title": "Check reminders",
        "description": "List the reminders that are set.",
        "params": {},
    },
    "cancel_reminder": {
        "fn": cancel_reminder, "policy": "auto", "title": "Cancel a reminder",
        "description": "Cancel a reminder by its id or by words from its text.",
        "params": {"id_or_text": {"type": "string"}},
        "required": ["id_or_text"], "detail": "id_or_text",
    },
}
