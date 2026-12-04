#!/usr/bin/env python3
"""Sunbird Blue Line wake-word listener (offline, CPU-only, Vosk).

Brought back 2026-12-04 for Blue Line's on-screen character: on the wake word it
calls `qs -c sunbird ipc call companion talk` (the character listens, then
answers), and waits while `companion voiceState` says a voice turn is going.

Always-listening lightweight daemon that runs in the background when both
Config `assistant.enabled` and `assistant.wakeWord` are true in
~/.config/sunbird/config.json. When the user says "Blue Line" or
"Hey Blue Line", it:
  1. Stops mic capture immediately and plays a soft listening chime.
  2. Triggers `qs -c sunbird ipc call assistant talkOn` (talk mode: the ball
     next to the clock).
  3. Pauses wake-word listening until the voice conversation finishes so
     Blue Line never triggers on its own voice.

Privacy: audio stays strictly in RAM and never leaves this computer. Nothing
is ever recorded to disk by this daemon.

Usage:
  assistant-wake.py                 Run daemon (gated by config.json)
  assistant-wake.py --test FILE     Test wake detection on an audio file
  assistant-wake.py --status        Print JSON readiness status and exit
"""

from __future__ import annotations

import argparse
from collections import deque
import json
import math
import os
from pathlib import Path
import re
import select
import shutil
import signal
import subprocess
import sys
import time
import wave

SAMPLE_RATE = 16000
CHUNK_SEC = 0.10
CHUNK_SAMPLES = int(SAMPLE_RATE * CHUNK_SEC)
CHUNK_BYTES = CHUNK_SAMPLES * 2  # s16le mono

DEFAULT_VOSK_MODEL = "vosk-model-small-en-us-0.15"
GRAMMAR = ["blue line", "hey blue line", "[unk]"]

PARTIAL_MIN_CONF = 0.72
FINAL_MIN_CONF = 0.62
MAX_WORD_GAP_SEC = 0.45

GATE_MIN_RMS = 0.008
GATE_NOISE_MULT = 2.2
GATE_PREROLL_CHUNKS = 6   # 0.6 s
GATE_HANGOVER_SEC = 1.2

WAKE_COOLDOWN_SEC = 1.5
CONFIG_POLL_SEC = 2.0
CONV_POLL_SEC = 0.5


def log(*args: object) -> None:
    ts = time.strftime("%H:%M:%S")
    print(ts, *args, file=sys.stderr, flush=True)


def xdg_config_path() -> Path:
    base = os.environ.get("XDG_CONFIG_HOME") or os.path.expanduser("~/.config")
    return Path(base) / "sunbird" / "config.json"


def voice_dir() -> Path:
    base = os.environ.get("XDG_DATA_HOME") or os.path.expanduser("~/.local/share")
    return Path(base) / "sunbird" / "voice"


def venv_python() -> Path:
    return voice_dir() / "venv" / "bin" / "python"


def vosk_model_dir() -> Path:
    override = os.environ.get("SUNBIRD_VOSK_MODEL")
    if override:
        return Path(os.path.expanduser(override))
    return voice_dir() / "vosk" / DEFAULT_VOSK_MODEL


def chime_path() -> Path:
    return voice_dir() / "wake-chime.wav"


def is_wake_enabled_in_config() -> bool:
    """Return True iff assistant.enabled and assistant.wakeWord are both True."""
    try:
        with open(xdg_config_path(), encoding="utf-8") as f:
            data = json.load(f)
        assistant = data.get("assistant") or {}
        return bool(assistant.get("enabled")) and bool(assistant.get("wakeWord"))
    except (OSError, ValueError, TypeError):
        return False


def ensure_venv() -> None:
    """Re-exec under ~/.local/share/sunbird/voice/venv/bin/python if needed."""
    vdir = (voice_dir() / "venv").resolve()
    if Path(sys.prefix).resolve() == vdir:
        return
    vpy = venv_python()
    if not vpy.is_file():
        raise RuntimeError(
            f"Voice venv not found at {vpy}. Run scripts/blueline-hearing-setup.sh first."
        )
    os.execv(str(vpy), [str(vpy), *sys.argv])


