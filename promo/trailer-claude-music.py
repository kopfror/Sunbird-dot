#!/usr/bin/env python3
"""Original soundtrack for the Sunbird trailer (Claude edition), 97.5 s.

Maqam Bayati on D, with its real three-quarter-tone second (E half-flat),
played on an oud-like plucked string (Karplus-Strong, with risha tremolo on
long notes) and a brighter kanun-like string, over soft pads, a maqsum
frame-drum groove (dum / tak / riq) and a few chimes. 96 BPM, one bar = 2.5 s,
so every scene of the trailer starts on a bar line.

Everything is synthesised here; no samples. Writes stems (WAV) into OUT_DIR:
pad.wav (11025 Hz), oud.wav, kanun.wav, perc.wav, fx.wav, ir.wav (44100 Hz).
trailer-claude.sh mixes and masters them with ffmpeg.

usage: trailer-claude-music.py OUT_DIR
"""
import math
import random
import sys
import wave
from array import array

OUT = sys.argv[1] if len(sys.argv) > 1 else "."
SR = 44100
PAD_SR = 11025
LENGTH = 99.0            # 97.5 s of music + reverb tail room
BEAT = 60.0 / 96.0       # 0.625 s
BAR = 4 * BEAT           # 2.5 s
TWO_PI = 2.0 * math.pi


def at(bar, beat=0.0):
    """Time in seconds of a 1-based bar and a beat inside it."""
    return (bar - 1) * BAR + beat * BEAT


# ---------------------------------------------------------------- pitches
# Bayati on D: D, E half-flat (150 cents), F, G, A, Bb, C, D
D3 = 146.832


def cents(c):
    return D3 * 2.0 ** (c / 1200.0)


# Cents above D in the same (scientific) octave; C sits just below D.
NAMES = {
    "C": -200, "D": 0, "Ed": 150, "E": 200, "F": 300, "G": 500, "A": 700, "Bb": 800,
}
PITCH = {}
for name, c in NAMES.items():
    for octave in range(1, 7):
        PITCH[f"{name}{octave}"] = cents(c + (octave - 3) * 1200)


def hz(note):
    return PITCH[note]


# ---------------------------------------------------------------- stems
class Stem:
    def __init__(self, sr, seconds=LENGTH):
        self.sr = sr
        self.n = int(sr * seconds)
        self.l = array("f", bytes(4 * self.n))
        self.r = array("f", bytes(4 * self.n))

    def add(self, start, samples, gain=1.0, pan=0.0):
        """Mix a mono buffer in at `start` seconds; pan -1 (left) .. 1 (right)."""
        a = (pan + 1.0) * math.pi / 4.0
        gl, gr = math.cos(a) * gain, math.sin(a) * gain
        i0 = int(round(start * self.sr))
        l, r, n = self.l, self.r, self.n
        for k, v in enumerate(samples):
            i = i0 + k
            if i < 0:
                continue
            if i >= n:
                break
            l[i] += v * gl
            r[i] += v * gr

    def write(self, path, peak_target=None):
        peak = max(max(abs(x) for x in self.l), max(abs(x) for x in self.r), 1e-9)
        scale = 1.0
        if peak_target is not None:
            scale = peak_target / peak
        elif peak > 0.98:
            scale = 0.98 / peak
        pcm = array("h", bytes(2 * 2 * self.n))
        for i in range(self.n):
            pcm[2 * i] = int(max(-1.0, min(1.0, self.l[i] * scale)) * 32767)
            pcm[2 * i + 1] = int(max(-1.0, min(1.0, self.r[i] * scale)) * 32767)
        with wave.open(path, "wb") as w:
            w.setnchannels(2)
            w.setsampwidth(2)
            w.setframerate(self.sr)
            w.writeframes(pcm.tobytes())
        return scale


