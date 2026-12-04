#!/usr/bin/env python3
"""MCP server (stdio) that gives Blue Line's tools to Claude Code.

Started by Claude Code for one reply (assistant_claude.py writes its config).
BL_TOOLS = a JSON file with the tool list; BL_SOCK = a unix socket where
assistant.py runs each call (asking the user first where needed) and sends back
{"ok", "text", "images"}. Nothing runs here: this only passes calls along.
"""

import base64
import json
import mimetypes
import os
import socket
import sys
import threading

TOOLS = json.load(open(os.environ["BL_TOOLS"]))
SOCK = os.environ["BL_SOCK"]
out_lock = threading.Lock()


def send(msg):
    with out_lock:
        sys.stdout.write(json.dumps(msg) + "\n")
        sys.stdout.flush()


def call(mid, params):
    name = str(params.get("name", ""))
    args = params.get("arguments") or {}
    try:
        s = socket.socket(socket.AF_UNIX, socket.SOCK_STREAM)
        s.connect(SOCK)
        s.sendall((json.dumps({"id": f"cc{mid}", "name": name, "args": args}) + "\n").encode())
        data = b""
        while not data.endswith(b"\n"):
            chunk = s.recv(65536)
            if not chunk:
                break
            data += chunk
        s.close()
        res = json.loads(data)
    except Exception as e:
        res = {"ok": False, "text": f"Blue Line could not run the tool: {e}"}
    content = [{"type": "text", "text": str(res.get("text") or "(no output)")}]
    for path in res.get("images") or []:
        try:
            with open(path, "rb") as f:
                content.append({"type": "image", "data": base64.b64encode(f.read()).decode(),
                                "mimeType": mimetypes.guess_type(path)[0] or "image/png"})
        except OSError:
            pass
    send({"jsonrpc": "2.0", "id": mid, "result": {"content": content, "isError": not res.get("ok")}})


for line in sys.stdin:
    try:
        msg = json.loads(line)
    except ValueError:
        continue
    method, mid = msg.get("method"), msg.get("id")
    if mid is None:
        continue                          # notifications
    if method == "initialize":
        send({"jsonrpc": "2.0", "id": mid, "result": {
            "protocolVersion": (msg.get("params") or {}).get("protocolVersion", "2025-06-18"),
            "capabilities": {"tools": {}}, "serverInfo": {"name": "blue-line", "version": "1"}}})
    elif method == "tools/list":
        send({"jsonrpc": "2.0", "id": mid, "result": {"tools": TOOLS}})
    elif method == "tools/call":
        # in a thread: a call can wait minutes for the user's approval
        threading.Thread(target=call, args=(mid, msg.get("params") or {}), daemon=True).start()
    elif method == "ping":
        send({"jsonrpc": "2.0", "id": mid, "result": {}})
    else:
        send({"jsonrpc": "2.0", "id": mid, "error": {"code": -32601, "message": f"no method {method}"}})
