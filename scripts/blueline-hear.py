#!/usr/bin/env python3
"""Blue Line's hearing for its on-screen character: record from the mic until you
stop talking, then write down what you said (Arabic, dialect included, and
English) with faster-whisper, on the graphics card when it has room, else the CPU.

Runs in the voice environment (~/.local/share/sunbird/voice/venv, made by
scripts/blueline-hearing-setup.sh) and is started by modules/assistant/Companion.qml.
stdin, one JSON a line: {"cmd": "listen", "wait"?: seconds to wait for speech to start} | {"cmd": "cancel"} | {"cmd": "quit"}
stdout, one JSON a line: {"t": "ready"} {"t": "listening"} {"t": "level", "v": 0..1}
  {"t": "partial", "text"} (what was said so far, while it is said) {"t": "processing"} {"t": "final", "text", "lang"} {"t": "idle", "cancelled": bool}
  {"t": "error", "msg"}
Audio stays in memory and never leaves the computer.
"""

import json
import math
import os
import select
import shutil
import struct
import subprocess
import sys
import threading
import time
from pathlib import Path

RATE = 16000
CHUNK = 1600                     # 0.1 s of s16le mono
VOICE = Path(os.environ.get("XDG_DATA_HOME") or os.path.expanduser("~/.local/share")) / "sunbird" / "voice"
VENV_PY = VOICE / "venv" / "bin" / "python"
MODEL_NAME = os.environ.get("SUNBIRD_HEAR_MODEL", "turbo")      # large-v3-turbo: good Arabic, ~1.6 GB
UNLOAD_AFTER = 300               # seconds idle: the model leaves the graphics card
START_TIMEOUT = 7.0              # nothing said in this long: give up
SILENCE_END = 0.9                # this much quiet after speech: done
MAX_LEN = 30.0


def ensure_venv():
    if Path(sys.prefix).resolve() == (VOICE / "venv").resolve():
        return
    if not VENV_PY.is_file():
        out({"t": "error", "msg": "Hearing is not set up yet: run scripts/blueline-hearing-setup.sh"})
        sys.exit(3)
    os.execv(str(VENV_PY), [str(VENV_PY), *sys.argv])


def out(obj):
    sys.stdout.write(json.dumps(obj, ensure_ascii=False) + "\n")
    sys.stdout.flush()


def nvidia_libs():
    """The CUDA libraries pip put in the venv (nvidia-cublas/cudnn), for ctranslate2."""
    dirs = []
    for site in (VOICE / "venv" / "lib").glob("python*/site-packages/nvidia"):
        for sub in ("cublas", "cudnn"):
            d = site / sub / "lib"
            if d.is_dir():
                dirs.append(str(d))
    return dirs


def free_vram_mb():
    if not shutil.which("nvidia-smi"):
        return 0
    try:
        r = subprocess.run(["nvidia-smi", "--query-gpu=memory.free", "--format=csv,noheader,nounits"],
                           capture_output=True, text=True, timeout=5)
        return int(r.stdout.strip().splitlines()[0])
    except Exception:
        return 0