def ensure_chime_wav() -> Path:
    """Create a tiny soft two-tone listening chime WAV if missing."""
    p = chime_path()
    if p.is_file() and p.stat().st_size > 100:
        return p
    p.parent.mkdir(parents=True, exist_ok=True)
    sr = 24000
    notes = [(587.33, 0.075), (880.00, 0.110)]  # gentle D5 -> A5
    gap = int(sr * 0.015)
    samples: list[int] = []

    for idx, (freq, dur) in enumerate(notes):
        n = int(sr * dur)
        attack = max(1, int(sr * 0.012))
        release = max(1, int(sr * 0.035))
        for i in range(n):
            env = 1.0
            if i < attack:
                env = 0.5 * (1.0 - math.cos(math.pi * i / attack))
            elif i > n - release:
                rem = n - i
                env = 0.5 * (1.0 - math.cos(math.pi * rem / release))
            val = 0.22 * env * math.sin(2.0 * math.pi * freq * i / sr)
            samples.append(max(-32767, min(32767, int(round(val * 32767.0)))))
        if idx < len(notes) - 1:
            samples.extend([0] * gap)

    import array
    pcm = array.array("h", samples).tobytes()
    with wave.open(str(p), "wb") as wf:
        wf.setnchannels(1)
        wf.setsampwidth(2)
        wf.setframerate(sr)
        wf.writeframes(pcm)
    return p


def play_chime() -> None:
    if not shutil.which("pw-cat"):
        return
    try:
        wav = ensure_chime_wav()
        subprocess.run(
            [
                "pw-cat", "--playback",
                "--properties",
                '{"application.name":"Sunbird assistant","node.name":"sunbird-wake-chime"}',
                str(wav),
            ],
            stdout=subprocess.DEVNULL,
            stderr=subprocess.DEVNULL,
            timeout=3,
        )
    except Exception as ex:
        log("chime playback failed:", ex)


def query_assistant_state() -> dict | None:
    if not shutil.which("qs"):
        return None
    try:
        res = subprocess.run(
            ["qs", "-c", "sunbird", "ipc", "call", "companion", "voiceState"],
            capture_output=True,
            text=True,
            timeout=2.5,
        )
        if res.returncode != 0 or not res.stdout.strip():
            return None
        return json.loads(res.stdout.strip().splitlines()[-1])
    except Exception:
        return None


def trigger_assistant_listen() -> bool:
    if not shutil.which("qs"):
        return False
    try:
        res = subprocess.run(
            ["qs", "-c", "sunbird", "ipc", "call", "companion", "talk"],
            capture_output=True,
            text=True,
            timeout=5.0,
        )
        return res.returncode == 0
    except Exception as ex:
        log("ipc listen failed:", ex)
        return False


def match_wake_words(
    words: list[dict] | None,
    text: str,
    min_conf: float,
) -> tuple[bool, float, str]:
    """Check whether consecutive 'blue' + 'line' tokens appear with sufficient confidence."""
    if words:
        for i in range(len(words) - 1):
            w1 = words[i]
            w2 = words[i + 1]
            if w1.get("word") == "blue" and w2.get("word") == "line":
                c1 = float(w1.get("conf", 1.0))
                c2 = float(w2.get("conf", 1.0))
                gap = float(w2.get("start", 0.0)) - float(w1.get("end", 0.0))
                if c1 >= min_conf and c2 >= min_conf and gap <= MAX_WORD_GAP_SEC:
                    phrase = "hey blue line" if (i > 0 and words[i - 1].get("word") == "hey") else "blue line"
                    return True, min(c1, c2), phrase
        return False, 0.0, ""

    if text and re.search(r"\bblue\s+line\b", text):
        phrase = "hey blue line" if re.search(r"\bhey\s+blue\s+line\b", text) else "blue line"
        return True, 1.0, phrase
    return False, 0.0, ""