# ---------------------------------------------------------------- instruments
def pluck(freq, dur, ring=0.9, t60=2.2, bright=1, pick=0.13, seed=0, muted_t60=0.18):
    """Karplus-Strong string. Rings for `dur`, then is damped over `ring` seconds."""
    rnd = random.Random(seed)
    n_period = max(2, int(round(SR / freq - 0.5)))
    raw = [rnd.uniform(-1.0, 1.0) for _ in range(n_period)]
    # pluck position: removes harmonics like a string picked near the bridge
    off = max(1, int(n_period * pick))
    buf = [raw[i] - raw[(i - off) % n_period] for i in range(n_period)]
    for _ in range(bright):
        buf = [(buf[i] + buf[i - 1]) * 0.5 for i in range(n_period)]
    mean = sum(buf) / n_period
    buf = [b - mean for b in buf]
    peak = max(abs(b) for b in buf) or 1.0
    buf = [b / peak for b in buf]

    n_on = int(dur * SR)
    n_all = n_on + int(ring * SR)
    g_on = 10.0 ** (-3.0 / (t60 * SR))
    g_off = 10.0 ** (-3.0 / (muted_t60 * SR))
    out = array("f", bytes(4 * n_all))
    np_ = n_period
    for n in range(n_all):
        i = n % np_
        v = buf[i]
        out[n] = v
        g = g_on if n < n_on else g_off
        buf[i] = g * 0.5 * (v + buf[(i + 1) % np_])
    # tiny attack ramp and a clean tail
    for k in range(min(40, n_all)):
        out[k] *= k / 40.0
    tail = min(400, n_all)
    for k in range(tail):
        out[n_all - 1 - k] *= k / tail
    return out


def tremolo(freq, dur, rate=12.8, vel=1.0, seed=0, **kw):
    """Oud risha tremolo: fast alternating strokes on one note."""
    pieces = []
    step = 1.0 / rate
    count = max(1, int(dur / step))
    for k in range(count):
        v = vel * (1.0 if k % 2 == 0 else 0.72) * (0.9 + 0.1 * math.sin(k * 1.7))
        # the last stroke rings out, the others are cut by the next stroke
        last = k == count - 1
        buf = pluck(freq, step * (3.0 if last else 1.15), ring=0.6 if last else 0.12,
                    seed=seed * 131 + k, **kw)
        pieces.append((k * step, buf, v))
    return pieces


def bell(freq, dur=2.4, seed=0):
    partials = ((1.0, 1.0, 1.7), (2.76, 0.45, 1.0), (5.40, 0.22, 0.55), (8.93, 0.10, 0.35))
    n = int(dur * SR)
    out = array("f", bytes(4 * n))
    for ratio, amp, dec in partials:
        f = freq * ratio
        if f > SR / 2.2:
            continue
        w = TWO_PI * f / SR
        k_dec = 1.0 / (dec * SR)
        for i in range(n):
            out[i] += amp * math.sin(w * i) * math.exp(-i * k_dec)
    for i in range(min(60, n)):
        out[i] *= i / 60.0
    return out


def dum(vel=1.0):
    n = int(0.9 * SR)
    out = array("f", bytes(4 * n))
    phase = 0.0
    rnd = random.Random(7)
    lp = 0.0
    for i in range(n):
        t = i / SR
        f = 54.0 + 78.0 * math.exp(-t * 26.0)
        phase += TWO_PI * f / SR
        body = math.sin(phase) * math.exp(-t * 5.2) * (1.0 - math.exp(-t * 900.0))
        lp += 0.08 * (rnd.uniform(-1, 1) - lp)
        click = lp * math.exp(-t * 90.0) * 0.9
        out[i] = vel * (0.95 * body + click)
    return out


def tak(vel=1.0, seed=3, tone=1250.0):
    n = int(0.2 * SR)
    out = array("f", bytes(4 * n))
    rnd = random.Random(seed)
    prev = 0.0
    bp = 0.0
    for i in range(n):
        t = i / SR
        x = rnd.uniform(-1, 1)
        hp = x - prev
        prev = x
        bp += 0.35 * (hp - bp)
        noise = bp * math.exp(-t * 48.0)
        ping = (0.45 * math.sin(TWO_PI * tone * t) * math.exp(-t * 55.0)
                + 0.18 * math.sin(TWO_PI * tone * 1.93 * t) * math.exp(-t * 75.0))
        out[i] = vel * (0.8 * noise + ping)
    return out


def riq(vel=1.0, seed=5):
    n = int(0.16 * SR)
    out = array("f", bytes(4 * n))
    rnd = random.Random(seed)
    p1 = p2 = 0.0
    for i in range(n):
        t = i / SR
        x = rnd.uniform(-1, 1)
        h1 = x - p1
        p1 = x
        h2 = h1 - p2
        p2 = h1
        env = math.exp(-t * 30.0)
        metal = (math.sin(TWO_PI * 5300 * t) + 0.7 * math.sin(TWO_PI * 6900 * t)
                 + 0.5 * math.sin(TWO_PI * 8400 * t)) * math.exp(-t * 22.0)
        out[i] = vel * (0.32 * h2 * env + 0.05 * metal)
    return out


