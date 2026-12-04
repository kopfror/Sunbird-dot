#!/usr/bin/env python3
"""Sunbird assistant backend: one small helper that talks to the AI providers.

The shell (services/Assistant.qml) runs this script and reads JSON lines from
its stdout, so the QML side never deals with HTTP, SSE or API keys.

Providers:
  ollama     local Ollama server (default http://localhost:11434)
  openai     any OpenAI-compatible API (OpenAI, OpenRouter, Groq, Gemini's
             OpenAI endpoint, LM Studio, ...); baseUrl must end at /v1
  anthropic  Claude (Anthropic Messages API)
  claude     Claude with the user's subscription (the Claude app's sign-in, no
             key): runs Claude Code with Blue Line's tools (assistant_claude.py)

Commands:
  chat               reads ONE line of JSON from stdin (more lines later:
                     {"id", "ok"} answers to "confirm" events):
                       {"provider", "baseUrl", "model", "system",
                        "tools": true|false,
                        "messages": [{"role": "user"|"assistant", "content",
                                      "images": ["/path/to/picture.png", ...]}]}
                     Images are shrunk (ImageMagick) and sent with their message.
                     prints events, one JSON object per line:
                       {"t": "delta", "text": "..."}
                       {"t": "tool", "id", "title", "detail", "state", "output"?}
                          state: pending | running | done | error | denied
                       {"t": "confirm", "id", "title", "detail"}  -> wait for
                          {"id": ..., "ok": true|false} on stdin
                       {"t": "step"}     text after tool calls starts a new part
                       {"t": "notice", "msg": "..."}
                       {"t": "done", "model": "...", "tokens": N}
                       {"t": "error", "msg": "..."}
  models PROVIDER [BASE_URL]
                     prints {"t": "models", "list": [...]} or an error event
  calibrate MODEL [RESERVE_MB]
                     finds the biggest context that keeps an Ollama model fully on
                     the graphics card with RESERVE_MB (300: up to 5.7 GB used of 6, the user's limit 2026-12-03) free; saves it
  info PROVIDER BASE_URL MODEL
                     prints {"t": "info", "vision": true|false}
  set-key PROVIDER   reads the API key as one line from stdin and stores it
                     in ~/.local/share/sunbird/keys/PROVIDER.key (mode 600)
  has-key PROVIDER   prints {"t": "key", "has": true|false}
  del-key PROVIDER   removes the stored key

Keys never go through argv or config.json. ANTHROPIC_API_KEY / OPENAI_API_KEY
in the environment are used when no key file exists.
"""

import atexit
import base64
import json
import os
import re
import select
import shutil
import signal
import subprocess
import sys
import time
import urllib.error
import urllib.request

DEFAULT_URLS = {
    "ollama": "http://localhost:11434",
    "openai": "https://api.openai.com/v1",
    "anthropic": "https://api.anthropic.com",
}
ENV_KEYS = {"openai": "OPENAI_API_KEY", "anthropic": "ANTHROPIC_API_KEY"}
ANTHROPIC_VERSION = "2026-10-21"
TIMEOUT = 300  # seconds without any data before giving up


BOX = None   # the black box of the current chat request (assistant_blackbox.py)
ALLOWED = None   # tools allowed in this request (None = all); set during a /learn review


MUTE_DELTAS = False      # True while a teammate works: its words are not Blue Line's answer


SENT = False             # True once words or a tool reached the user: no switching models after that


class Fallback(Exception):
    """This model could not answer; another one may (assistant.backup)."""


def _fallback(msg):
    raise Fallback(msg)


JOB = None               # a background job being run (assistant.py job ID): its words are collected


def emit(obj):
    global SENT
    if MUTE_DELTAS and obj.get("t") == "delta":
        return
    if JOB is not None:
        if obj.get("t") == "delta":
            JOB["parts"][-1] += obj["text"]
        elif obj.get("t") == "step":
            JOB["parts"].append("")
        elif obj.get("t") == "error":
            JOB["error"] = obj.get("msg", "")
        return
    if obj.get("t") == "delta" or (obj.get("t") == "tool" and obj.get("state") in ("pending", "running")):
        SENT = True
    if BOX:
        BOX.event(obj)
    sys.stdout.write(json.dumps(obj, ensure_ascii=False) + "\n")
    sys.stdout.flush()


def fail(msg):
    emit({"t": "error", "msg": msg})
    sys.exit(1)


# --- keys -------------------------------------------------------------------

def key_dir():
    base = os.environ.get("XDG_DATA_HOME") or os.path.expanduser("~/.local/share")
    return os.path.join(base, "sunbird", "keys")


def key_path(provider):
    # elevenlabs, azure: were for the voice (removed 2026-12-03); harmless
    if provider not in ("openai", "anthropic", "elevenlabs", "azure"):
        fail(f"provider '{provider}' does not use a key")
    return os.path.join(key_dir(), provider + ".key")


def read_key(provider):
    if provider in ("ollama", "claude"):      # claude: the subscription sign-in, no key
        return ""
    try:
        with open(key_path(provider)) as f:
            return f.read().strip()
    except FileNotFoundError:
        return os.environ.get(ENV_KEYS.get(provider, ""), "").strip()


def set_key(provider):
    key = sys.stdin.readline().strip()
    if not key:
        fail("empty key")
    os.makedirs(key_dir(), mode=0o700, exist_ok=True)
    os.chmod(key_dir(), 0o700)
    path = key_path(provider)
    fd = os.open(path + ".tmp", os.O_WRONLY | os.O_CREAT | os.O_TRUNC, 0o600)
    with os.fdopen(fd, "w") as f:
        f.write(key + "\n")
    os.replace(path + ".tmp", path)
    if provider == "azure":
        # Azure Speech also needs the region of the resource, on the next line.
        region = sys.stdin.readline().strip().lower()
        if re.fullmatch(r"[a-z0-9]+", region):
            with open(os.path.join(key_dir(), "azure.region"), "w") as f:
                f.write(region + "\n")
    emit({"t": "key", "has": True})


# --- http -------------------------------------------------------------------

def base_url(provider, given):
    if provider == "claude":          # runs the claude program, no server address
        return ""
    url = (given or DEFAULT_URLS.get(provider, "")).rstrip("/")
    if not url:
        fail(f"unknown provider '{provider}'")
    return url


def headers(provider, key):
    h = {"Content-Type": "application/json", "Accept": "application/json"}
    if provider == "anthropic":
        h["x-api-key"] = key
        h["anthropic-version"] = ANTHROPIC_VERSION
    elif provider == "openai" and key:
        h["Authorization"] = "Bearer " + key
    return h


def open_url(url, hdrs, body=None):
    data = json.dumps(body).encode() if body is not None else None
    req = urllib.request.Request(url, data=data, headers=hdrs,
                                 method="POST" if data else "GET")
    try:
        return urllib.request.urlopen(req, timeout=TIMEOUT)
    except urllib.error.HTTPError as e:
        raise ProviderError(http_error_text(e))
    except urllib.error.URLError as e:
        reason = getattr(e, "reason", e)
        if "localhost:11434" in url or "127.0.0.1:11434" in url:
            fail(f"Ollama is not running ({reason}). Start it: systemctl enable --now ollama")
        fail(f"cannot reach {url}: {reason}")
    except TimeoutError:
        fail(f"timed out waiting for {url}")


