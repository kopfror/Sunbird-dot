#!/usr/bin/env python3
"""Blue Line's voice through VoiceStudio (github.com/debpalash/VoiceStudio), when the user has it.

VoiceStudio is a separate app the user installs (Sunbird starts it in the background, no window, when Blue Line
needs it: the AppImage with --voicestudio-background, found in ~/Applications/VoiceStudio) (its models have their own licences,
which the user accepts inside VoiceStudio: OmniVoice is for personal use only). It serves an OpenAI-style
speech API on this computer (http://127.0.0.1:3900, no key from this machine); this script turns Blue
Line's answers into speech there and streams the sound back as it is made.

Same messages as Sunbird's other voice (modules/assistant/Companion.qml):
serve: stdin, one JSON a line: {"cmd": "say", "id", "text", "lang"} {"cmd": "stop"} {"cmd": "end", "id"}
  {"cmd": "warm"} {"cmd": "park"} {"cmd": "unload"} {"cmd": "quit"}
stdout: {"t": "ready"} {"t": "loaded"} {"t": "pcm", "id", "pcm" (base64 s16le mono), "rate"} {"t": "end", "id"}
  {"t": "parked"} {"t": "error", "msg"}
voices: prints {"t": "voices", "list": [{"id", "name"}], "ok"} (the voices made in VoiceStudio)
Only the standard library: no install needed.
"""

import base64
import json
import os
import sys
import threading
import time
import urllib.error
import urllib.request

CFG = os.path.join(os.environ.get("XDG_CONFIG_HOME") or os.path.expanduser("~/.config"), "sunbird", "config.json")
RATE = 24000                    # VoiceStudio's PCM: mono, 24 kHz, signed 16-bit little-endian
CHUNK = RATE * 2 // 5           # a fifth of a second a message
NOT_RUNNING = "VoiceStudio didn't start: open it once (and accept its model licence there), then ask again."


def settings():
    try:
        with open(CFG) as f:
            a = json.load(f).get("assistant") or {}
    except (OSError, ValueError):
        a = {}
    url = str(a.get("voiceStudioUrl") or "http://127.0.0.1:3900").rstrip("/")
    return url, str(a.get("voiceStudioVoice") or ""), str(a.get("voiceStudioModel") or "omnivoice")


_started = [0.0, False]       # [when it was started, voice model warmed]


def up(url, timeout=2):
    try:
        get_json(url + "/v1/models", timeout=timeout)
        return True
    except Exception:
        return False


def ensure_running(wait=40):
    """VoiceStudio's server, started in the background (no window) when it isn't running. True once it answers."""
    url = settings()[0]
    if up(url):
        return True
    if not url.startswith(("http://127.0.0.1", "http://localhost")):
        return False                            # another computer's VoiceStudio: not ours to start
    import glob
    import subprocess
    apps = sorted(glob.glob(os.path.expanduser("~/Applications/VoiceStudio/VoiceStudio-*.AppImage")), key=os.path.getmtime)
    if not apps:
        return False
    if time.time() - _started[0] > 90:          # one start at a time; it takes ~8 s to answer
        _started[0] = time.time()
        log("starting VoiceStudio in the background")
        subprocess.Popen([apps[-1], "--voicestudio-background"], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL,
                         stdin=subprocess.DEVNULL, start_new_session=True)
    t = time.time()
    while time.time() - t < wait:
        time.sleep(1)
        if up(url):
            return True
    return False


def emit(obj):
    sys.stdout.write(json.dumps(obj, ensure_ascii=False) + "\n")
    sys.stdout.flush()


def log(msg):
    print(time.strftime("%H:%M:%S ") + msg, file=sys.stderr, flush=True)


def get_json(url, timeout=5):
    with urllib.request.urlopen(url, timeout=timeout) as r:
        return json.load(r)


def voices():
    url, _, _ = settings()
    try:
        d = get_json(url + "/v1/audio/voices")
    except Exception:
        return {"t": "voices", "ok": False, "list": []}
    items = d.get("voices", d) if isinstance(d, dict) else d
    own = [{"id": v.get("voice_id") or v.get("id"), "name": v.get("name") or v.get("voice_id")}
           for v in items if isinstance(v, dict) and v.get("type") != "openai_alias"]
    return {"t": "voices", "ok": True, "list": own}