class WakeDetector:
    """Vosk grammar spotter wrapped with a lightweight adaptive RMS pre-roll gate."""

    def __init__(self, model, use_gate: bool = True):
        import vosk
        self._vosk = vosk
        self.model = model
        self.use_gate = use_gate
        self.rec = self._new_recognizer()
        self.preroll: deque[bytes] = deque(maxlen=GATE_PREROLL_CHUNKS)
        self.noise_floor = 0.003
        self.gate_open = not use_gate
        self.hangover_sec = 0.0
        self.elapsed_sec = 0.0

    def _new_recognizer(self):
        rec = self._vosk.KaldiRecognizer(self.model, SAMPLE_RATE, json.dumps(GRAMMAR))
        rec.SetWords(True)
        if hasattr(rec, "SetPartialWords"):
            rec.SetPartialWords(True)
        return rec

    def reset(self) -> None:
        self.rec.Reset()
        self.preroll.clear()
        self.gate_open = not self.use_gate
        self.hangover_sec = 0.0

    def _check_result_json(self, raw_json: str, is_partial: bool) -> dict | None:
        try:
            data = json.loads(raw_json)
        except ValueError:
            return None
        if is_partial:
            words = data.get("partial_result")
            text = data.get("partial", "")
            ok, conf, phrase = match_wake_words(words, text, PARTIAL_MIN_CONF)
            src = "partial"
        else:
            words = data.get("result")
            text = data.get("text", "")
            ok, conf, phrase = match_wake_words(words, text, FINAL_MIN_CONF)
            src = "final"
        if not ok:
            return None
        return {
            "t": "wake",
            "phrase": phrase,
            "time_s": round(self.elapsed_sec, 2),
            "source": src,
            "conf": round(conf, 3),
        }

    def _feed_vosk(self, chunk: bytes) -> dict | None:
        if self.rec.AcceptWaveform(chunk):
            hit = self._check_result_json(self.rec.Result(), is_partial=False)
            if hit:
                self.reset()
                return hit
        else:
            hit = self._check_result_json(self.rec.PartialResult(), is_partial=True)
            if hit:
                self.reset()
                return hit
        return None

    def process_chunk(self, chunk: bytes) -> dict | None:
        """Process one 100 ms s16le 16 kHz mono chunk. Returns wake event dict or None."""
        import numpy as np
        self.elapsed_sec += len(chunk) / (SAMPLE_RATE * 2)

        if not self.use_gate:
            return self._feed_vosk(chunk)

        arr = np.frombuffer(chunk, dtype=np.int16).astype(np.float32) / 32768.0
        rms = float(np.sqrt(np.mean(arr * arr))) if len(arr) else 0.0
        thresh = max(GATE_MIN_RMS, self.noise_floor * GATE_NOISE_MULT)

        if rms >= thresh:
            if not self.gate_open:
                self.gate_open = True
                self.hangover_sec = GATE_HANGOVER_SEC
                for pre in self.preroll:
                    hit = self._feed_vosk(pre)
                    if hit:
                        return hit
                self.preroll.clear()
            else:
                self.hangover_sec = GATE_HANGOVER_SEC
            return self._feed_vosk(chunk)

        # Quiet chunk: adapt noise floor slowly while idle
        if not self.gate_open:
            self.noise_floor = max(0.001, min(0.03, self.noise_floor * 0.92 + rms * 0.08))
            self.preroll.append(chunk)
            return None

        # Gate still open during hangover
        self.hangover_sec -= CHUNK_SEC
        hit = self._feed_vosk(chunk)
        if hit:
            return hit
        if self.hangover_sec <= 0.0:
            fin = self._check_result_json(self.rec.FinalResult(), is_partial=False)
            self.reset()
            return fin
        return None

    def flush(self) -> dict | None:
        if not self.gate_open:
            return None
        hit = self._check_result_json(self.rec.FinalResult(), is_partial=False)
        self.reset()
        return hit


def decode_audio_16k_pcm(path: str) -> bytes:
    """Decode WAV/FLAC/MP3 etc. to 16 kHz mono s16le PCM bytes."""
    import numpy as np

    p = Path(os.path.expanduser(path))
    if not p.is_file():
        raise FileNotFoundError(f"Audio file not found: {p}")

    if p.suffix.lower() == ".wav":
        try:
            with wave.open(str(p), "rb") as wf:
                sr = wf.getframerate()
                ch = wf.getnchannels()
                sw = wf.getsampwidth()
                if sw == 2:
                    raw = wf.readframes(wf.getnframes())
                    if sr == SAMPLE_RATE and ch == 1:
                        return raw
                    arr = np.frombuffer(raw, dtype=np.int16).astype(np.float32)
                    if ch > 1:
                        arr = arr.reshape(-1, ch).mean(axis=1)
                    if sr != SAMPLE_RATE and len(arr) > 0:
                        n_out = int(round(len(arr) * SAMPLE_RATE / sr))
                        x_old = np.linspace(0.0, 1.0, len(arr), endpoint=False)
                        x_new = np.linspace(0.0, 1.0, n_out, endpoint=False)
                        arr = np.interp(x_new, x_old, arr)
                    return np.clip(arr, -32768, 32767).astype(np.int16).tobytes()
        except wave.Error:
            pass

    if not shutil.which("ffmpeg"):
        raise RuntimeError("ffmpeg is required to decode non-WAV audio files")
    out = subprocess.run(
        [
            "ffmpeg", "-v", "error", "-i", str(p),
            "-ar", str(SAMPLE_RATE), "-ac", "1", "-f", "s16le", "-",
        ],
        capture_output=True,
    )
    if out.returncode != 0:
        err = out.stderr.decode("utf-8", "replace").strip()
        raise RuntimeError(f"ffmpeg decode failed: {err or out.returncode}")
    return out.stdout