def noise_swell(dur, rise=True, seed=11, hp_amt=0.5, peak_at=1.0):
    """Filtered noise that swells up (reverse-cymbal style) or dies away."""
    n = int(dur * SR)
    out = array("f", bytes(4 * n))
    rnd = random.Random(seed)
    lp = 0.0
    prev = 0.0
    for i in range(n):
        x = rnd.uniform(-1, 1)
        hp = x - prev * hp_amt
        prev = x
        lp += 0.25 * (hp - lp)
        u = i / n
        env = (u ** 2.4) if rise else ((1.0 - u) ** 2.0)
        out[i] = lp * env
    # end of a swell is cut sharply on the hit, with a 5 ms ramp
    ramp = int(0.005 * SR)
    for k in range(min(ramp, n)):
        out[n - 1 - k] *= k / ramp
    return out


def boom(vel=1.0, dur=3.2):
    n = int(dur * SR)
    out = array("f", bytes(4 * n))
    phase = 0.0
    for i in range(n):
        t = i / SR
        f = 38.0 + 30.0 * math.exp(-t * 6.0)
        phase += TWO_PI * f / SR
        out[i] = vel * math.sin(phase) * math.exp(-t * 1.3) * (1.0 - math.exp(-t * 300.0))
    return out


def whoosh(dur=1.3, seed=21):
    """Band-pass noise sweeping upwards: the bird taking off."""
    n = int(dur * SR)
    out = array("f", bytes(4 * n))
    rnd = random.Random(seed)
    y1 = y2 = 0.0
    for i in range(n):
        u = i / n
        f = 300.0 + 2600.0 * u * u
        q = 2.2
        w = TWO_PI * f / SR
        alpha = math.sin(w) / (2.0 * q)
        b0 = alpha
        a0 = 1.0 + alpha
        a1 = -2.0 * math.cos(w)
        a2 = 1.0 - alpha
        x = rnd.uniform(-1, 1)
        y = (b0 * x - a1 * y1 - a2 * y2) / a0
        y2, y1 = y1, y
        env = math.sin(math.pi * min(1.0, u * 1.15)) ** 1.5
        out[i] = y * env * 3.0
    return out


def click(vel=1.0, seed=31):
    n = int(0.05 * SR)
    out = array("f", bytes(4 * n))
    rnd = random.Random(seed)
    prev = 0.0
    for i in range(n):
        t = i / SR
        x = rnd.uniform(-1, 1)
        hp = x - prev
        prev = x
        out[i] = vel * (0.5 * hp * math.exp(-t * 400.0)
                        + 0.35 * math.sin(TWO_PI * 2100 * t) * math.exp(-t * 160.0))
    return out


# ---------------------------------------------------------------- score
# Melody phrases: (beat offset from phrase start, length in beats, note)
A = [(0, 1, "A3"), (1, .5, "Bb3"), (1.5, .5, "A3"), (2, .5, "G3"), (2.5, .5, "F3"), (3, 1, "G3"),
     (4, 1.5, "A3"), (5.5, .5, "G3"), (6, .5, "F3"), (6.5, .5, "Ed3"), (7, 1, "F3")]
A2 = [(0, .5, "Ed3"), (.5, .5, "F3"), (1, 1, "G3"), (2, .5, "F3"), (2.5, .5, "Ed3"), (3, 1, "D3"),
      (4, 3, "D3")]
B = [(0, 1.5, "D4"), (1.5, .5, "C4"), (2, .5, "Bb3"), (2.5, .5, "C4"), (3, 1, "D4"),
     (4, .5, "Ed4"), (4.5, .5, "D4"), (5, .5, "C4"), (5.5, .5, "Bb3"), (6, 2, "A3")]
B2 = [(0, .5, "Bb3"), (.5, .5, "A3"), (1, .5, "G3"), (1.5, .5, "A3"), (2, 1, "Bb3"),
      (3, .5, "A3"), (3.5, .5, "G3"), (4, .5, "F3"), (4.5, .5, "G3"), (5, .5, "Ed3"),
      (5.5, .5, "F3"), (6, 2, "D3")]