def http_error_text(e):
    try:
        raw = e.read().decode("utf-8", "replace")
        j = json.loads(raw)
        err = j.get("error", j)
        msg = err.get("message") if isinstance(err, dict) else err
        msg = msg or raw
    except Exception:
        msg = e.reason
    if e.code == 401:
        return f"the API key was refused (401): {msg}"
    if e.code == 404:
        return f"not found (404), check the model name: {msg}"
    if e.code == 429:
        return f"rate limited or out of credit (429): {msg}"
    return f"HTTP {e.code}: {msg}"


def sse_events(resp):
    """Yields the parsed JSON of each `data:` line of a server-sent event stream."""
    for raw in resp:
        line = raw.decode("utf-8", "replace").strip()
        if not line.startswith("data:"):
            continue
        payload = line[5:].strip()
        if payload == "[DONE]":
            return
        try:
            yield json.loads(payload)
        except json.JSONDecodeError:
            continue


# --- images -----------------------------------------------------------------

MAX_SIDE = 1568          # longest side sent to the model, in pixels
MAX_IMAGE_TURNS = 3      # only the last few messages with pictures keep them
_MIME = {"png": "image/png", "jpg": "image/jpeg", "jpeg": "image/jpeg",
         "webp": "image/webp", "gif": "image/gif"}


def load_image(path):
    """Returns (mime, base64) of a picture, shrunk to MAX_SIDE when needed."""
    path = os.path.expanduser(path)
    if not os.path.isfile(path):
        fail(f"picture not found: {path}")
    if shutil.which("magick"):
        # [0] = first frame (gifs); -resize ...> only ever shrinks; JPEG keeps it small
        out = subprocess.run(
            ["magick", path + "[0]", "-auto-orient", "-resize", f"{MAX_SIDE}x{MAX_SIDE}>",
             "-background", "white", "-alpha", "remove", "-quality", "88", "jpeg:-"],
            capture_output=True, timeout=30)
        if out.returncode == 0 and out.stdout:
            return "image/jpeg", base64.b64encode(out.stdout).decode()
    ext = path.rsplit(".", 1)[-1].lower()
    if ext not in _MIME:
        fail(f"cannot read this kind of picture: {os.path.basename(path)}")
    with open(path, "rb") as f:
        data = f.read()
    if len(data) > 5 * 1024 * 1024:
        fail(f"picture too large (over 5 MB): {os.path.basename(path)}")
    return _MIME[ext], base64.b64encode(data).decode()


# --- chat -------------------------------------------------------------------

def clean_messages(msgs):
    """[{role, content, images: [(mime, b64)]}], pictures loaded only where kept."""
    out = []
    for m in msgs or []:
        role = m.get("role")
        text = str(m.get("content", ""))
        paths = [p for p in (m.get("images") or []) if p] if role == "user" else []
        if role in ("user", "assistant") and (text or paths):
            out.append({"role": role, "content": text, "paths": paths})
    with_pics = [i for i, m in enumerate(out) if m["paths"]]
    keep = set(with_pics[-MAX_IMAGE_TURNS:])
    for i, m in enumerate(out):
        m["images"] = [load_image(p) for p in m.pop("paths")] if i in keep else []
        if not m["content"] and m["images"]:
            m["content"] = "(picture)"
    # Talk mode: the user's own voice (a WAV) on the newest message. gemma4 hears
    # it directly (first word in ~0.3 s, no transcription step); Ollama takes it
    # in "images" and tells audio from pictures by itself.
    last = (msgs or [])[-1] if msgs else {}
    audio = last.get("audio") if isinstance(last, dict) and last.get("role") == "user" else None
    if audio and out and out[-1]["role"] == "user":
        try:
            with open(os.path.expanduser(audio), "rb") as f:
                out[-1]["images"] = out[-1]["images"] + [("audio/wav", base64.b64encode(f.read()).decode())]
            out[-1]["audio"] = True
        except OSError:
            pass
    return [m for m in out if m["content"]]


def to_ollama(m):
    msg = {"role": m["role"], "content": m["content"]}
    if m["images"]:
        msg["images"] = [b64 for _, b64 in m["images"]]
    return msg


def to_openai(m):
    if m.get("audio"):                       # only Ollama hears audio: send the words
        m = dict(m, images=[i for i in m["images"] if not i[0].startswith("audio/")])
    if not m["images"]:
        return {"role": m["role"], "content": m["content"]}
    parts = [{"type": "image_url", "image_url": {"url": f"data:{mime};base64,{b64}"}}
             for mime, b64 in m["images"]]
    parts.append({"type": "text", "text": m["content"]})
    return {"role": m["role"], "content": parts}


def to_anthropic(m):
    if m.get("audio"):
        m = dict(m, images=[i for i in m["images"] if not i[0].startswith("audio/")])
    if not m["images"]:
        return {"role": m["role"], "content": m["content"]}
    parts = [{"type": "image", "source": {"type": "base64", "media_type": mime, "data": b64}}
             for mime, b64 in m["images"]]
    parts.append({"type": "text", "text": m["content"]})
    return {"role": m["role"], "content": parts}


# One "turn" = one request to the provider. It streams text deltas to the UI
# and returns (text, calls, assistant_message) where calls is
# [{"id", "name", "args"}] and assistant_message is in the provider's own
# format, ready to append to its history.

def ollama_options():
    """contextSize / keepLoadedMin from Settings (config.json), with defaults."""
    cfg = {}
    try:
        base = os.environ.get("XDG_CONFIG_HOME") or os.path.expanduser("~/.config")
        with open(os.path.join(base, "sunbird", "config.json")) as f:
            cfg = json.load(f).get("assistant") or {}
    except (OSError, ValueError):
        pass
    ctx = int(cfg.get("contextSize") or 24576)
    keep = int(cfg.get("keepLoadedMin", 30) or 0)
    # keepLoadedMin 0 = unload after the answer: stay loaded while this request
    # works through its tool steps (else every step reloads), then unload_model().
    return {"num_ctx": max(4096, min(ctx, 131072))}, f"{keep}m" if keep > 0 else "5m"


def unload_model(req):
    """Frees the graphics card and memory right after the answer when
    Settings say "Keep the model loaded: Off" (keepLoadedMin 0)."""
    try:
        base = os.environ.get("XDG_CONFIG_HOME") or os.path.expanduser("~/.config")
        with open(os.path.join(base, "sunbird", "config.json")) as f:
            keep = int((json.load(f).get("assistant") or {}).get("keepLoadedMin", 30) or 0)
    except (OSError, ValueError):
        return
    if keep > 0 or req.get("voice") or req.get("provider", "ollama") != "ollama" or not req.get("model"):
        return                       # talk mode keeps it loaded (6 s to load each time)
    try:
        body = json.dumps({"model": req["model"], "keep_alive": 0}).encode()
        urllib.request.urlopen(urllib.request.Request(
            base_url("ollama", req.get("baseUrl")) + "/api/generate", data=body,
            headers={"Content-Type": "application/json"}, method="POST"), timeout=10).read()
    except Exception:
        pass


