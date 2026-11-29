#!/usr/bin/env python3
"""Idle timers and lock theme from Settings > Lock.

  idle.py apply   write ~/.config/sunbird/hypridle.conf from config.json (lock.*),
                  restart hypridle (only when a timer or lock-on-sleep is on), and
                  write the lock theme for scripts/lock.sh.
Run on Save and at login.
"""
import json
import os
import subprocess

HOME = os.path.expanduser("~")
CONF = os.path.join(HOME, ".config/sunbird/hypridle.conf")
LOCK = os.path.join(HOME, ".config/quickshell/sunbird/scripts/lock.sh")
DPMS_ON = "hyprctl dispatch 'hl.dsp.dpms({ action = \"on\" })'"
DPMS_OFF = "hyprctl dispatch 'hl.dsp.dpms({ action = \"off\" })'"


def cfg():
    try:
        return json.load(open(os.path.join(HOME, ".config/sunbird/config.json"), encoding="utf-8")).get("lock") or {}
    except (OSError, ValueError):
        return {}


def apply():
    c = cfg()
    dim, lock, off, sleep = (int(c.get(k) or 0) for k in ("dimAfter", "lockAfter", "screenOffAfter", "sleepAfter"))
    lock_on_sleep = bool(c.get("lockOnSleep"))
    parts = ["# Written by Sunbird Settings > Lock (scripts/idle.py). Edits are overwritten.",
             "general {",
             "    lock_cmd = " + LOCK,
             "    before_sleep_cmd = " + ("loginctl lock-session" if lock_on_sleep else "true"),
             "    after_sleep_cmd = " + DPMS_ON,
             "    ignore_dbus_inhibit = false",
             "}"]
    if dim:
        parts += ["listener {", "    timeout = %d" % dim, "    on-timeout = brightnessctl -s set 10%",
                  "    on-resume = brightnessctl -r", "}"]
    if lock:
        parts += ["listener {", "    timeout = %d" % lock, "    on-timeout = loginctl lock-session", "}"]
    if off:
        parts += ["listener {", "    timeout = %d" % off, "    on-timeout = " + DPMS_OFF,
                  "    on-resume = " + DPMS_ON + " && brightnessctl -r", "}"]
    if sleep:
        parts += ["listener {", "    timeout = %d" % sleep, "    on-timeout = systemctl suspend", "}"]
    os.makedirs(os.path.dirname(CONF), exist_ok=True)
    open(CONF, "w", encoding="utf-8").write("\n".join(parts) + "\n")

    subprocess.run(["pkill", "-x", "hypridle"], capture_output=True)
    if dim or lock or off or sleep or lock_on_sleep:
        subprocess.Popen(["hypridle", "-c", CONF], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL,
                         start_new_session=True)

    theme = c.get("theme") or "sword"
    qy = os.path.join(HOME, ".config/qylock/theme")
    os.makedirs(os.path.dirname(qy), exist_ok=True)
    open(qy, "w", encoding="utf-8").write(theme + "\n")
    return "ok"


if __name__ == "__main__":
    print(apply())