INTRO = [(0, 2, "A3"), (2, .5, "Bb3"), (2.5, .5, "A3"), (3, .5, "G3"), (3.5, .5, "F3"),
         (4, 1, "Ed3"), (5, .5, "F3"), (5.5, .5, "Ed3"), (6, 2, "D3")]
FLIGHT = [(i * 0.25, 0.25, n) for i, n in enumerate(
    ["A3", "Bb3", "C4", "D4", "Ed4", "F4", "G4", "A4"])] + [(2, 2, "A4")]
RUN = [(i * 0.25, 0.25, n) for i, n in enumerate(
    ["G3", "A3", "Bb3", "C4", "D4", "Ed4", "F4", "G4"])] + [(2, 2, "A4")]
BREAK = [(0, 4, "D4"), (4, 2, "C4"), (6, 2, "Bb3"), (8, 4, "A3")]

# (start bar, phrase, velocity, octave-double with kanun?)
MELODY = [
    (3, INTRO, 0.55, False),
    (9, A, 0.65, False),
    (11, FLIGHT, 0.75, False),
    (12, A, 0.9, False), (14, A2, 0.9, False), (16, B, 0.95, False), (18, B2, 0.95, False),
    (20, A, 0.9, True), (22, RUN, 0.9, False),
    (23, B, 1.0, True), (25, B2, 1.0, True),
    (28, A2, 0.9, False),
    (30, BREAK, 0.6, False),
    (33, B, 1.0, True), (35, B2, 1.0, True),
]

CHORDS = {
    "D5": ["D2", "A2", "D3", "A3", "D4"],
    "Dm": ["D2", "A2", "D3", "F3", "A3", "D4"],
    "Bb": ["Bb1", "F2", "Bb2", "D3", "F3", "Bb3"],
    "Csus": ["C2", "G2", "C3", "D3", "G3", "C4"],
    "F": ["F2", "C3", "F3", "A3", "C4"],
    "Gm": ["G1", "D2", "G2", "Bb2", "D3", "G3"],
}
# one chord per bar, bars 1..39
PROGRESSION = (["D5", "D5", "Dm", "Dm", "Bb", "Csus", "F", "Dm", "Dm", "Gm", "Csus"]
               + ["D5", "Dm", "Gm", "D5", "Bb", "Csus", "Gm", "D5"]
               + ["D5", "Dm", "Csus"]
               + ["Bb", "Csus", "Gm", "D5"]
               + ["D5", "Dm", "Csus"]
               + ["Bb", "F", "Csus"]
               + ["Bb", "Csus", "Gm", "D5"]
               + ["D5", "D5", "D5"])
assert len(PROGRESSION) == 39