class Ear:
    def __init__(self):
        self.model = None
        self.device = None
        self.last_use = 0.0
        self.lock = threading.Lock()

    def load(self):
        if self.model is not None:
            return
        from faster_whisper import WhisperModel
        local = VOICE / "whisper" / MODEL_NAME
        name = str(local) if (local / "model.bin").is_file() else MODEL_NAME
        # The graphics card when ~2 GB are free (the desktop keeps its share), else the CPU.
        if os.environ.get("SUNBIRD_HEAR_DEVICE") != "cpu" and free_vram_mb() >= 2400:
            try:
                self.model = WhisperModel(name, device="cuda", compute_type="float16")   # not compressed (the user's choice)
                self.device = "cuda"
                return
            except Exception as e:
                print("hear: no GPU:", e, file=sys.stderr)
        self.model = WhisperModel(name, device="cpu", compute_type="int8", cpu_threads=max(2, (os.cpu_count() or 4) // 2))
        self.device = "cpu"

    def unload_if_idle(self):
        with self.lock:
            if self.model is not None and time.time() - self.last_use > UNLOAD_AFTER:
                self.model = None
                self.device = None

    def transcribe(self, pcm):
        with self.lock:
            self.load()
            self.last_use = time.time()
            import numpy as np
            audio = np.frombuffer(pcm, dtype=np.int16).astype(np.float32) / 32768.0
            # Only Arabic or English: left to guess among 99 languages, short or mixed speech came out as
            # "English" written in Arabic letters (a jumble). Pick the likelier of the two, then write it.
            try:
                _, _, probs = self.model.detect_language(audio)
                p = dict(probs)
                lang = "ar" if p.get("ar", 0) >= p.get("en", 0) else "en"
                self.lang = lang                    # the words shown while they talk use the last language
            except Exception:
                lang = None
            segs, info = self.model.transcribe(
                audio, language=lang, beam_size=5, vad_filter=True, condition_on_previous_text=False)
            # (no hint words: on quiet Arabic it wrote the hint itself instead of what was said)
            text = " ".join(s.text.strip() for s in segs).strip()
            return text, lang or getattr(info, "language", "")

    def quick(self, pcm):
        """What was said so far, fast (one beam, no language check), for the words shown while the user talks.
        Skipped when the model is busy or not on the graphics card (on the CPU it would lag behind)."""
        if not self.lock.acquire(blocking=False):
            return ""
        try:
            if self.model is None or self.device != "cuda":
                return ""
            import numpy as np
            audio = np.frombuffer(pcm, dtype=np.int16).astype(np.float32) / 32768.0
            segs, _ = self.model.transcribe(audio, language=getattr(self, "lang", None), beam_size=1,
                                            vad_filter=False, condition_on_previous_text=False)
            return " ".join(s.text.strip() for s in segs).strip()
        except Exception:
            return ""
        finally:
            self.lock.release()


def record(stop, start_timeout=START_TIMEOUT, ear=None):
    """Records until the speaker stops (energy gate with a measured noise floor).
    Yields levels while it runs; returns the speech (bytes) or b"" for nothing."""
    # --raw: without it pw-record writes an .au file (a header, big-endian samples), read as loud noise
    cmd = ["pw-record", "--raw", "--format", "s16", "--rate", str(RATE), "--channels", "1", "-"]
    if not shutil.which("pw-record"):
        cmd = ["parecord", "--format=s16le", f"--rate={RATE}", "--channels=1", "--raw"]
    p = subprocess.Popen(cmd, stdout=subprocess.PIPE, stderr=subprocess.DEVNULL)
    buf, noise, started, quiet, t0 = bytearray(), [], False, 0.0, time.time()
    last_partial, partial_busy = [0.0], threading.Event()
    try:
        while not stop.is_set():
            chunk = p.stdout.read(CHUNK * 2)
            if not chunk:
                break
            n = len(chunk) // 2
            vals = struct.unpack(f"<{n}h", chunk[:n * 2])
            rms = math.sqrt(sum(v * v for v in vals) / max(1, n)) / 32768.0
            if len(noise) < 4:
                noise.append(rms)                       # the room's own sound first
            floor = (sum(noise) / len(noise)) if noise else 0.005
            gate = max(0.006, floor * 3.0)
            out({"t": "level", "v": round(min(1.0, rms / max(gate * 4, 0.05)), 3)})
            buf += chunk
            now = time.time() - t0
            if started and ear is not None and now - last_partial[0] > 1.0 and not partial_busy.is_set():
                last_partial[0] = now
                snap = bytes(buf)

                def partial(pcm=snap):
                    partial_busy.set()
                    try:
                        t = ear.quick(pcm)
                        if t and not stop.is_set():
                            out({"t": "partial", "text": t})
                    finally:
                        partial_busy.clear()
                threading.Thread(target=partial, daemon=True).start()
            if rms > gate:
                started, quiet = True, 0.0
            elif started:
                quiet += 0.1
                if quiet >= SILENCE_END:
                    break
            if not started and now > start_timeout:
                return b""
            if now > MAX_LEN:
                break
    finally:
        p.terminate()
        try:
            p.wait(1)
        except subprocess.TimeoutExpired:
            p.kill()
    return bytes(buf) if started and not stop.is_set() else b""


def main():
    ensure_venv()
    libs = nvidia_libs()
    if libs and not all(d in os.environ.get("LD_LIBRARY_PATH", "") for d in libs):
        os.environ["LD_LIBRARY_PATH"] = ":".join(libs + [os.environ.get("LD_LIBRARY_PATH", "")]).rstrip(":")
        os.execv(sys.executable, [sys.executable, *sys.argv])
    ear = Ear()
    stop = threading.Event()
    busy = threading.Event()
    out({"t": "ready"})

    def turn(wait=None):
        busy.set()
        stop.clear()
        out({"t": "listening"})
        try:
            # the model ready while they talk, so the words can show as they come
            def preload():
                with ear.lock:
                    try:
                        ear.load()
                    except Exception:
                        pass
            threading.Thread(target=preload, daemon=True).start()
            pcm = record(stop, float(wait) if wait else START_TIMEOUT, ear)
            if not pcm:
                out({"t": "idle", "cancelled": True})
                return
            out({"t": "processing"})
            text, lang = ear.transcribe(pcm)
            if text:
                out({"t": "final", "text": text, "lang": lang})
                out({"t": "idle", "cancelled": False})
            else:
                out({"t": "idle", "cancelled": True})
        except Exception as e:
            out({"t": "error", "msg": f"{type(e).__name__}: {e}"})
            out({"t": "idle", "cancelled": True})
        finally:
            busy.clear()

    while True:
        r, _, _ = select.select([sys.stdin], [], [], 30)
        if not r:
            ear.unload_if_idle()
            continue
        line = sys.stdin.readline()
        if not line:
            stop.set()
            return
        try:
            job = json.loads(line)
            cmd = job.get("cmd")
        except (ValueError, AttributeError):
            continue
        if cmd == "listen" and not busy.is_set():
            threading.Thread(target=turn, args=(job.get("wait"),), daemon=True).start()
        elif cmd == "cancel":
            stop.set()
        elif cmd == "unload":                   # the voice is about to speak: give the graphics card back now
            def free():
                with ear.lock:
                    ear.model = None
                    ear.device = None
                import gc
                gc.collect()
                out({"t": "unloaded"})
            threading.Thread(target=free, daemon=True).start()
        elif cmd == "quit":
            stop.set()
            return


if __name__ == "__main__":
    main()
