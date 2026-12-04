"""Scheduled tasks: things Blue Line does on its own later (every morning, every
day at a time, or once). Stored in config.json (assistant.tasks); the shell
runs them (modules/assistant/Tasks.qml) and shows the answer in a see-through
box. Unlike reminders (a notification), a task is a request Blue Line carries
out at that time.
"""

import json
import os
import re
import time
from datetime import datetime


def _config_path():
    base = os.environ.get("XDG_CONFIG_HOME") or os.path.expanduser("~/.config")
    return os.path.join(base, "sunbird", "config.json")


def _load():
    try:
        with open(_config_path(), encoding="utf-8") as f:
            return json.load(f)
    except (OSError, ValueError):
        return {}


def _save(cfg):
    p = _config_path()
    os.makedirs(os.path.dirname(p), exist_ok=True)
    tmp = p + ".tmp"
    with open(tmp, "w", encoding="utf-8") as f:
        json.dump(cfg, f, indent=2, ensure_ascii=False)
    os.replace(tmp, p)        # the shell reloads config.json when it changes


def _tasks(cfg):
    return list((cfg.get("assistant") or {}).get("tasks") or [])


def _describe(t):
    if t.get("when") == "morning":
        return "every morning"
    if t.get("when") == "daily":
        return f"every day at {t.get('time')}"
    return f"once on {t.get('date')} at {t.get('time')}" + (" (done)" if t.get("done") else "")


def schedule_task(args):
    prompt = str(args.get("prompt", "")).strip()
    when = str(args.get("when", "")).strip().lower()
    t = str(args.get("time", "") or "").strip()
    d = str(args.get("date", "") or "").strip()
    if not prompt:
        raise ValueError("what should the task do?")
    if when not in ("daily", "once"):
        raise ValueError("when must be 'daily' or 'once'")
    if True:
        m = re.fullmatch(r"(\d{1,2}):(\d{2})", t)
        if not m or int(m.group(1)) > 23 or int(m.group(2)) > 59:
            raise ValueError("time must be HH:MM (24-hour)")
        t = f"{int(m.group(1)):02d}:{m.group(2)}"
    if when == "once":
        if not d:
            d = datetime.now().strftime("%Y-%m-%d")
        try:
            due = datetime.strptime(f"{d} {t}", "%Y-%m-%d %H:%M")
        except ValueError:
            raise ValueError("date must be YYYY-MM-DD") from None
        if due < datetime.now():
            raise ValueError("that time has already passed; give a later date or time")
    cfg = _load()
    tasks = _tasks(cfg)
    task = {"id": "t" + str(int(time.time() * 1000)), "prompt": prompt, "when": when,
            "time": t, "date": d if when == "once" else "",
            "enabled": True, "lastRun": "", "lastAsked": "", "done": False}
    tasks.append(task)
    cfg.setdefault("assistant", {})["tasks"] = tasks
    _save(cfg)
    return f"Saved task {task['id']}: {_describe(task)} - {prompt}"


def list_tasks(args):
    tasks = _tasks(_load())
    if not tasks:
        return "No scheduled tasks."
    return "\n".join(f"{t.get('id')}: {_describe(t)}{'' if t.get('enabled', True) else ' (off)'} - {t.get('prompt')}"
                     for t in tasks)


def cancel_task(args):
    key = str(args.get("id", "") or args.get("text", "")).strip()
    if not key:
        raise ValueError("which task? give its id or words from it")
    cfg = _load()
    tasks = _tasks(cfg)
    keep = [t for t in tasks if not (t.get("id") == key or key.lower() in str(t.get("prompt", "")).lower())]
    gone = len(tasks) - len(keep)
    if not gone:
        return f"No task matches '{key}'."
    cfg.setdefault("assistant", {})["tasks"] = keep
    _save(cfg)
    return f"Removed {gone} task(s)."


TOOLS = {
    "schedule_task": {
        "fn": schedule_task, "policy": "auto", "title": "Schedule a task",
        "description": "Save something for Blue Line to DO later on its own (not just a notification): every "
                       "day at a time, or once at a date and time (removed after it runs). "
                       "For a simple reminder message use set_reminder instead.",
        "params": {"prompt": {"type": "string", "description": "what to do then, as a full request in the user's language"},
                   "when": {"type": "string", "enum": ["daily", "once"]},
                   "time": {"type": "string", "description": "HH:MM, 24-hour (daily / once)"},
                   "date": {"type": "string", "description": "YYYY-MM-DD (once; default today)"}},
        "required": ["prompt", "when", "time"],
        "describe": lambda a: f"{a.get('when', '')} {a.get('time', '')}: {a.get('prompt', '')}",
    },
    "list_tasks": {
        "fn": list_tasks, "policy": "auto", "title": "List scheduled tasks",
        "description": "List Blue Line's scheduled tasks.",
        "params": {}, "required": [],
    },
    "cancel_task": {
        "fn": cancel_task, "policy": "auto", "title": "Cancel a scheduled task",
        "description": "Remove a scheduled task by its id or by words from it.",
        "params": {"id": {"type": "string", "description": "task id, or words from the task"}},
        "required": ["id"], "detail": "id",
    },
}
