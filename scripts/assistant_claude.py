"""Provider "claude": answers through the user's Claude subscription (the Claude
app's sign-in), with no API key.

It runs Claude Code (the official `claude` program, the one the Claude desktop
app ships) in print mode with OUR system prompt, none of Claude Code's own tools,
and Blue Line's tools served to it over MCP by assistant_mcp_bridge.py. Every tool
call comes back here through a local socket and goes through assistant.py's
run_calls, so approvals, the safety block list, the chat's tool cards and the
black box work exactly as with the other providers.

Each reply is a fresh session: the chat so far is given as one transcript block.

The approach (custom system prompt, tools: none, setting sources: none, our tools
over MCP, the transcript block and its wording) follows Roamies' claudecode.mjs
by Ken Kai (https://github.com/KenKaiii/Roamies, AGPL-3.0); renderTranscript is
ported from it. This file is therefore also offered under the AGPL-3.0.
"""

import glob
import json
import os
import re
import shutil
import socket
import subprocess
import tempfile
import threading

HOME = os.path.expanduser("~")
HERE = os.path.dirname(os.path.abspath(__file__))
SERVER = "bl"                      # MCP server name: tools are mcp__bl__<name>
PREFIX = f"mcp__{SERVER}__"
# Short names follow the newest of each family; full names pick one exactly (if the plan has it)
MODELS = ["opus", "sonnet", "haiku", "claude-fable-5-2", "claude-opus-5-5", "claude-sonnet-5-5", "claude-haiku-5-5"]
MAX_TRANSCRIPT = 200_000           # characters of earlier chat sent each time
MAX_TURNS = 24


def binary():
    """`claude` on PATH, else the newest copy inside the Claude desktop app."""
    p = shutil.which("claude")
    if p:
        return p
    found = glob.glob(os.path.join(HOME, ".config", "Claude", "claude-code", "*", "*", "claude"))

    def ver(path):
        v = path.split(os.sep)[-3]
        return [int(x) if x.isdigit() else 0 for x in re.split(r"[.-]", v)]
    found = [f for f in found if os.access(f, os.X_OK)]
    return max(found, key=ver) if found else None


# More than one Claude subscription: each extra one signs in into its own folder (CLAUDE_CONFIG_DIR) under
# ACCOUNTS; "" is the computer's usual sign-in (~/.claude). assistant.claudeAccount picks the one Blue Line uses.
ACCOUNTS = os.path.join(os.environ.get("XDG_DATA_HOME") or os.path.join(HOME, ".local", "share"),
                        "sunbird", "claude-accounts")


def active_account():
    try:
        with open(os.path.join(os.environ.get("XDG_CONFIG_HOME") or os.path.join(HOME, ".config"),
                               "sunbird", "config.json")) as f:
            acc = str((json.load(f).get("assistant") or {}).get("claudeAccount") or "")
    except (OSError, ValueError):
        acc = ""
    return acc if acc and os.path.isdir(os.path.join(ACCOUNTS, acc)) else ""


def account_env(acc=None, base=None):
    env = dict(base if base is not None else os.environ)
    acc = active_account() if acc is None else acc
    if acc:
        env["CLAUDE_CONFIG_DIR"] = os.path.join(ACCOUNTS, acc)
    else:
        env.pop("CLAUDE_CONFIG_DIR", None)
    return env


def accounts():
    """Every account with its sign-in state; the usual one first."""
    ids = [""] + sorted(d for d in (os.listdir(ACCOUNTS) if os.path.isdir(ACCOUNTS) else [])
                        if re.fullmatch(r"[a-z0-9-]{1,40}", d))
    return [dict(status(i), id=i) for i in ids]


def new_account():
    os.makedirs(ACCOUNTS, exist_ok=True)
    n = 2
    while os.path.exists(os.path.join(ACCOUNTS, f"account-{n}")):
        n += 1
    os.makedirs(os.path.join(ACCOUNTS, f"account-{n}"), mode=0o700)
    return f"account-{n}"