def turn_ollama(req, url, msgs, tools):
    options, keep = ollama_options()
    if req.get("voice"):
        keep = "10m"                 # talk mode: stays loaded between sentences
    body = {"model": req["model"], "messages": msgs, "stream": True,
            "options": options, "keep_alive": keep}
    if req.get("voice"):
        # Talk mode: no hidden thinking. gemma4 thinks by default; measured
        # 2026-12-03 a one-sentence answer took 12.2 s with it, 1.0 s without.
        body["think"] = False
    if tools:
        body["tools"] = [{"type": "function", "function": {"name": n, "description": d, "parameters": s}}
                         for n, d, s in tools]
    resp = open_url(url + "/api/chat", headers("ollama", ""), body)
    text, calls, stats = "", [], {}
    for raw in resp:
        line = raw.decode("utf-8", "replace").strip()
        if not line:
            continue
        try:
            j = json.loads(line)
        except json.JSONDecodeError:
            continue
        if j.get("error"):
            raise ProviderError(j["error"])
        msg = j.get("message") or {}
        if msg.get("content"):
            text += msg["content"]
            emit({"t": "delta", "text": msg["content"]})
        for tc in msg.get("tool_calls") or []:
            fn = tc.get("function") or {}
            args = fn.get("arguments") or {}
            if isinstance(args, str):
                try:
                    args = json.loads(args)
                except json.JSONDecodeError:
                    args = {}
            calls.append({"id": tc.get("id") or f"call{len(calls)}", "name": fn.get("name", ""), "args": args})
        if j.get("done"):
            stats["tokens"] = j.get("eval_count", 0)
            break
    amsg = {"role": "assistant", "content": text}
    if calls:
        amsg["tool_calls"] = [{"function": {"name": c["name"], "arguments": c["args"]}} for c in calls]
    return text, calls, amsg, stats


def turn_openai(req, url, key, msgs, tools):
    body = {"model": req["model"], "messages": msgs, "stream": True,
            "stream_options": {"include_usage": True}}
    if tools:
        body["tools"] = [{"type": "function", "function": {"name": n, "description": d, "parameters": s}}
                         for n, d, s in tools]
    resp = open_url(url + "/chat/completions", headers("openai", key), body)
    text, parts, stats = "", {}, {}
    for ev in sse_events(resp):
        if ev.get("error"):
            err = ev["error"]
            raise ProviderError(err.get("message", str(err)) if isinstance(err, dict) else str(err))
        for ch in ev.get("choices") or []:
            d = ch.get("delta") or {}
            if d.get("content"):
                text += d["content"]
                emit({"t": "delta", "text": d["content"]})
            for tc in d.get("tool_calls") or []:
                p = parts.setdefault(tc.get("index", 0), {"id": "", "name": "", "args": ""})
                p["id"] = tc.get("id") or p["id"]
                fn = tc.get("function") or {}
                p["name"] += fn.get("name") or ""
                p["args"] += fn.get("arguments") or ""
        usage = ev.get("usage") or {}
        if usage.get("completion_tokens"):
            stats["tokens"] = usage["completion_tokens"]
    calls = []
    for i in sorted(parts):
        p = parts[i]
        try:
            args = json.loads(p["args"] or "{}")
        except json.JSONDecodeError:
            args = None  # reported back to the model as an error
        calls.append({"id": p["id"] or f"call{i}", "name": p["name"], "args": args, "raw": p["args"]})
    amsg = {"role": "assistant", "content": text or None}
    if calls:
        amsg["tool_calls"] = [{"id": c["id"], "type": "function",
                               "function": {"name": c["name"], "arguments": c["raw"] or "{}"}} for c in calls]
    return text, calls, amsg, stats


def turn_anthropic(req, url, key, msgs, tools):
    body = {
        "model": req["model"],
        "max_tokens": int(req.get("maxTokens") or 16000),
        "messages": msgs,
        "stream": True,
    }
    if req.get("system"):
        body["system"] = req["system"]
    if tools:
        body["tools"] = [{"name": n, "description": d, "input_schema": s} for n, d, s in tools]
    resp = open_url(url + "/v1/messages", headers("anthropic", key), body)
    blocks, stop, stats = {}, "", {}
    for ev in sse_events(resp):
        kind = ev.get("type")
        if kind == "content_block_start":
            b = dict(ev.get("content_block") or {})
            if b.get("type") == "tool_use":
                b["_json"] = ""
            blocks[ev.get("index", len(blocks))] = b
        elif kind == "content_block_delta":
            b = blocks.setdefault(ev.get("index", 0), {"type": "text", "text": ""})
            d = ev.get("delta") or {}
            dt = d.get("type")
            if dt == "text_delta":
                b["text"] = b.get("text", "") + d.get("text", "")
                emit({"t": "delta", "text": d.get("text", "")})
            elif dt == "thinking_delta":
                b["thinking"] = b.get("thinking", "") + d.get("thinking", "")
            elif dt == "signature_delta":
                b["signature"] = b.get("signature", "") + d.get("signature", "")
            elif dt == "input_json_delta":
                b["_json"] = b.get("_json", "") + d.get("partial_json", "")
        elif kind == "message_delta":
            stop = (ev.get("delta") or {}).get("stop_reason") or stop
            stats["tokens"] = (ev.get("usage") or {}).get("output_tokens", 0)
        elif kind == "error":
            raise ProviderError((ev.get("error") or {}).get("message", "stream error"))
        elif kind == "message_stop":
            break
    if stop == "refusal":
        raise ProviderError("the model declined this request")
    content, calls, text = [], [], ""
    for i in sorted(blocks):
        b = blocks[i]
        t = b.get("type")
        if t == "text":
            text += b.get("text", "")
            if b.get("text"):
                content.append({"type": "text", "text": b["text"]})
        elif t == "thinking":  # passed back unchanged, as the API requires
            content.append({"type": "thinking", "thinking": b.get("thinking", ""),
                            "signature": b.get("signature", "")})
        elif t == "redacted_thinking":
            content.append({"type": "redacted_thinking", "data": b.get("data", "")})
        elif t == "tool_use":
            raw = b.get("_json", "")
            try:
                args = json.loads(raw) if raw else (b.get("input") or {})
            except json.JSONDecodeError:
                args = None
            calls.append({"id": b.get("id"), "name": b.get("name", ""), "args": args})
            content.append({"type": "tool_use", "id": b.get("id"), "name": b.get("name", ""),
                            "input": args if isinstance(args, dict) else {}})
    return text, calls, {"role": "assistant", "content": content}, stats


class ProviderError(Exception):
    pass


APPROVAL_TIMEOUT = 300   # seconds; no answer = "no" (fail closed)