def run_test_file(path: str, use_gate: bool = True) -> int:
    import vosk

    mdir = vosk_model_dir()
    if not mdir.is_dir():
        print(json.dumps({"t": "error", "msg": f"Vosk model not found at {mdir}"}), flush=True)
        return 1

    vosk.SetLogLevel(-1)
    model = vosk.Model(str(mdir))
    detector = WakeDetector(model, use_gate=use_gate)

    pcm = decode_audio_16k_pcm(path)
    duration_s = len(pcm) / (SAMPLE_RATE * 2)
    detections: list[dict] = []
    last_hit_s = -10.0

    for off in range(0, len(pcm), CHUNK_BYTES):
        chunk = pcm[off : off + CHUNK_BYTES]
        if len(chunk) < CHUNK_BYTES:
            chunk = chunk + b"\x00" * (CHUNK_BYTES - len(chunk))
        hit = detector.process_chunk(chunk)
        if hit:
            if hit["time_s"] - last_hit_s >= WAKE_COOLDOWN_SEC:
                detections.append(hit)
                last_hit_s = hit["time_s"]
                print(json.dumps(hit), flush=True)
            detector.reset()

    tail = detector.flush()
    if tail and tail["time_s"] - last_hit_s >= WAKE_COOLDOWN_SEC:
        detections.append(tail)
        print(json.dumps(tail), flush=True)

    summary = {
        "t": "summary",
        "file": str(path),
        "duration_s": round(duration_s, 2),
        "detections": len(detections),
    }
    print(json.dumps(summary), flush=True)
    return 0


def check_status() -> dict:
    mdir = vosk_model_dir()
    vpy = venv_python()
    sp_ok = False
    if vpy.is_file():
        cands = list((voice_dir() / "venv" / "lib").glob("python*/site-packages/vosk"))
        sp_ok = bool(cands)
    return {
        "t": "status",
        "engine": "vosk",
        "model": str(mdir),
        "model_present": mdir.is_dir(),
        "vosk_installed": sp_ok,
        "pw_cat": bool(shutil.which("pw-cat")),
        "config_enabled": is_wake_enabled_in_config(),
        "ready": mdir.is_dir() and sp_ok and bool(shutil.which("pw-cat")),
    }


def open_mic_proc() -> subprocess.Popen:
    return subprocess.Popen(
        [
            "pw-cat", "--record", "--raw",
            "--format", "s16",
            "--rate", str(SAMPLE_RATE),
            "--channels", "1",
            "--properties",
            '{"application.name":"Sunbird wake word","node.name":"sunbird-wake-mic"}',
            "-",
        ],
        stdout=subprocess.PIPE,
        stderr=subprocess.PIPE,
    )


def close_proc(proc: subprocess.Popen | None) -> None:
    if proc is None:
        return
    if proc.poll() is None:
        try:
            proc.terminate()
            proc.wait(timeout=1.5)
        except Exception:
            try:
                proc.kill()
                proc.wait(timeout=1.0)
            except Exception:
                pass
    for stream in (proc.stdout, proc.stderr):
        if stream:
            try:
                stream.close()
            except OSError:
                pass


def wait_while_conversation_active(stop_flag: dict) -> None:
    """Pause wake-word listening while Blue Line is listening/thinking/speaking."""
    # Allow a brief moment for `qs ipc call assistant listen` to flip voiceActive true.
    deadline = time.monotonic() + 2.5
    seen_active = False
    while not stop_flag["stop"]:
        if not is_wake_enabled_in_config():
            return
        st = query_assistant_state()
        if st is None:
            if not seen_active and time.monotonic() >= deadline:
                return
            time.sleep(CONV_POLL_SEC)
            continue
        active = bool(st.get("voiceActive"))
        if active:
            seen_active = True
        elif seen_active or time.monotonic() >= deadline:
            # Let room echo fade before reopening the wake mic
            time.sleep(0.45)
            return
        time.sleep(CONV_POLL_SEC)