class Voice:
    def __init__(self):
        self.stop = threading.Event()
        self.lock = threading.Lock()

    def say(self, rid, text):
        url, voice, model = settings()
        if not voice:                   # the first voice made in VoiceStudio, else its engine's own
            own = voices().get("list") or []
            voice = own[0]["id"] if own else "alloy"
        body = json.dumps({"model": model, "voice": voice, "input": text,
                           "response_format": "pcm", "stream_format": "audio"}).encode()
        req = urllib.request.Request(url + "/v1/audio/speech", data=body, method="POST",
                                     headers={"Content-Type": "application/json"})
        if not up(url):
            ensure_running()
        t0, first, got = time.time(), None, 0
        log(f"say {rid} ({len(text)} chars, voice {voice}): {text[:40]}")
        try:
            with urllib.request.urlopen(req, timeout=120) as r:
                left = b""
                while not self.stop.is_set():
                    b = r.read(CHUNK)
                    if not b:
                        break
                    b, left = left + b, b""
                    if len(b) % 2:              # keep whole 16-bit samples
                        b, left = b[:-1], b[-1:]
                    first = first or time.time() - t0
                    got += len(b)
                    emit({"t": "pcm", "id": rid, "pcm": base64.b64encode(b).decode(), "rate": RATE})
        except urllib.error.HTTPError as e:
            detail = e.read().decode(errors="replace")[:300]
            emit({"t": "error", "msg": f"VoiceStudio said no ({e.code}): {detail}"})
            return
        except (urllib.error.URLError, ConnectionError, TimeoutError):
            emit({"t": "error", "msg": NOT_RUNNING})
            return
        log(f"said {rid}: {got / 2 / RATE:.1f}s of speech, first sound after {first or 0:.1f}s, "
            f"all in {time.time() - t0:.1f}s" + (" (stopped)" if self.stop.is_set() else ""))


def serve():
    v = Voice()
    queue = []
    cv = threading.Condition()
    emit({"t": "ready"})

    def worker():
        while True:
            with cv:
                while not queue:
                    cv.wait()
                job = queue.pop(0)
            if job is None:
                return
            if job.get("cmd") == "end":
                emit({"t": "end", "id": job.get("id"), "chars": job.get("chars", 0)})
                continue
            v.stop.clear()
            try:
                v.say(job.get("id"), str(job.get("text") or ""))
            except Exception as e:
                emit({"t": "error", "msg": f"{type(e).__name__}: {e}"})

    threading.Thread(target=worker, daemon=True).start()
    for line in sys.stdin:
        try:
            m = json.loads(line)
        except ValueError:
            continue
        cmd = m.get("cmd")
        if cmd != "say":
            log(f"cmd {cmd}")
        with cv:
            if cmd == "say" and str(m.get("text") or "").strip():
                queue.append(m)
            elif cmd == "end":
                queue.append(m)
            elif cmd in ("stop", "unload"):
                queue.clear()
                v.stop.set()
            elif cmd == "park":          # VoiceStudio keeps its own model: nothing to move, say so right away
                queue.clear()
                v.stop.set()
                emit({"t": "parked"})
            elif cmd == "warm":          # is it there? (it loads its model on the first request by itself)
                def warm():
                    if ensure_running():
                        # its voice model loads on the first speech (~30 s): a tiny one now, thrown away, so the
                        # first real answer is quick
                        if not _started[1]:
                            _started[1] = True
                            try:
                                url, voice, model = settings()
                                if not voice:
                                    own = voices().get("list") or []
                                    voice = own[0]["id"] if own else "alloy"
                                body = json.dumps({"model": model, "voice": voice, "input": "Hi.",
                                                   "response_format": "pcm"}).encode()
                                req = urllib.request.Request(url + "/v1/audio/speech", data=body, method="POST",
                                                             headers={"Content-Type": "application/json"})
                                t = time.time()
                                with urllib.request.urlopen(req, timeout=180) as r:
                                    r.read()
                                log(f"voice model ready ({time.time() - t:.0f} s)")
                            except Exception as e:
                                log(f"warm-up speech failed: {e}")
                        emit({"t": "loaded", "quality": "voicestudio"})
                    else:
                        log("VoiceStudio isn't installed or didn't start")
                threading.Thread(target=warm, daemon=True).start()
            elif cmd == "quit":
                queue.clear()
                queue.append(None)
                cv.notify()
                return
            cv.notify()


if __name__ == "__main__":
    if len(sys.argv) > 1 and sys.argv[1] == "voices":
        print(json.dumps(voices(), ensure_ascii=False))
    else:
        serve()