def build():
    pad = Stem(PAD_SR)
    oud = Stem(SR)
    kan = Stem(SR)
    perc = Stem(SR)
    fx = Stem(SR)

    # ---- pads: overlapping chord swells (soft, warm, slowly breathing)
    sr = PAD_SR
    for idx, name in enumerate(PROGRESSION):
        bar = idx + 1
        t0 = at(bar) - 0.45
        t1 = at(bar + 1) + 0.9
        if bar == 39:
            t1 = 98.6
        n = int((t1 - t0) * sr)
        att, rel = int(0.8 * sr), int(1.2 * sr)
        notes = CHORDS[name]
        # quieter in the night intro, fuller in the groove, gentle at the end
        level = 0.5 if bar <= 4 else (0.7 if bar <= 11 else (0.55 if 30 <= bar <= 32 else 0.62))
        for v, note in enumerate(notes):
            f = hz(note)
            # keep the low end light: the roots carry the harmony, not the weight
            amp = level * (0.4 if f < 100 else (0.5 if f < 160 else 0.55)) / len(notes)
            pan = -0.6 + 1.2 * v / max(1, len(notes) - 1)
            buf = array("f", bytes(4 * n))
            w1 = TWO_PI * f * 1.0016 / sr
            w2 = TWO_PI * f * 0.9984 / sr
            lfo = TWO_PI * (0.11 + 0.03 * v) / sr
            for i in range(n):
                env = min(1.0, i / att) * min(1.0, (n - i) / rel)
                s = (math.sin(w1 * i) + math.sin(w2 * i + v)
                     + 0.18 * math.sin(2 * w1 * i) + 0.06 * math.sin(3 * w2 * i))
                buf[i] = s * env * (0.85 + 0.15 * math.sin(lfo * i + v))
            pad.add(t0, buf, amp, pan)

    # ---- melody (oud) with tremolo on long notes; optional kanun octave above
    seed = 1
    for start_bar, phrase, vel, double in MELODY:
        for beat, length, note in phrase:
            t = at(start_bar) + beat * BEAT
            f = hz(note)
            dur = length * BEAT
            seed += 1
            human = ((seed * 37) % 11 - 5) * 0.002      # +-10 ms, deterministic
            if length >= 1.5:
                for off, buf, v in tremolo(f, dur, vel=vel, seed=seed, t60=1.6, bright=2):
                    oud.add(t + human + off, buf, 0.32 * v, -0.15)
            else:
                buf = pluck(f, dur, ring=0.5, t60=2.0, bright=2, seed=seed)
                oud.add(t + human, buf, 0.42 * vel, -0.15)
            if double:
                kb = pluck(f * 2, min(dur, 0.9), ring=0.7, t60=1.6, bright=0, pick=0.2, seed=seed + 999)
                kan.add(t + human + 0.012, kb, 0.16 * vel, 0.35)

    # ---- title and end strums
    for t_hit, gain in ((at(5), 0.55), (at(37), 0.7)):
        for k, note in enumerate(["D3", "A3", "D4", "A4"]):
            b = pluck(hz(note), 2.2, ring=1.2, t60=3.0, bright=1, seed=500 + k)
            oud.add(t_hit + k * 0.028, b, gain * 0.32, -0.3 + 0.2 * k)
        kb = pluck(hz("D5"), 2.0, ring=1.0, t60=2.5, bright=0, pick=0.2, seed=555)
        kan.add(t_hit + 0.12, kb, gain * 0.25, 0.4)
    # long tremolo D4 under the end card
    for off, buf, v in tremolo(hz("D4"), 4.6, vel=0.55, seed=777, t60=1.6, bright=2):
        oud.add(at(37, 1) + off, buf, 0.3 * v * max(0.0, 1.0 - off / 5.0), -0.1)

    # ---- kanun sunrise arpeggios (boot menu) and the bar-style reveals
    sunrise = (["F3", "C4", "F4", "A4", "C5", "F5", "A5", "C6"]
               + ["D4", "A4", "D5", "F5", "A5", "D6", "A5", "F5"])
    for k, note in enumerate(sunrise):
        t = at(7) + k * 0.5 * BEAT
        b = pluck(hz(note), 0.6, ring=0.9, t60=1.8, bright=0, pick=0.2, seed=900 + k)
        kan.add(t, b, (0.10 + 0.12 * k / len(sunrise)), -0.5 + k / len(sunrise))
    for k, note in enumerate(["D4", "F4", "G4", "A4", "C5", "D5"]):
        t = at(27, 1) + k * 0.5 * BEAT
        b = pluck(hz(note), 0.5, ring=0.8, t60=1.6, bright=0, pick=0.2, seed=950 + k)
        kan.add(t, b, 0.22, -0.6 + 0.24 * k)
        b2 = pluck(hz(note) / 2, 0.5, ring=0.6, t60=1.8, bright=2, seed=970 + k)
        oud.add(t, b2, 0.18, -0.2)

    # ---- percussion: maqsum  D T - T D - T -  (+ riq on the off-beats)
    d_full, t_hi, t_lo, r_jg = dum(), tak(), tak(seed=4, tone=1050.0), riq()
    ghost = tak(0.35, seed=8, tone=1500.0)

    def maqsum_bar(bar, vel=1.0, fill=False):
        b = at(bar)
        perc.add(b + 0 * BEAT, d_full, 0.55 * vel, -0.05)
        perc.add(b + 0.5 * BEAT, t_hi, 0.32 * vel, 0.25)
        perc.add(b + 1.5 * BEAT, t_lo, 0.30 * vel, 0.25)
        perc.add(b + 2 * BEAT, d_full, 0.48 * vel, -0.05)
        perc.add(b + 3 * BEAT, t_hi, 0.32 * vel, 0.25)
        for k in range(8):
            perc.add(b + k * 0.5 * BEAT + 0.25 * BEAT, r_jg, 0.20 * vel, -0.35)
        perc.add(b + 3.5 * BEAT, ghost, 0.5 * vel, 0.3)
        if fill:
            for k in range(6):
                perc.add(b + 2.5 * BEAT + k * 0.25 * BEAT, t_hi if k % 2 else t_lo,
                         (0.18 + 0.04 * k) * vel, 0.2 - 0.08 * k)

    for bar in range(12, 30):
        maqsum_bar(bar, 0.8 if bar == 12 else 1.0, fill=bar in (19, 22, 29))
    for bar in range(33, 37):
        maqsum_bar(bar, 1.05, fill=bar == 36)
    for bar in (9, 10, 11):
        perc.add(at(bar), d_full, 0.26, 0.0)
    for bar in (30, 31, 32):
        perc.add(at(bar), d_full, 0.34, 0.0)
        perc.add(at(bar, 2), d_full, 0.22, 0.0)
        for k in range(4):
            perc.add(at(bar, k + 0.5), r_jg, 0.12, -0.35)
    perc.add(at(37), d_full, 0.75, 0.0)

    # ---- fx: chimes, swells, booms, the bird's take-off, key clicks
    rnd = random.Random(2026)
    chime_notes = ["D5", "F5", "G5", "A5", "C6", "D6"]

    def chimes(t0, t1, count, gain):
        for k in range(count):
            t = t0 + (t1 - t0) * (k + rnd.uniform(0.1, 0.9)) / count
            note = chime_notes[rnd.randrange(len(chime_notes))]
            fx.add(t, bell(hz(note), 2.6, seed=k), gain * rnd.uniform(0.6, 1.0), rnd.uniform(-0.8, 0.8))

    chimes(0.4, 9.4, 14, 0.07)
    chimes(15.2, 19.6, 4, 0.05)
    chimes(72.6, 79.6, 9, 0.06)
    chimes(90.5, 96.0, 6, 0.06)

    fx.add(at(5) - 1.6, noise_swell(1.6, seed=12), 0.22, 0.0)
    fx.add(at(5), boom(1.0), 0.55, 0.0)
    fx.add(at(37) - 1.6, noise_swell(1.6, seed=13), 0.24, 0.0)
    fx.add(at(37), boom(1.0), 0.6, 0.0)
    fx.add(at(12), boom(0.6, dur=2.0), 0.3, 0.0)

    # the bird turns at 26.0 s and flies off up and to the right
    w = whoosh(1.35)
    n = len(w)
    left = array("f", (w[i] * math.cos((i / n) * math.pi / 2) for i in range(n)))
    right = array("f", (w[i] * math.sin((i / n) * math.pi / 2) for i in range(n)))
    fx.add(26.2, left, 0.16, -1.0)
    fx.add(26.2, right, 0.16, 1.0)
    fx.add(26.6, noise_swell(0.9, seed=14), 0.12, 0.3)

    # colour change shimmers (bar 24 wipe, bar 26 iris)
    for t0 in (at(24), at(26)):
        for k, note in enumerate(["D5", "F5", "G5", "A5", "C6", "D6"]):
            fx.add(t0 + k * 0.07, bell(hz(note), 1.8, seed=40 + k), 0.06, -0.5 + 0.2 * k)

    # keys: Super, then the second key, for launcher / dashboard / overview / settings
    for t_key in (33.25, 38.25, 43.25, 47.75):
        fx.add(t_key - 0.2, click(0.8, seed=31), 0.22, 0.1)
        fx.add(t_key, click(1.0, seed=32), 0.26, 0.15)

    # ---- reverb impulse response (stereo, decorrelated, ~2.6 s)
    ir = Stem(SR, 2.8)
    rl, rr = random.Random(71), random.Random(72)
    lpl = lpr = 0.0
    for i in range(ir.n):
        t = i / SR
        env = math.exp(-t * 2.65) * (1.0 - math.exp(-t * 180.0))
        # darker as it decays
        k = 0.55 * math.exp(-t * 1.2) + 0.08
        lpl += k * (rl.uniform(-1, 1) - lpl)
        lpr += k * (rr.uniform(-1, 1) - lpr)
        ir.l[i] = lpl * env
        ir.r[i] = lpr * env

    pad.write(f"{OUT}/pad.wav", peak_target=0.5)
    oud.write(f"{OUT}/oud.wav", peak_target=0.7)
    kan.write(f"{OUT}/kanun.wav", peak_target=0.5)
    perc.write(f"{OUT}/perc.wav", peak_target=0.7)
    fx.write(f"{OUT}/fx.wav", peak_target=0.6)
    ir.write(f"{OUT}/ir.wav", peak_target=0.9)


if __name__ == "__main__":
    build()