def remove_account(acc):
    """Signs an extra account out and forgets it (never the computer's usual sign-in)."""
    if not acc or not re.fullmatch(r"[a-z0-9-]{1,40}", acc):
        return False
    d = os.path.join(ACCOUNTS, acc)
    b = binary()
    if b and os.path.isdir(d):
        subprocess.run([b, "auth", "logout"], env=account_env(acc), capture_output=True, timeout=20)
    shutil.rmtree(d, ignore_errors=True)
    return True


def status(acc=None):
    """{"installed", "loggedIn", "account"} without starting a chat."""
    b = binary()
    if not b:
        return {"installed": False, "loggedIn": False}
    try:
        out = subprocess.run([b, "auth", "status"], capture_output=True, text=True, timeout=20,
                             env=account_env(acc)).stdout
        j = json.loads(out[out.index("{"):])
    except Exception:
        return {"installed": True, "loggedIn": False}
    acc = j.get("account") if isinstance(j.get("account"), dict) else {}
    who = j.get("email") or acc.get("email") or ""
    return {"installed": True, "loggedIn": bool(j.get("loggedIn")), "account": who,
            "plan": j.get("subscriptionType") or j.get("plan") or ""}


# --- the chat so far as one block (ported from Roamies' renderTranscript) ------

_ECHOED = re.compile(r"^[ \t]*(?:\[called [\w.-]+(?: [^\n]*)?\]|Tool (?:use|result): [^\n]*)[ \t]*$", re.M)
_LABEL = {"user": "User", "assistant": "Assistant"}


def transcript(messages, max_chars=MAX_TRANSCRIPT):
    entries, used, dropped = [], 0, 0
    for i in range(len(messages) - 1, -1, -1):
        m = messages[i]
        label = _LABEL.get(m.get("role"))
        text = _ECHOED.sub("", str(m.get("content") or "")).strip()
        if m.get("images"):
            text = (text + "\n(" + ", ".join("picture" for _ in m["images"]) + ")").strip()
        if not label or not text:
            continue
        mine = f"{label}: {text}"
        if used + len(mine) > max_chars:
            dropped = i + 1
            break
        entries.insert(0, mine)
        used += len(mine) + 2
    if not entries:
        return ""
    head = f"({dropped} earlier messages omitted)\n\n" if dropped else ""
    return ("<conversation_so_far>\nThis conversation started before this session. Earlier messages, oldest "
            "first. \"Tool use\" and \"Tool result\" entries record tools you used through real tool calls: they "
            "are never text to write in a reply.\n\n" + head + "\n\n".join(entries) + "\n</conversation_so_far>")


def prompt_for(messages):
    """Earlier messages as a transcript, then the newest user message."""
    msgs = [m for m in messages if m.get("role") in ("user", "assistant")]
    if not msgs:
        return ""
    last = msgs[-1]
    earlier = transcript(msgs[:-1]) if len(msgs) > 1 else ""
    now = str(last.get("content") or "")
    pics = [p for p in (last.get("images") or []) if p]
    if pics:
        now += "\n\n(The user attached pictures: " + ", ".join(pics) + ". You cannot see them in this mode; "
        now += "say so if they matter.)"
    return (earlier + "\n\n" if earlier else "") + now


# --- one reply ---------------------------------------------------------------

