"""MCP: ready-made tool servers for Blue Line (Model Context Protocol).

The user adds servers in Settings > Blue Line > Tool servers (config
assistant.mcp):

    {"name": "github", "command": "npx -y @modelcontextprotocol/server-github",
     "env": {"GITHUB_TOKEN": "..."}, "enabled": true, "trust": "ask"}
    {"name": "docs", "url": "https://example.com/mcp", "headers": {...}, ...}

A server's tool list is fetched once (assistant.py mcp-refresh, the Refresh
button) and kept in ~/.cache/sunbird/mcp/<name>.json, so a chat does not start
every server just to learn its tools. A server is only started when one of its
tools is called, and stopped right after.

Tools are named mcp_<server>_<tool>. trust "ask" (default): every call is
approved in the chat; "auto": runs without asking.
No packages needed: JSON-RPC over stdio (one JSON per line) or streamable HTTP.
"""

import base64
import json
import os
import re
import shlex
import subprocess
import tempfile
import threading
import time
import urllib.request

PROTOCOL = "2025-06-18"
HOME = os.path.expanduser("~")
CACHE = os.path.join(os.environ.get("XDG_CACHE_HOME") or os.path.join(HOME, ".cache"), "sunbird", "mcp")
CONFIG = os.path.join(os.environ.get("XDG_CONFIG_HOME") or os.path.join(HOME, ".config"),
                      "sunbird", "config.json")
MAX_TEXT = 12000          # a tool result longer than this is cut (small context models)


def servers():
    try:
        with open(CONFIG) as f:
            s = (json.load(f).get("assistant") or {}).get("mcp") or []
    except (OSError, ValueError):
        return []
    return [x for x in s if isinstance(x, dict) and x.get("name") and (x.get("command") or x.get("url"))]


def _slug(s):
    return re.sub(r"[^a-zA-Z0-9_]+", "_", str(s)).strip("_").lower() or "x"


def _cache_path(name):
    return os.path.join(CACHE, _slug(name) + ".json")


# --- connections ------------------------------------------------------------

class McpError(Exception):
    pass


class Stdio:
    def __init__(self, srv, timeout):
        cmd = srv["command"]
        argv = shlex.split(cmd) if isinstance(cmd, str) else list(cmd) + list(srv.get("args") or [])
        env = dict(os.environ, **{str(k): str(v) for k, v in (srv.get("env") or {}).items()})
        try:
            self.p = subprocess.Popen(argv, stdin=subprocess.PIPE, stdout=subprocess.PIPE,
                                      stderr=subprocess.PIPE, text=True, env=env, cwd=HOME,
                                      start_new_session=True)
        except OSError as e:
            raise McpError(f"could not start '{argv[0]}': {e.strerror or e}")
        self.timeout, self.err = timeout, []
        self.lines = []
        self.cv = threading.Condition()
        threading.Thread(target=self._read, daemon=True).start()
        threading.Thread(target=self._read_err, daemon=True).start()

    def _read(self):
        for line in self.p.stdout:
            with self.cv:
                self.lines.append(line)
                self.cv.notify_all()
        with self.cv:
            self.lines.append(None)
            self.cv.notify_all()

    def _read_err(self):
        for line in self.p.stderr:
            self.err = (self.err + [line.rstrip()])[-5:]

    def send(self, msg):
        try:
            self.p.stdin.write(json.dumps(msg) + "\n")
            self.p.stdin.flush()
        except (BrokenPipeError, OSError):
            raise McpError("the server stopped" + self._why())

    def _why(self):
        return (": " + " | ".join(self.err[-3:])) if self.err else ""

    def request(self, mid, method, params):
        self.send({"jsonrpc": "2.0", "id": mid, "method": method, "params": params})
        end = time.time() + self.timeout
        with self.cv:
            while True:
                while self.lines:
                    line = self.lines.pop(0)
                    if line is None:
                        raise McpError("the server stopped" + self._why())
                    try:
                        msg = json.loads(line)
                    except ValueError:
                        continue                # servers sometimes print logs on stdout
                    if msg.get("id") == mid and ("result" in msg or "error" in msg):
                        return msg
                    if "method" in msg and "id" in msg:     # a request to us: say we can't
                        self.send({"jsonrpc": "2.0", "id": msg["id"],
                                   "error": {"code": -32601, "message": "not supported"}})
                left = end - time.time()
                if left <= 0:
                    raise McpError(f"no answer after {self.timeout} s" + self._why())
                self.cv.wait(left)

    def notify(self, method):
        self.send({"jsonrpc": "2.0", "method": method})

    def close(self):
        try:
            self.p.stdin.close()
            self.p.wait(2)
        except Exception:
            try:
                os.killpg(self.p.pid, 15)
                self.p.wait(2)
            except Exception:
                try:
                    os.killpg(self.p.pid, 9)
                except Exception:
                    pass