def run_daemon(use_gate: bool = True, ignore_config: bool = False) -> int:
    stop_flag = {"stop": False}

    def on_signal(_signum, _frame):
        stop_flag["stop"] = True

    signal.signal(signal.SIGTERM, on_signal)
    signal.signal(signal.SIGINT, on_signal)

    # Sleep cheaply while wakeWord or assistant is disabled in config.json
    if not ignore_config:
        while not stop_flag["stop"] and not is_wake_enabled_in_config():
            time.sleep(CONFIG_POLL_SEC)
        if stop_flag["stop"]:
            return 0

    ensure_venv()
    import vosk

    vosk.SetLogLevel(-1)
    model = None
    detector: WakeDetector | None = None
    proc: subprocess.Popen | None = None
    buf = bytearray()
    last_cfg_check = 0.0

    try:
        while not stop_flag["stop"]:
            now = time.monotonic()
            if not ignore_config and now - last_cfg_check >= CONFIG_POLL_SEC:
                last_cfg_check = now
                if not is_wake_enabled_in_config():
                    if proc is not None:
                        close_proc(proc)
                        proc = None
                        buf.clear()
                        log("wake-word disabled in config; sleeping")
                    detector = None
                    model = None
                    time.sleep(CONFIG_POLL_SEC)
                    continue

            if model is None:
                mdir = vosk_model_dir()
                if not mdir.is_dir():
                    log(f"Vosk model missing at {mdir}; waiting")
                    time.sleep(5.0)
                    continue
                if not shutil.which("pw-cat"):
                    log("pw-cat missing; waiting")
                    time.sleep(5.0)
                    continue
                model = vosk.Model(str(mdir))
                detector = WakeDetector(model, use_gate=use_gate)
                log("wake-word listener ready (Vosk grammar: blue line)")

            if proc is None:
                try:
                    proc = open_mic_proc()
                except OSError as ex:
                    log("could not start pw-cat:", ex)
                    time.sleep(2.0)
                    continue
                buf.clear()
                if detector:
                    detector.reset()

            assert proc.stdout is not None and detector is not None
            fd = proc.stdout.fileno()
            ready, _, _ = select.select([fd], [], [], 0.5)
            if not ready:
                if proc.poll() is not None:
                    close_proc(proc)
                    proc = None
                    time.sleep(1.0)
                continue

            data = os.read(fd, CHUNK_BYTES - len(buf))
            if not data:
                close_proc(proc)
                proc = None
                time.sleep(0.5)
                continue

            buf.extend(data)
            if len(buf) < CHUNK_BYTES:
                continue

            chunk = bytes(buf[:CHUNK_BYTES])
            del buf[:CHUNK_BYTES]

            hit = detector.process_chunk(chunk)
            if not hit:
                continue

            # Confirm Blue Line isn't already active/speaking before waking
            st = query_assistant_state()
            if st is not None and bool(st.get("voiceActive")):
                close_proc(proc)
                proc = None
                buf.clear()
                detector.reset()
                wait_while_conversation_active(stop_flag)
                continue

            log(f"wake detected ({hit['phrase']}, conf={hit['conf']})")
            close_proc(proc)
            proc = None
            buf.clear()
            detector.reset()

            # No chime: the user found it a painful whistle (2026-12-04); Blue Line coming out is the sign
            if trigger_assistant_listen():
                wait_while_conversation_active(stop_flag)
            else:
                time.sleep(WAKE_COOLDOWN_SEC)
    finally:
        close_proc(proc)

    return 0


def build_parser() -> argparse.ArgumentParser:
    p = argparse.ArgumentParser(
        prog="assistant-wake.py",
        description="Sunbird Blue Line offline wake-word listener.",
    )
    p.add_argument("--test", metavar="FILE", help="Test wake detection on an audio file (WAV/etc.)")
    p.add_argument("--status", action="store_true", help="Print JSON status and exit")
    p.add_argument("--no-gate", action="store_true", help="Disable adaptive RMS pre-roll gate")
    p.add_argument("--ignore-config", action="store_true", help="Listen even if config wakeWord is false")
    return p


def main() -> int:
    parser = build_parser()
    args = parser.parse_args()

    if args.status:
        print(json.dumps(check_status()), flush=True)
        return 0

    if args.test:
        ensure_venv()
        return run_test_file(args.test, use_gate=not args.no_gate)

    return run_daemon(use_gate=not args.no_gate, ignore_config=args.ignore_config)


if __name__ == "__main__":
    try:
        sys.exit(main())
    except KeyboardInterrupt:
        sys.exit(0)