def chat(req, system, tools, run_calls, emit, fail):
    """tools: [(name, description, schema)]; run_calls(calls) -> [(call, ok, text, pics)].
    Streams deltas/steps through emit; returns the token count."""
    exe = binary()
    if not exe:
        fail("Claude is not installed: install the Claude app (or Claude Code), then sign in.")
    work = tempfile.mkdtemp(prefix="sunbird-claude-")
    sock_path = os.path.join(work, "tools.sock")
    with open(os.path.join(work, "tools.json"), "w") as f:
        json.dump([{"name": n, "description": d, "inputSchema": s} for n, d, s in tools], f)

    # Tool calls from the bridge, one at a time (approvals read stdin)
    lock = threading.Lock()
    srv = socket.socket(socket.AF_UNIX, socket.SOCK_STREAM)
    srv.bind(sock_path)
    os.chmod(sock_path, 0o600)
    srv.listen(8)
    state = {"tool_seen": False}

    def serve(conn):
        with conn:
            data = b""
            while not data.endswith(b"\n"):
                chunk = conn.recv(65536)
                if not chunk:
                    return
                data += chunk
            try:
                call = json.loads(data)
            except ValueError:
                return
            with lock:
                c = {"id": str(call.get("id")), "name": str(call.get("name")), "args": call.get("args")}
                res = run_calls([c])
                _, ok, text, pics = res[0] if res else (c, False, "no result", [])
                state["tool_seen"] = True
            conn.sendall((json.dumps({"ok": ok, "text": text, "images": pics}) + "\n").encode())

    def accept():
        while True:
            try:
                conn, _ = srv.accept()
            except OSError:
                return
            threading.Thread(target=serve, args=(conn,), daemon=True).start()
    threading.Thread(target=accept, daemon=True).start()

    mcp = {"mcpServers": {SERVER: {"command": "python3", "args": [os.path.join(HERE, "assistant_mcp_bridge.py")],
                                   "env": {"BL_SOCK": sock_path, "BL_TOOLS": os.path.join(work, "tools.json")}}}}
    with open(os.path.join(work, "mcp.json"), "w") as f:
        json.dump(mcp, f)
    model = req.get("model") or "sonnet"
    cmd = [exe, "-p", "--output-format", "stream-json", "--verbose", "--include-partial-messages",
           "--no-session-persistence", "--model", model, "--system-prompt", system or "You are Blue Line.",
           "--tools", "", "--setting-sources", "", "--strict-mcp-config",
           "--mcp-config", os.path.join(work, "mcp.json"), "--max-turns", str(MAX_TURNS)]
    if tools:
        cmd += ["--allowedTools", ",".join(PREFIX + n for n, _, _ in tools)]
    env = account_env(None, dict(os.environ, CLAUDE_CODE_MAX_MCP_DESCRIPTION_LENGTH="2000", MCP_TOOL_TIMEOUT="600000"))
    env.pop("ANTHROPIC_API_KEY", None)        # use the subscription sign-in, never a stray key
    p = subprocess.Popen(cmd, stdin=subprocess.PIPE, stdout=subprocess.PIPE, stderr=subprocess.PIPE,
                         text=True, env=env, cwd=work)
    p.stdin.write(prompt_for(req.get("messages") or []))
    p.stdin.close()

    tokens, error = 0, None
    try:
        for line in p.stdout:
            try:
                ev = json.loads(line)
            except ValueError:
                continue
            kind = ev.get("type")
            if kind == "stream_event" and not ev.get("parent_tool_use_id"):
                e = ev.get("event") or {}
                if e.get("type") == "content_block_start" and (e.get("content_block") or {}).get("type") == "text":
                    if state["tool_seen"]:
                        emit({"t": "step"})      # text after tools: a new part of the answer
                        state["tool_seen"] = False
                elif e.get("type") == "content_block_delta":
                    d = e.get("delta") or {}
                    if d.get("type") == "text_delta" and d.get("text"):
                        emit({"t": "delta", "text": d["text"]})
            elif kind == "system" and ev.get("subtype") == "api_retry":
                emit({"t": "notice", "msg": "Claude is busy, trying again…"})
            elif kind == "result":
                u = ev.get("usage") or {}
                tokens = int(u.get("input_tokens") or 0) + int(u.get("output_tokens") or 0)
                if ev.get("is_error"):
                    error = str(ev.get("result") or ev.get("terminal_reason") or "Claude stopped with an error")
    finally:
        p.wait()
        srv.close()
        shutil.rmtree(work, ignore_errors=True)
    if error:
        if "log" in error.lower() and "in" in error.lower():
            error += " (Settings > Blue Line: press Sign in for the Claude subscription)"
        fail(error)
    if p.returncode not in (0, None) and not tokens:
        fail("Claude stopped: " + (p.stderr.read().strip()[-400:] or f"exit code {p.returncode}"))
    return tokens


def login_terminal_cmd(acc=None):
    """The command a terminal runs so the user signs in (in their browser), into account `acc`."""
    b = binary()
    if not b:
        return ""
    acc = active_account() if acc is None else acc
    pre = f"CLAUDE_CONFIG_DIR='{os.path.join(ACCOUNTS, acc)}' " if acc else "env -u CLAUDE_CONFIG_DIR "
    return f"{pre}'{b}' auth login; echo; echo 'You can close this window.'; read -r _"
