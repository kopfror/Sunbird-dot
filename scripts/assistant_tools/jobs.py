"""Background jobs: Blue Line hands a long task to a specialist that works on its
own while the user does other things, then a notification says it is done.

A job runs `assistant.py job <id>` on its own. It cannot ask the user, so any
tool that needs approval is refused inside a job (it reports what the user
should do instead). At most 3 run at once. Jobs and their results are kept in
~/.local/state/sunbird/jobs/<id>.json.

The crew (roles and their wording) follows Roamies' subagents.mjs by Ken Kai
(https://github.com/KenKaiii/Roamies, AGPL-3.0); this file is therefore also
offered under the AGPL-3.0.
"""

import json
import os
import subprocess
import time
import uuid

from ._util import HOME, SHELL_DIR

STATE = os.path.join(os.environ.get("XDG_STATE_HOME") or os.path.join(HOME, ".local", "state"),
                     "sunbird", "jobs")
MAX_AT_ONCE = 3

ROLES = {
    "scout": ("Scout", "web",
              "You are the Scout: you find things out. Search widely, open the sources, cross-check, and report "
              "what is true with where it came from. Say plainly what you could not confirm."),
    "builder": ("Builder", "code",
                "You are the Builder: you make working things. Write the code or page, check it, fix what breaks, "
                "and hand back something that works rather than a plan."),
    "writer": ("Writer", "writing",
               "You are the Writer: you produce finished text. Match the tone and length asked for, keep every "
               "name, number and quote as given, and hand back the finished piece."),
    "reviewer": ("Reviewer", "reasoning",
                 "You are the Reviewer: you check work. Read it carefully and report real problems first, with "
                 "where they are and how to fix them. Do not rewrite what is fine."),
    "tidier": ("Tidier", "",
               "You are the Tidier: you put files in order. Propose one clear structure and say what should go "
               "where. Moving files needs the user's approval, so list the moves for them."),
}


def _jobs():
    out = []
    try:
        names = os.listdir(STATE)
    except OSError:
        return out
    for n in names:
        if n.endswith(".json"):
            try:
                with open(os.path.join(STATE, n)) as f:
                    out.append(json.load(f))
            except (OSError, ValueError):
                pass
    return sorted(out, key=lambda j: j.get("started", 0), reverse=True)


def _alive(pid):
    try:
        os.kill(int(pid), 0)
        return True
    except (OSError, ValueError, TypeError):
        return False


def start_job(args):
    role = str(args.get("role") or "scout")
    task = str(args.get("task") or "").strip()
    if role not in ROLES:
        raise ValueError(f"role must be one of {', '.join(ROLES)}")
    if not task:
        raise ValueError("what should the job do? give the full task with all details")
    running = [j for j in _jobs() if j.get("status") == "running" and _alive(j.get("pid"))]
    if len(running) >= MAX_AT_ONCE:
        raise ValueError(f"{MAX_AT_ONCE} jobs are already running; wait for one to finish")
    os.makedirs(STATE, exist_ok=True)
    jid = uuid.uuid4().hex[:8]
    job = {"id": jid, "role": role, "task": task, "status": "running", "started": int(time.time())}
    path = os.path.join(STATE, jid + ".json")
    with open(path, "w") as f:
        json.dump(job, f)
    p = subprocess.Popen(["python3", os.path.join(SHELL_DIR, "scripts", "assistant.py"), "job", jid],
                         stdin=subprocess.DEVNULL, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL,
                         start_new_session=True, cwd=HOME)
    job["pid"] = p.pid
    with open(path, "w") as f:
        json.dump(job, f)
    return (f"Started background job {jid} ({ROLES[role][0]}). Tell the user it is working on it and that a "
            "notification will say when it is done; they can ask you for the result later (list_jobs).")


def list_jobs(args):
    jobs = _jobs()[:10]
    if not jobs:
        return "No background jobs yet."
    lines = []
    for j in jobs:
        st = j.get("status")
        if st == "running" and not _alive(j.get("pid")):
            st = "stopped"
        when = time.strftime("%Y-%m-%d %H:%M", time.localtime(j.get("started", 0)))
        lines.append(f"- {j['id']} [{st}] {ROLES.get(j.get('role'), ('?',))[0]}, {when}: {j.get('task', '')[:120]}")
        if args.get("id") == j["id"] or (args.get("results") and j.get("result")):
            lines.append("  Result: " + (j.get("result") or j.get("error") or "(none yet)")[:4000])
    return "\n".join(lines)


def job_result(args):
    jid = str(args.get("id") or "")
    for j in _jobs():
        if j["id"] == jid:
            if j.get("status") == "running" and _alive(j.get("pid")):
                return f"Job {jid} is still working."
            return j.get("result") or ("Failed: " + j.get("error", "no result"))
    raise ValueError(f"no job {jid}; see list_jobs")


GUIDE = ("For long work the user does not need to watch (research with many sources, writing a long piece, "
         "reviewing a lot of text, building a script), use start_job: a specialist does it in the background "
         "and a notification says when it is done. Quick things you do yourself.")

TOOLS = {
    "start_job": {
        "fn": start_job, "policy": "auto", "title": "Start a background job",
        "description": "Hand a long task to a specialist that works in the background (it cannot ask the user, so "
                       "it only reads, searches and writes its result). Roles: scout = web research, builder = "
                       "code and scripts, writer = documents and text, reviewer = checks work, tidier = plans "
                       "how to sort files.",
        "params": {"role": {"type": "string", "enum": list(ROLES)},
                   "task": {"type": "string", "description": "the full task with every detail it needs"}},
        "required": ["role", "task"],
        "describe": lambda a: f"{ROLES.get(a.get('role'), ('?',))[0]}: {str(a.get('task', ''))[:100]}",
    },
    "list_jobs": {
        "fn": list_jobs, "policy": "auto", "title": "Background jobs",
        "description": "List background jobs and their state; results=true also shows finished results.",
        "params": {"results": {"type": "boolean"}, "id": {"type": "string"}},
        "required": [],
    },
    "job_result": {
        "fn": job_result, "policy": "auto", "title": "Job result", "detail": "id",
        "description": "The full result of one background job.",
        "params": {"id": {"type": "string"}}, "required": ["id"],
    },
}