def ask_user(call_id, title, detail, tool=""):
    """Asks the UI to approve a tool call; waits for {"id", "ok"} on stdin.
    No answer within APPROVAL_TIMEOUT counts as "no"."""
    emit({"t": "confirm", "tool": tool, "id": call_id, "title": title, "detail": detail})
    deadline = time.monotonic() + APPROVAL_TIMEOUT
    while True:
        left = deadline - time.monotonic()
        if left <= 0 or not select.select([sys.stdin], [], [], left)[0]:
            return None       # timed out
        line = sys.stdin.readline()
        if not line:          # UI went away (stopped): treat as no
            sys.exit(0)
        try:
            ans = json.loads(line)
        except json.JSONDecodeError:
            continue
        if str(ans.get("id")) == str(call_id):
            return bool(ans.get("ok"))


# --- team: Blue Line hands a task to the model best at it ----------------------

TEAM_TOOL = "ask_teammate"
# Guesses for a model's strengths from its name (the user can change them in
# Settings > Blue Line > Team). First match wins.
STRENGTH_GUESSES = [
    (r"claude", "careful reasoning, coding, long writing, reviewing work"),
    (r"gpt-5|gpt-4|\bo[134]\b|o[134]-", "reasoning, coding, general knowledge"),
    (r"gemini", "long documents, research, many languages"),
    (r"coder|codestral|devstral|starcoder|codegemma|codellama", "programming and code"),
    (r"deepseek-r1|qwq|reason|think|phi4-reasoning", "step-by-step reasoning, maths, logic"),
    (r"deepseek", "coding, reasoning"),
    (r"gemma", "everyday questions, pictures, Arabic, quick answers"),
    (r"qwen", "coding, maths, many languages"),
    (r"llama|mistral|mixtral|phi", "general questions, writing"),
]


def guess_strengths(model):
    m = (model or "").lower()
    for pat, s in STRENGTH_GUESSES:
        if re.search(pat, m):
            return s
    return "general questions"


def team_members():
    """Settings > Blue Line > Team: [{provider, model, strengths}] (not the chat model itself)."""
    try:
        base = os.environ.get("XDG_CONFIG_HOME") or os.path.expanduser("~/.config")
        with open(os.path.join(base, "sunbird", "config.json")) as f:
            a = json.load(f).get("assistant") or {}
    except (OSError, ValueError):
        return [], {}
    out = []
    for m in a.get("team") or []:
        if isinstance(m, dict) and m.get("model") and m.get("provider") in ("ollama", "openai", "anthropic", "claude"):
            out.append({"provider": m["provider"], "model": str(m["model"]),
                        "strengths": str(m.get("strengths") or guess_strengths(m["model"])),
                        "use": [u for u in (m.get("use") or []) if isinstance(u, str)]})
    return out, a


def team_tool(members, chat_model):
    members = [m for m in members if m["model"] != chat_model]
    if not members:
        return None
    lines = "; ".join(f"{m['model']}: {m['strengths']}" for m in members)
    desc = ("Hand a task to a teammate model that is better at it, then use its answer in your reply. "
            f"Teammates and what they are best at: {lines}. Use it when a teammate is clearly stronger for "
            "this task (for example code to a coding model); answer simple things yourself.")
    schema = {"type": "object", "properties": {
        "member": {"type": "string", "enum": [m["model"] for m in members], "description": "which teammate"},
        "task": {"type": "string", "description": "the full task, with all the details and context they need"}},
        "required": ["member", "task"]}
    return (TEAM_TOOL, desc, schema)


def ask_teammate(args, chat_req):
    """Runs one task on a teammate model (no tools, its words stay hidden)."""
    global MUTE_DELTAS
    members, cfg = team_members()
    m = next((x for x in members if x["model"] == args.get("member")), None)
    if not m:
        return False, f"no teammate called '{args.get('member')}'"
    task = str(args.get("task") or "").strip()
    if not task:
        return False, "no task given"
    prov = m["provider"]
    url = base_url(prov, cfg.get("ollamaUrl") if prov == "ollama" else cfg.get("openaiUrl") if prov == "openai" else "")
    key = read_key(prov)
    if prov in ("anthropic",) and not key:
        return False, "no API key saved for this teammate's provider"
    sub = {"model": m["model"], "provider": prov}
    system = ("You are helping Blue Line, the user's desktop assistant, with one task. Do it fully and "
              "return only the result (no greetings). Use the user's language if the task shows it.")
    MUTE_DELTAS = True
    try:
        if prov == "claude":
            import assistant_claude as C
            said = []

            def collect(ev):
                if ev.get("t") == "delta":
                    said.append(ev["text"])

            def stop(msg):
                raise ProviderError(msg)
            C.chat({"model": m["model"], "messages": [{"role": "user", "content": task}]}, system, [],
                   lambda calls: [], collect, stop)
            text = "".join(said)
        elif prov == "anthropic":
            sub["system"] = system
            text, _, _, _ = turn_anthropic(sub, url, key, [{"role": "user", "content": task}], [])
        else:
            msgs = [{"role": "system", "content": system}, {"role": "user", "content": task}]
            if prov == "ollama":
                text, _, _, _ = turn_ollama(sub, url, msgs, [])
            else:
                text, _, _, _ = turn_openai(sub, url, key, msgs, [])
    except ProviderError as e:
        return False, f"{m['model']} could not answer: {e}"
    finally:
        MUTE_DELTAS = False
    return True, (text or "").strip() or "(empty answer)"


def run_calls(calls, local):
    """Runs the tool calls (asking first where needed).
    Returns [(call, ok, text, picture_paths)]."""
    import assistant_tools as T
    results = []
    for c in calls:
        name, args = c["name"], c["args"]
        if name == TEAM_TOOL and isinstance(args, dict):
            title, detail = f"Ask {args.get('member', 'a teammate')}", str(args.get("task", ""))[:120]
            BOX and BOX.tool_call(c)
            emit({"t": "tool", "tool": name, "id": c["id"], "title": title, "detail": detail, "state": "running"})
            ok, out = ask_teammate(args, None)
            emit({"t": "tool", "tool": name, "id": c["id"], "title": title, "detail": detail,
                  "state": "done" if ok else "error", "output": out[:1500]})
            BOX and BOX.tool_result(c, "done" if ok else "error", out)
            results.append((c, ok, out, []))
            continue
        title, detail = T.describe(name, args if isinstance(args, dict) else {})
        if BOX:
            BOX.tool_call(c)
        if name not in T.TOOLS or (ALLOWED is not None and name not in ALLOWED):
            results.append((c, False, f"unknown tool '{name}'", []))
            BOX and BOX.tool_result(c, "error", "unknown tool")
            continue
        if not isinstance(args, dict):
            results.append((c, False, "the tool arguments were not valid JSON; try again", []))
            continue
        why = T.check(name, args)
        if why:   # hard limit: refused without asking (assistant_tools/_guard.py)
            from assistant_tools._guard import REFUSAL
            emit({"t": "tool", "tool": name, "id": c["id"], "title": title, "detail": detail, "state": "denied",
                  "output": f"Blocked for safety: this {why}. Sunbird's assistant never runs it."})
            results.append((c, False, REFUSAL.format(why=why), []))
            BOX and BOX.tool_result(c, "blocked", why)
            continue
        if JOB is not None and (name == "start_job" or T.needs_approval(name, local, args)):
            results.append((c, False, "A background job cannot ask the user, so this was not done. Do not retry; "
                                      "in your result, say what the user should do or approve.", []))
            continue
        emit({"t": "tool", "tool": name, "id": c["id"], "title": title, "detail": detail, "state": "pending"})
        answer = ask_user(c["id"], title, detail, name) if T.needs_approval(name, local, args) else True
        if not answer:
            timed_out = answer is None
            emit({"t": "tool", "tool": name, "id": c["id"], "title": title, "detail": detail, "state": "denied",
                  **({"output": "No answer in 5 minutes, so it was not done."} if timed_out else {})})
            results.append((c, False, ("The user did not answer in time, so this was not done. "
                                       "Do not retry; ask them if they still want it."
                                       if timed_out else
                                       "The user declined this action. Do not try it again; "
                                       "ask what they would like instead."), []))
            BOX and BOX.tool_result(c, "timeout" if timed_out else "denied")
            continue
        emit({"t": "tool", "tool": name, "id": c["id"], "title": title, "detail": detail, "state": "running"})
        ok, out, pics = T.run(name, args)
        for e in T.take_events():          # a drawing for the on-screen character
            emit({"t": "companion", "e": e})
        ev = {"t": "tool", "tool": name, "id": c["id"], "title": title, "detail": detail,
              "state": "done" if ok else "error", "output": out[:1500]}
        if pics:
            ev["images"] = pics
        emit(ev)
        BOX and BOX.tool_result(c, "done" if ok else "error", out, len(pics))
        results.append((c, ok, out, pics))
    return results


