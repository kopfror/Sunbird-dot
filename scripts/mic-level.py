#!/usr/bin/env python3
"""Print the microphone level (0.00 .. 1.00) about 12 times a second.

Used by the top bar's mic indicator (PrivacyIndicator.qml) so it glows while
you speak and dims when you are quiet. Runs ONLY while another app is using
the microphone; the shell starts and stops it. Its own capture stream is
named "Sunbird mic level" so the indicator ignores it.
"""
import array
import math
import subprocess
import sys

RATE = 16000
CHUNK = RATE // 12          # samples per reading

proc = subprocess.Popen(
    ["pw-record", "--format", "s16", "--rate", str(RATE), "--channels", "1",
     "--properties", '{"application.name":"Sunbird mic level","node.name":"sunbird-mic-level"}', "-"],
    stdout=subprocess.PIPE, stderr=subprocess.DEVNULL)

level = 0.0
# pw-record writes a Sun .au stream to stdout: a 24-byte header, then
# big-endian 16-bit samples.
proc.stdout.read(24)
swap = sys.byteorder == "little"
try:
    while True:
        data = proc.stdout.read(CHUNK * 2)
        if not data:
            break
        samples = array.array("h", data[: len(data) // 2 * 2])
        if swap:
            samples.byteswap()
        if not samples:
            continue
        rms = math.sqrt(sum(s * s for s in samples) / len(samples)) / 32768.0
        # Speech sits around 0.01..0.2 RMS: map with a soft curve, then smooth
        # (fast attack, slower release) so the glow breathes instead of flickers.
        target = min(1.0, max(0.0, (math.log10(rms + 1e-6) + 3.2) / 2.2))
        level = target if target > level else level * 0.75 + target * 0.25
        sys.stdout.write(f"{level:.2f}\n")
        sys.stdout.flush()
except (BrokenPipeError, KeyboardInterrupt):
    pass
finally:
    proc.terminate()
