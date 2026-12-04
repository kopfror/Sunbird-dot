"""Tools the Sunbird assistant can use on this computer (used by assistant.py).

Every module in this folder (not starting with "_") defines a `TOOLS` dict
and may define `GUIDE` (one or two sentences added to the system prompt).
They are collected here, so a new feature = a new module, nothing else to
edit. A tool entry:

    "name": {
        "fn": function(args: dict) -> str | {"text": str, "images": [path]},
        "policy": "auto" | "ask" | "local" | function(args) -> one of them,
        "title": "Short title for the UI",
        "description": "What it does, for the model",
        "params": {json-schema properties}, "required": [...],
        "detail": "param shown under the title"   # optional
        "describe": function(args) -> str          # optional, replaces detail
        "check": function(args) -> str             # optional: a reason to refuse
                                                   # BEFORE asking (see _guard.py)
    }

Policies:
  "auto"  runs without asking (only reads, or opens something harmless)
  "ask"   the user must approve it in the chat first
  "local" auto with Ollama (nothing leaves the computer), ask with an online
          provider (the result is sent to that company)

A tool may return pictures ({"text", "images"}): they are shown to the model
right after the tool result (used to look at the screen).
Nothing here runs sudo: the model is told to give the user such commands.
"""

import importlib
import json
import pkgutil
import sys

TOOLS = {}
MODULE_OF = {}        # tool name -> module name (light mode picks tools by group)
GUIDE_OF = {}         # module name -> its GUIDE
_GUIDES = []

for _m in pkgutil.iter_modules(__path__):
    if _m.name.startswith("_"):
        continue
    try:
        _mod = importlib.import_module(f"{__name__}.{_m.name}")
    except Exception as _e:   # one broken module must not take the assistant down
        print(f"assistant_tools: skipped {_m.name}: {type(_e).__name__}: {_e}", file=sys.stderr)
        continue
    TOOLS.update(getattr(_mod, "TOOLS", {}))
    for _n in getattr(_mod, "TOOLS", {}):
        MODULE_OF[_n] = _m.name
    if getattr(_mod, "GUIDE", ""):
        _GUIDES.append(_mod.GUIDE)
        GUIDE_OF[_m.name] = _mod.GUIDE

BASE_GUIDE = (
    "You can act on this computer with tools. Use them when the user asks you to do or check "
    "something, instead of only explaining. Prefer the specific tools (open_app, shell_panel, "
    "set_setting, set_wallpaper, system_status) over run_command. The user approves changes in "
    "the chat; if they decline, accept it and do not retry the same action. Never use sudo: "
    "give the user such commands to run themselves. After acting, say briefly what you did.")
GUIDE = " ".join([BASE_GUIDE, *_GUIDES])


def guide_for(names):
    """The guide for only these tools (light mode: a short prompt)."""
    mods = {MODULE_OF.get(n) for n in names}
    return " ".join([BASE_GUIDE, *(g for m, g in GUIDE_OF.items() if m in mods)])


# JSON-schema keys the model does not need (they only cost words in every request;
# the tools check their own inputs and tell the model what was wrong)
_NOISE = {"$schema", "minLength", "maxLength", "minimum", "maximum", "additionalProperties",
          "examples", "default", "title"}


def _lean(v):
    if isinstance(v, list):
        return [_lean(x) for x in v]
    if isinstance(v, dict):
        out = {}
        for k, x in v.items():
            if k in _NOISE:
                continue
            if k == "description" and isinstance(x, str):
                x = " ".join(x.split())
            out[k] = _lean(x)
        return out
    return v


def schemas():
    """[(name, description, json-schema)] for the providers."""
    out = []
    for name, t in TOOLS.items():
        schema = {"type": "object", "properties": _lean(t.get("params", {}))}
        if t.get("required"):
            schema["required"] = t["required"]
        out.append((name, " ".join(t["description"].split()), schema))
    return out


# Tools that can never be set to "always allow": each call needs its own look
# (the exact command, the file diff, what is moved or thrown away).
NEVER_ALWAYS = {"run_command", "write_file", "edit_file", "move_path", "trash_path",
                "make_folder", "write_note", "append_to_note"}


def always_allowed():
    """Tools the user set to "always allow" in Settings (assistant.alwaysAllow)."""
    try:
        import os
        base = os.environ.get("XDG_CONFIG_HOME") or os.path.expanduser("~/.config")
        with open(os.path.join(base, "sunbird", "config.json")) as f:
            names = (json.load(f).get("assistant") or {}).get("alwaysAllow") or []
        return {n for n in names if isinstance(n, str)} - NEVER_ALWAYS
    except (OSError, ValueError):
        return set()


def needs_approval(name, local, args=None):
    """A tool's "policy" may also be a function(args) -> "auto" | "ask" | "local",
    for tools where only some actions change things (memory: add is auto,
    replace/remove ask)."""
    policy = TOOLS[name]["policy"]
    if callable(policy):
        try:
            policy = policy(args if isinstance(args, dict) else {})
        except Exception:
            policy = "ask"
    ask = policy == "ask" or (policy == "local" and not local)
    return ask and name not in always_allowed()


def describe(name, args):
    """(title, detail) shown to the user for a tool call."""
    t = TOOLS.get(name)
    if not t:
        return name, json.dumps(args, ensure_ascii=False)
    if t.get("describe"):
        try:
            return t["title"], str(t["describe"](args))
        except Exception:
            pass
    detail = str(args.get(t["detail"], "")) if t.get("detail") else ""
    if args.get("why"):
        detail = f"{detail}\n({args['why']})" if detail else f"({args['why']})"
    return t["title"], detail


def check(name, args):
    """Reason this call is refused outright (hard limits, no approval can
    unlock it), or "". Runs before the user is asked."""
    t = TOOLS.get(name)
    if not t or not t.get("check") or not isinstance(args, dict):
        return ""
    try:
        return t["check"](args) or ""
    except Exception as e:
        return f"could not be checked ({type(e).__name__})"


from ._util import take_events  # noqa: E402,F401  (assistant.py: events for the character)


def run(name, args):
    """Runs a tool. Returns (ok, text for the model, [picture paths])."""
    t = TOOLS.get(name)
    if not t:
        return False, f"unknown tool '{name}'", []
    if not isinstance(args, dict):
        return False, "arguments must be a JSON object", []
    try:
        res = t["fn"](args)
    except Exception as e:
        return False, f"{type(e).__name__}: {e}", []
    if isinstance(res, dict):
        return True, str(res.get("text", "")), list(res.get("images") or [])
    return True, str(res), []