def add_results(provider, msgs, results):
    """Appends tool results to the provider's history. Pictures a tool
    returned go inside the tool result (Claude) or in a user message right
    after the results (Ollama, OpenAI-compatible: their tool messages are text)."""
    pics = [load_image(p) for _, _, _, paths in results for p in paths]
    if provider == "anthropic":
        blocks = []
        for c, ok, out, paths in results:
            content = out
            if paths:
                content = [{"type": "text", "text": out}] + [
                    {"type": "image", "source": {"type": "base64", "media_type": m, "data": d}}
                    for m, d in (load_image(p) for p in paths)]
            blocks.append({"type": "tool_result", "tool_use_id": c["id"], "content": content,
                           "is_error": not ok})
        msgs.append({"role": "user", "content": blocks})
        return
    for c, ok, out, _ in results:
        if provider == "openai":
            msgs.append({"role": "tool", "tool_call_id": c["id"], "content": out})
        else:
            msgs.append({"role": "tool", "tool_name": c["name"], "content": out})
    if pics:
        note = "(The pictures returned by the tool calls above.)"
        if provider == "openai":
            msgs.append(to_openai({"role": "user", "content": note, "images": pics}))
        else:
            msgs.append(to_ollama({"role": "user", "content": note, "images": pics}))


MAX_ROUNDS = 20


VOICE_TOOLS = {"open_app", "volume", "brightness", "media", "wifi", "bluetooth", "do_not_disturb",
               "night_light", "set_reminder", "list_reminders", "cancel_reminder", "system_status",
               "web_search", "memory", "play_media", "schedule_task", "list_tasks", "cancel_task"}


def chat():
    global BOX
    line = sys.stdin.readline()
    try:
        req = json.loads(line)
    except json.JSONDecodeError:
        fail("bad request (expected one line of JSON on stdin)")
    # Record this request (written at exit: done, error, or stopped by the UI).
    from assistant_blackbox import BlackBox
    BOX = BlackBox(req)
    atexit.register(BOX.close)
    atexit.register(unload_model, req)          # only acts when keepLoadedMin is 0
    signal.signal(signal.SIGTERM, lambda *_: sys.exit(0))   # Stop -> still recorded

    # "/learn": review the black box and save lessons (assistant_learn.py).
    import assistant_learn as L
    msgs_in = req.get("messages") or []
    last_user = next((m.get("content", "") for m in reversed(msgs_in) if m.get("role") == "user"), "")
    learning, reviewed_until = L.is_learn(last_user), ""
    if learning:
        review, info = L.build_review(req)
        if review is None:
            emit({"t": "delta", "text": info})
            emit({"t": "done", "model": req.get("model", ""), "tokens": 0})
            return
        req, reviewed_until = review, info
    # Who answers, in order: the teammate this kind of job goes to (routing,
    # assistant_route.py), the chat model, then the backups (assistant.backup).
    # The next one is tried only when one fails before anything reached the user.
    members, cfg = team_members()
    cands = []
    if not learning and not req.get("voice") and req.get("tools"):
        import assistant_route as RT
        m, kind = RT.pick(last_user, members, req.get("model"))
        if m:
            cands.append((_as(req, m, cfg), f"{dict(RT.KINDS)[kind]}: answering with {m['model']}"))
    cands.append((req, ""))
    for b in (cfg.get("backup") or [])[:2]:
        if isinstance(b, dict) and b.get("model") and b.get("model") != req.get("model"):
            cands.append((_as(req, b, cfg), ""))
    for i, (cand, note) in enumerate(cands):
        if note:
            emit({"t": "notice", "msg": note})
        try:
            return answer(dict(cand), learning, reviewed_until, last_user, msgs_in, L)
        except Fallback as e:
            if SENT or i == len(cands) - 1:
                fail(str(e))
            emit({"t": "notice", "msg": f"{cand.get('model')} could not answer ({str(e)[:80]}); "
                                        f"trying {cands[i + 1][0].get('model')}"})


def _as(req, m, cfg):
    """req, answered by model m ({provider, model}) instead."""
    p = m.get("provider", "ollama")
    return dict(req, provider=p, model=m["model"],
                baseUrl=cfg.get("ollamaUrl") if p == "ollama" else cfg.get("openaiUrl") if p == "openai" else "")