class Http:
    def __init__(self, srv, timeout):
        self.url, self.timeout = srv["url"], timeout
        self.headers = {str(k): str(v) for k, v in (srv.get("headers") or {}).items()}
        self.session = None

    def _post(self, msg):
        h = {"Content-Type": "application/json", "Accept": "application/json, text/event-stream",
             "MCP-Protocol-Version": PROTOCOL, **self.headers}
        if self.session:
            h["Mcp-Session-Id"] = self.session
        req = urllib.request.Request(self.url, data=json.dumps(msg).encode(), headers=h, method="POST")
        try:
            return urllib.request.urlopen(req, timeout=self.timeout)
        except urllib.error.HTTPError as e:
            raise McpError(f"HTTP {e.code}: {e.read()[:300].decode(errors='replace')}")
        except (urllib.error.URLError, OSError) as e:
            raise McpError(f"could not reach {self.url}: {getattr(e, 'reason', e)}")

    def request(self, mid, method, params):
        r = self._post({"jsonrpc": "2.0", "id": mid, "method": method, "params": params})
        self.session = r.headers.get("Mcp-Session-Id") or self.session
        if "text/event-stream" in (r.headers.get("Content-Type") or ""):
            data = []
            for raw in r:
                line = raw.decode(errors="replace").rstrip("\r\n")
                if line.startswith("data:"):
                    data.append(line[5:].strip())
                elif not line and data:
                    try:
                        msg = json.loads("\n".join(data))
                    except ValueError:
                        msg = {}
                    data = []
                    if msg.get("id") == mid:
                        return msg
            raise McpError("the server closed the stream without an answer")
        return json.loads(r.read() or b"{}")

    def notify(self, method):
        try:
            self._post({"jsonrpc": "2.0", "method": method}).read()
        except McpError:
            pass

    def close(self):
        pass


class Session:
    """with Session(srv) as s: s.call("tools/list", {})"""

    def __init__(self, srv, timeout=60):
        self.srv, self.timeout, self.mid = srv, timeout, 0

    def __enter__(self):
        self.c = Http(self.srv, self.timeout) if self.srv.get("url") else Stdio(self.srv, self.timeout)
        try:
            self.call("initialize", {"protocolVersion": PROTOCOL, "capabilities": {},
                                     "clientInfo": {"name": "sunbird-blue-line", "version": "1"}})
            self.c.notify("notifications/initialized")
        except Exception:
            self.c.close()
            raise
        return self

    def __exit__(self, *exc):
        self.c.close()

    def call(self, method, params):
        self.mid += 1
        msg = self.c.request(self.mid, method, params)
        if "error" in msg:
            e = msg["error"] or {}
            raise McpError(str(e.get("message") or e))
        return msg.get("result") or {}


# --- tool list (cached) -----------------------------------------------------

def refresh(srv):
    """Connect, list the tools, save them. Returns {name, ok, tools|error}."""
    try:
        with Session(srv, timeout=90) as s:   # npx/uvx download the server the first time
            tools, cursor = [], None
            for _ in range(20):
                res = s.call("tools/list", {"cursor": cursor} if cursor else {})
                tools += res.get("tools") or []
                cursor = res.get("nextCursor")
                if not cursor:
                    break
    except Exception as e:
        return {"name": srv["name"], "ok": False, "error": str(e)}
    os.makedirs(CACHE, exist_ok=True)
    with open(_cache_path(srv["name"]), "w") as f:
        json.dump({"time": int(time.time()), "tools": tools}, f)
    return {"name": srv["name"], "ok": True, "tools": [t.get("name") for t in tools]}


def cached_tools(name):
    try:
        with open(_cache_path(name)) as f:
            return json.load(f).get("tools") or []
    except (OSError, ValueError):
        return []


# --- calling ----------------------------------------------------------------

def _result(res):
    texts, images = [], []
    for c in res.get("content") or []:
        kind = c.get("type")
        if kind == "text":
            texts.append(c.get("text", ""))
        elif kind == "image" and c.get("data"):
            ext = (c.get("mimeType") or "image/png").split("/")[-1].split("+")[0]
            fd, path = tempfile.mkstemp(prefix="sunbird-mcp-", suffix="." + ext)
            with os.fdopen(fd, "wb") as f:
                f.write(base64.b64decode(c["data"]))
            images.append(path)
        elif kind == "resource":
            r = c.get("resource") or {}
            texts.append(r.get("text") or f"[resource {r.get('uri', '')}]")
        elif kind == "resource_link":
            texts.append(f"[link {c.get('name', '')}: {c.get('uri', '')}]")
    if not texts and res.get("structuredContent") is not None:
        texts.append(json.dumps(res["structuredContent"], ensure_ascii=False))
    text = "\n".join(texts) or "(no text)"
    if len(text) > MAX_TEXT:
        text = text[:MAX_TEXT] + f"\n…(cut, {len(text)} characters in all)"
    if res.get("isError"):
        raise McpError(text)
    return {"text": text, "images": images} if images else text


def _caller(srv, tool):
    def fn(args):
        args = {k: v for k, v in args.items() if k != "why"}
        with Session(srv) as s:
            return _result(s.call("tools/call", {"name": tool, "arguments": args}))
    return fn


def _describe(args):
    """All inputs on one short line for the approval card: a=1, b=2"""
    parts = [f"{k}={json.dumps(v, ensure_ascii=False) if not isinstance(v, str) else v}"
             for k, v in args.items() if k != "why"]
    text = ", ".join(parts)
    return text if len(text) <= 200 else text[:200] + "…"


TOOLS = {}
for _srv in servers():
    if not _srv.get("enabled", True):
        continue
    for _t in cached_tools(_srv["name"]):
        if not _t.get("name"):
            continue
        _name = f"mcp_{_slug(_srv['name'])}_{_slug(_t['name'])}"[:64]
        _schema = _t.get("inputSchema") or {}
        TOOLS[_name] = {
            "fn": _caller(_srv, _t["name"]),
            "policy": "auto" if _srv.get("trust") == "auto" else "ask",
            "title": f"{_srv['name']}: {_t.get('title') or _t['name']}",
            "description": f"[tool server {_srv['name']}] " + (_t.get("description") or _t["name"])[:600],
            "params": _schema.get("properties") or {},
            "required": _schema.get("required") or [],
            "describe": _describe,
        }

GUIDE = ("Tools starting with mcp_ come from tool servers the user added; use them when they fit."
         if TOOLS else "")