def answer(req, learning, reviewed_until, last_user, msgs_in, L):
    """One model answers the request (raises Fallback when it cannot)."""
    global ALLOWED
    provider = req.get("provider", "ollama")
    if provider not in ("ollama", "openai", "anthropic", "claude"):
        raise Fallback(f"unknown provider '{provider}'")
    if not req.get("model"):
        fail("no model chosen")
    url = base_url(provider, req.get("baseUrl"))
    key = read_key(provider)
    if provider == "anthropic" and not key:
        raise Fallback("no API key saved for Claude")
    if provider == "openai" and not key and "api.openai.com" in url:
        raise Fallback("no API key saved for OpenAI")

    # The model has no clock: tell it the local date and time (needed for
    # reminders, "how many days until...", "today"). Goes at the END of the
    # system prompt so the stable part stays the same between requests.
    now = time.strftime("%A %Y-%m-%d %H:%M %Z (UTC%z)")
    import assistant_lite as L2
    lite = (bool(req.get("tools")) and not learning and not req.get("voice") and provider != "claude"
            and L2.is_lite(req, url))
    if lite:
        emit({"t": "mode", "lite": True})
    tools = []
    if req.get("tools"):
        import assistant_tools as T
        tools = T.schemas()
        if not req.get("companion"):       # drawing needs the on-screen character
            tools = [t for t in tools if not T.TOOLS.get(t[0], {}).get("companion_only")]
        if learning:        # a review only gets the notes tools (small context, safer)
            ALLOWED = L.REVIEW_TOOLS
            tools = [t for t in tools if t[0] in ALLOWED]
        elif req.get("voice"):
            # Talk mode: only what fits a spoken request. gemma re-reads the whole
            # prompt every turn (~0.6 ms a word): all tools = ~5,000 words = 3 s.
            ALLOWED = VOICE_TOOLS
            tools = [t for t in tools if t[0] in ALLOWED]
            req["system"] = (req.get("system") or "") + "\n\n" + T.GUIDE
        elif lite:
            # Light mode (assistant_lite.py): only the tools this request needs
            recent = " ".join(str(m.get("content", "")) for m in msgs_in[-4:] if m.get("role") == "user")
            ALLOWED = L2.pick(recent, set(T.TOOLS))
            tools = [t for t in tools if t[0] in ALLOWED]
            req["system"] = (req.get("system") or "") + "\n\n" + T.guide_for(ALLOWED) + " " + L2.system_note()
            mt = L2.more_tools_schema(ALLOWED)
            if mt:
                tools = tools + [mt]
            tt = team_tool(team_members()[0], req.get("model"))
            if tt:
                tools = tools + [tt]
        else:
            req["system"] = (req.get("system") or "") + "\n\n" + T.GUIDE
            tt = team_tool(team_members()[0], req.get("model"))
            if tt:
                tools = tools + [tt]
            lessons = L.lessons_for(last_user)
            if lessons:
                req["system"] += "\n\n" + lessons
    req["system"] = (req.get("system") or "") + f"\n\nNow (local time): {now}."

    if provider == "claude":
        # The Claude subscription: Claude Code runs the whole tool loop
        import assistant_claude as C
        n = C.chat(req, req["system"], tools, lambda calls: run_calls(calls, False), emit, _fallback)
        if learning and reviewed_until:
            L.mark_reviewed(reviewed_until)
        emit({"t": "done", "model": req["model"], "tokens": n})
        return
    # Long chats: older messages are folded into a short summary (cached), the
    # newest ones are sent as they are
    summary, recent = fold_history(req, url, key, req.get("messages") or [], L2.HISTORY if lite else KEEP_MESSAGES)
    if summary:
        req["system"] += "\n\nSummary of the earlier part of this chat (older messages are not shown):\n" + summary
    base = clean_messages(recent)
    if req.get("voice") and tools and base and base[-1]["role"] == "user":
        # Talk mode: small models copy their own history; after one answer that
        # only *said* "opening it", it kept saying that without calling a tool.
        # A reminder at the very end (not shown in the chat) fixes it.
        last = base[-1]["content"]
        lang = "Arabic" if re.search(r"[\u0600-\u06FF]", last) else "English"
        base[-1] = dict(base[-1], content=last + "\n\n[Voice reply in " + lang + ". If this needs an action "
                        "(open, play, set, search, find, look up), call the tool for it in THIS reply - never say "
                        "you will do it or did it without the tool call. If it is a question you can answer from "
                        "what you know (facts, places, maths, advice), answer directly with no tool; search only "
                        "for news, live or recent facts, or when they ask you to find something.]")
    if provider == "anthropic":
        msgs = [to_anthropic(m) for m in base]
    else:
        conv = to_ollama if provider == "ollama" else to_openai
        msgs = [conv(m) for m in base]
        if req.get("system"):
            msgs.insert(0, {"role": "system", "content": req["system"]})

    tokens = 0
    rounds = L2.ROUNDS if lite else MAX_ROUNDS
    for _ in range(rounds):
        try:
            if provider == "ollama":
                text, calls, amsg, stats = turn_ollama(req, url, msgs, tools)
            elif provider == "openai":
                text, calls, amsg, stats = turn_openai(req, url, key, msgs, tools)
            else:
                text, calls, amsg, stats = turn_anthropic(req, url, key, msgs, tools)
        except ProviderError as e:
            # A model without tool support: answer without tools instead.
            if tools and "tool" in str(e).lower() and "support" in str(e).lower():
                tools = []
                emit({"t": "notice", "msg": "This model cannot use tools; answering without them."})
                continue
            raise Fallback(str(e))
        tokens += stats.get("tokens", 0)
        if not calls:
            if learning and reviewed_until:
                L.mark_reviewed(reviewed_until)     # these records are done
            emit({"t": "done", "model": req["model"], "tokens": tokens})
            return
        msgs.append(amsg)
        if lite:
            calls, extra = more_tools_calls(calls, tools)
        else:
            extra = []
        add_results(provider, msgs, extra + run_calls(calls, provider == "ollama"))
        emit({"t": "step"})   # a new assistant text part starts after the tools
    emit({"t": "done", "model": req["model"], "tokens": tokens,
          "note": f"stopped after {rounds} tool rounds"})


def run_job(jid):
    """assistant.py job ID: runs one background job (assistant_tools/jobs.py) and
    saves its result; a notification says when it is done."""
    global JOB
    from assistant_tools import jobs as J
    import assistant_learn as L
    path = os.path.join(J.STATE, jid + ".json")
    with open(path) as f:
        job = json.load(f)
    members, cfg = team_members()
    name, kind, role = J.ROLES.get(job.get("role"), J.ROLES["scout"])
    m = next((x for x in members if kind and kind in x.get("use", [])), None)
    prov = (m or {}).get("provider") or cfg.get("provider") or "ollama"
    model = (m or {}).get("model") or cfg.get({"ollama": "ollamaModel", "openai": "openaiModel",
                                              "anthropic": "anthropicModel", "claude": "claudeModel"}.get(prov, ""))
    req = {"provider": prov, "model": model, "tools": True,
           "baseUrl": cfg.get("ollamaUrl") if prov == "ollama" else cfg.get("openaiUrl") if prov == "openai" else "",
           "system": role + " You work in the background for the user of the Sunbird desktop (assistant: Blue "
                            "Line). Nobody can answer questions while you work: make sensible choices and say what "
                            "you assumed. End with the finished result, written for the user, in the language of "
                            "the task.",
           "messages": [{"role": "user", "content": job["task"]}]}
    JOB = {"parts": [""], "error": ""}
    try:
        answer(req, False, "", job["task"], req["messages"], L)
    except (Fallback, SystemExit) as e:
        JOB["error"] = JOB["error"] or str(e) or "stopped"
    except Exception as e:
        JOB["error"] = f"{type(e).__name__}: {e}"
    text = next((p.strip() for p in reversed(JOB["parts"]) if p.strip()), "")
    job.update(status="done" if text and not JOB["error"] else "error", finished=int(time.time()),
               result=text, error=JOB["error"], model=model)
    with open(path, "w") as f:
        json.dump(job, f)
    subprocess.run(["notify-send", "-a", "Blue Line",
                    f"{name} finished" if job["status"] == "done" else f"{name} could not finish",
                    (text or JOB["error"])[:200] + "\n\nAsk Blue Line for the result."], timeout=10)


KEEP_MESSAGES = 30       # newest messages always sent as they are (light mode: 12)
FOLD_CHUNK = 20          # older messages are summarised this many at a time (cached)
FOLD_DIR = os.path.join(os.environ.get("XDG_CACHE_HOME") or os.path.expanduser("~/.cache"),
                        "sunbird", "assistant", "folds")


def fold_history(req, url, key, messages, keep):
    """(summary or "", the messages to send). Only whole chunks of FOLD_CHUNK are
    folded, each summary built on the one before, so a long chat costs one short
    summary call every FOLD_CHUNK messages, not every time."""
    import hashlib
    msgs = [m for m in messages if m.get("role") in ("user", "assistant") and (m.get("content") or m.get("images"))]
    n = max(0, (len(msgs) - keep) // FOLD_CHUNK * FOLD_CHUNK)
    if not n:
        return "", msgs
    summary = ""
    for start in range(0, n, FOLD_CHUNK):
        chunk = msgs[start:start + FOLD_CHUNK]
        text = "\n\n".join(f"{'User' if m['role'] == 'user' else 'Assistant'}: {str(m.get('content') or '')[:3000]}"
                            for m in chunk)
        h = hashlib.sha256((summary + "\0" + text).encode()).hexdigest()[:32]
        path = os.path.join(FOLD_DIR, h + ".txt")
        try:
            with open(path) as f:
                summary = f.read()
            continue
        except OSError:
            pass
        new = summarize(req, url, key, summary, text)
        if not new:                     # could not summarise: send more messages instead
            return summary, msgs[start:]
        summary = new
        os.makedirs(FOLD_DIR, exist_ok=True)
        with open(path, "w") as f:
            f.write(summary)
    return summary, msgs[n:]


def summarize(req, url, key, before, text):
    """One tool-less call on the chat's own model: the summary so far + the next messages."""
    global MUTE_DELTAS
    ask = ("Update the summary of a chat between a user and their desktop assistant. Keep what matters later: "
           "facts about the user, decisions, open tasks and promises, names, numbers, file paths, links. "
           "At most 200 words, plain sentences, in the chat's language. Reply with the summary only.\n\n"
           + (f"Summary so far:\n{before}\n\n" if before else "") + f"Next messages:\n{text}")
    provider = req.get("provider", "ollama")
    sub = {"model": req.get("model"), "provider": provider}
    emit({"t": "notice", "msg": "Summarising the older part of this chat…"})
    MUTE_DELTAS = True
    try:
        if provider == "anthropic":
            out, _, _, _ = turn_anthropic(sub, url, key, [{"role": "user", "content": ask}], [])
        elif provider == "openai":
            out, _, _, _ = turn_openai(sub, url, key, [{"role": "user", "content": ask}], [])
        else:
            out, _, _, _ = turn_ollama(sub, url, [{"role": "user", "content": ask}], [])
    except ProviderError:
        return ""
    finally:
        MUTE_DELTAS = False
        emit({"t": "notice", "msg": ""})
    return (out or "").strip()


def more_tools_calls(calls, tools):
    """Light mode: answers more_tools calls by adding that group's tools (to
    `tools` and ALLOWED, in place). Returns (the other calls, [results])."""
    global ALLOWED
    import assistant_lite as L2
    import assistant_tools as T
    rest, results = [], []
    for c in calls:
        if c["name"] != L2.MORE_TOOLS:
            rest.append(c)
            continue
        g = str((c["args"] or {}).get("group", "")) if isinstance(c["args"], dict) else ""
        if g not in L2.GROUPS:
            results.append((c, False, f"no group '{g}'; groups: {', '.join(L2.GROUPS)}", []))
            continue
        new = [n for n in L2.GROUPS[g][1] if n in T.TOOLS and n not in ALLOWED]
        ALLOWED |= set(new)
        have = {t[0] for t in tools}
        tools.extend(t for t in T.schemas() if t[0] in new and t[0] not in have)
        emit({"t": "tool", "tool": L2.MORE_TOOLS, "id": c["id"], "title": "More tools", "detail": g,
              "state": "done", "output": ", ".join(new) or "already there"})
        results.append((c, True, f"You now have: {', '.join(L2.GROUPS[g][1])}. Use them now.", []))
    return rest, results


# --- models -----------------------------------------------------------------

def models(provider, given_url):
    url = base_url(provider, given_url)
    key = read_key(provider)
    if provider == "claude":
        import assistant_claude as C
        emit({"t": "models", "list": C.MODELS})
        return
    if provider == "ollama":
        j = json.load(open_url(url + "/api/tags", headers("ollama", "")))
        names = [m.get("name") for m in j.get("models", [])]
    elif provider == "openai":
        j = json.load(open_url(url + "/models", headers("openai", key)))
        names = [m.get("id") for m in j.get("data", [])]
    elif provider == "anthropic":
        if not key:
            fail("no API key saved for Claude")
        j = json.load(open_url(url + "/v1/models?limit=100", headers("anthropic", key)))
        names = [m.get("id") for m in j.get("data", [])]
    else:
        fail(f"unknown provider '{provider}'")
    emit({"t": "models", "list": sorted(n for n in names if n)})


def team_models():
    """Every model the user already has: Ollama's (not embedding models) and the
    models of each provider whose key is saved. Nothing is downloaded."""
    try:
        base = os.environ.get("XDG_CONFIG_HOME") or os.path.expanduser("~/.config")
        with open(os.path.join(base, "sunbird", "config.json")) as f:
            a = json.load(f).get("assistant") or {}
    except (OSError, ValueError):
        a = {}
    items = []
    try:
        j = json.load(open_url(base_url("ollama", a.get("ollamaUrl")) + "/api/tags", headers("ollama", "")))
        for m in j.get("models", []):
            n = m.get("name") or ""
            if n and "embed" not in n:
                items.append({"provider": "ollama", "model": n, "label": f"{n} (this computer)"})
    except Exception:
        pass
    for prov, label in (("openai", "OpenAI-compatible"), ("anthropic", "Claude")):
        key = read_key(prov)
        if not key:
            continue
        try:
            url = base_url(prov, a.get("openaiUrl") if prov == "openai" else "")
            path = "/models" if prov == "openai" else "/v1/models?limit=100"
            j = json.load(open_url(url + path, headers(prov, key)))
            for m in j.get("data", []):
                n = m.get("id") or ""
                if n and not re.search(r"embed|whisper|tts|dall|image|audio|moderation|realtime", n):
                    items.append({"provider": prov, "model": n, "label": f"{n} ({label})"})
        except Exception:
            pass
    import assistant_claude as C
    if C.status().get("loggedIn"):
        for n in C.MODELS:
            items.append({"provider": "claude", "model": n, "label": f"{n} (Claude subscription)"})
    for it in items:
        it["strengths"] = guess_strengths("claude " + it["model"] if it["provider"] == "claude" else it["model"])
    emit({"t": "team_models", "items": items})


def info(provider, given_url, model):
    """Can MODEL read pictures? Ollama says so in /api/show; online models are
    assumed to (the provider answers with an error otherwise)."""
    if provider != "ollama":
        emit({"t": "info", "vision": provider != "claude"})    # the subscription mode cannot see pictures yet
        return
    url = base_url(provider, given_url)
    j = json.load(open_url(url + "/api/show", headers("ollama", ""), {"model": model}))
    emit({"t": "info", "vision": "vision" in (j.get("capabilities") or [])})


# Measured 2026-12-03 on the RTX 3050 6 GB with nothing else busy: gemma4
# answers at ~26-33 tokens/s from 24k up to 48k, and the card stays under the
# user's limit of 5.3 GB in total; 64k went over it. Auto stops at 48k.
CTX_STEPS = [131072, 98304, 81920, 65536, 49152, 40960, 32768, 24576, 16384, 8192]


def _free_vram_mb():
    """Free graphics memory in MB (NVIDIA via nvidia-smi), or None if unknown."""
    try:
        out = subprocess.run(["nvidia-smi", "--query-gpu=memory.free", "--format=csv,noheader,nounits"],
                             capture_output=True, text=True, timeout=10)
        return int(out.stdout.split()[0]) if out.returncode == 0 else None
    except (OSError, ValueError, IndexError, subprocess.TimeoutExpired):
        return None


def calibrate(model, reserve_mb=300, url=""):
    """Finds the biggest context (how much the model reads at once) that keeps
    MODEL fully on the graphics card with at least RESERVE_MB free, and saves
    it as assistant.contextSize. Run at setup and when the model changes."""
    url = base_url("ollama", url)
    best, tried = 0, []
    for n in [c for c in CTX_STEPS]:
        body = {"model": model, "prompt": "hi", "stream": False, "keep_alive": "1m",
                "options": {"num_ctx": n, "num_predict": 1}}
        try:
            json.load(open_url(url + "/api/generate", headers("ollama", ""), body))
            ps = json.load(open_url(url + "/api/ps", headers("ollama", "")))
        except ProviderError as e:
            tried.append({"ctx": n, "error": str(e)[:120]})
            continue
        m = next((x for x in ps.get("models", []) if x.get("name") == model or x.get("model") == model), {})
        on_gpu = m.get("size") and m.get("size_vram") == m.get("size")
        free = _free_vram_mb()
        ok = bool(on_gpu) and (free is None or free >= reserve_mb)
        tried.append({"ctx": n, "allOnGpu": bool(on_gpu), "freeMB": free, "ok": ok})
        if ok:
            best = n
            break
    if not best:
        best = 8192          # nothing fits fully: small, and Ollama spreads it over GPU + CPU
    _save_setting("contextSize", best)
    emit({"t": "calibrated", "model": model, "contextSize": best, "reserveMB": reserve_mb, "tried": tried})


def _save_setting(key, value):
    base = os.environ.get("XDG_CONFIG_HOME") or os.path.expanduser("~/.config")
    path = os.path.join(base, "sunbird", "config.json")
    try:
        with open(path) as f:
            cfg = json.load(f)
    except (OSError, ValueError):
        cfg = {}
    cfg.setdefault("assistant", {})[key] = value
    os.makedirs(os.path.dirname(path), exist_ok=True)
    with open(path + ".tmp", "w") as f:
        json.dump(cfg, f, indent=4, ensure_ascii=False)
    os.replace(path + ".tmp", path)


def main():
    args = sys.argv[1:]
    if not args:
        fail("usage: assistant.py chat | models PROVIDER [URL] | set-key|has-key|del-key PROVIDER")
    cmd = args[0]
    try:
        if cmd == "chat":
            chat()
        elif cmd == "team-models":
            team_models()
        elif cmd == "job" and len(args) == 2:          # a background job (assistant_tools/jobs.py)
            run_job(args[1])
        elif cmd == "claude-status":                  # Settings: is the Claude subscription signed in?
            import assistant_claude as C
            emit(dict(C.status(), t="claude"))
        elif cmd == "claude-accounts":                # Settings: every Claude subscription and the one in use
            import assistant_claude as C
            emit({"t": "claudeAccounts", "list": C.accounts(), "active": C.active_account()})
        elif cmd == "claude-remove":                  # Settings: sign an extra account out and forget it
            import assistant_claude as C
            C.remove_account(args[1] if len(args) > 1 else "")
            emit({"t": "done"})
        elif cmd == "claude-login":                   # opens a terminal where the user signs in
            import assistant_claude as C
            from assistant_tools.desktop import _terminal_cmd
            acc = args[1] if len(args) > 1 else None   # "new" = another subscription, in its own folder
            if acc == "new":
                acc = C.new_account()
            c = C.login_terminal_cmd(acc)
            if not c:
                fail("Claude is not installed")
            subprocess.Popen(_terminal_cmd(c), start_new_session=True,
                             stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
            emit({"t": "done"})
        elif cmd == "mcp-refresh":                    # Settings > Tool servers: fetch tool lists
            from assistant_tools import mcp
            for srv in mcp.servers():
                if len(args) < 2 or srv["name"] == args[1]:
                    emit(dict(mcp.refresh(srv), t="mcp"))
            emit({"t": "done"})
        elif cmd == "mcp-status":                     # what is saved, without starting servers
            from assistant_tools import mcp
            for srv in mcp.servers():
                tools = [t.get("name") for t in mcp.cached_tools(srv["name"])]
                emit({"t": "mcp", "name": srv["name"], "ok": bool(tools), "tools": tools,
                      "unchecked": not tools})
            emit({"t": "done"})
        elif cmd == "models" and len(args) >= 2:
            models(args[1], args[2] if len(args) > 2 else "")
        elif cmd == "load" and len(args) >= 2:        # start of talk mode: load it now
            try:
                options, _ = ollama_options()
                body = json.dumps({"model": args[1], "keep_alive": "10m", "options": options}).encode()
                urllib.request.urlopen(urllib.request.Request(
                    base_url("ollama", args[2] if len(args) > 2 else "") + "/api/generate", data=body,
                    headers={"Content-Type": "application/json"}, method="POST"), timeout=120).read()
            except Exception:
                pass
        elif cmd == "unload" and len(args) >= 2:      # end of talk mode (when Settings say Off)
            unload_model({"model": args[1], "provider": "ollama", "baseUrl": args[2] if len(args) > 2 else ""})
        elif cmd == "calibrate" and len(args) >= 2:
            calibrate(args[1], int(args[2]) if len(args) > 2 else 300)
        elif cmd == "info" and len(args) == 4:
            info(args[1], args[2], args[3])
        elif cmd == "set-key" and len(args) == 2:
            set_key(args[1])
        elif cmd == "has-key" and len(args) == 2:
            emit({"t": "key", "has": bool(read_key(args[1]))})
        elif cmd == "del-key" and len(args) == 2:
            try:
                os.remove(key_path(args[1]))
                if args[1] == "azure":
                    os.remove(os.path.join(key_dir(), "azure.region"))
            except FileNotFoundError:
                pass
            emit({"t": "key", "has": bool(read_key(args[1]))})
        else:
            fail(f"unknown command: {' '.join(args)}")
    except ProviderError as e:
        fail(str(e))
    except (BrokenPipeError, KeyboardInterrupt):
        sys.exit(0)
    except SystemExit:
        raise
    except Exception as e:  # never leave the shell without an answer
        fail(f"{type(e).__name__}: {e}")


if __name__ == "__main__":
    main()
