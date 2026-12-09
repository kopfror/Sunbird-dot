#!/usr/bin/env python3
"""Prefer the cable: while an Ethernet cable is connected, Wi-Fi is disconnected (the two on the same home network
made the connection jump: delays up to ~370 ms, where the cable alone stayed at 8-22 ms); when the cable is
unplugged, Wi-Fi connects again. Wi-Fi itself stays on (the radio), only its connection is dropped.

Settings > Network > Prefer the cable (config services.preferCable, on by default). Started at login from
hypr/sunbird.lua; follows `nmcli monitor`, re-reads the setting at each change. Never touches the radio or
any saved network."""

import json
import os
import subprocess
import time

CFG = os.path.join(os.environ.get("XDG_CONFIG_HOME") or os.path.expanduser("~/.config"), "sunbird", "config.json")


def wanted():
    try:
        return (json.load(open(CFG)).get("services") or {}).get("preferCable", True) is not False
    except (OSError, ValueError):
        return True


def devices():
    out = subprocess.run(["nmcli", "-t", "-f", "DEVICE,TYPE,STATE", "device"], capture_output=True, text=True,
                         timeout=10).stdout
    rows = [l.split(":") for l in out.splitlines() if l.count(":") >= 2]
    return [(d, t, s) for d, t, s in rows]


state = {"dropped": set()}       # Wi-Fi devices this script disconnected (only those are brought back)


def settle():
    devs = devices()
    cable = any(t == "ethernet" and s.startswith("connected") for _, t, s in devs)
    for dev, typ, st in devs:
        if typ != "wifi":
            continue
        if cable and wanted() and st.startswith("connected"):
            subprocess.run(["nmcli", "device", "disconnect", dev], capture_output=True, timeout=15)
            state["dropped"].add(dev)
        elif (not cable or not wanted()) and dev in state["dropped"] and st == "disconnected":
            subprocess.run(["nmcli", "device", "connect", dev], capture_output=True, timeout=30)
            state["dropped"].discard(dev)


def main():
    settle()
    while True:
        try:
            p = subprocess.Popen(["nmcli", "monitor"], stdout=subprocess.PIPE, text=True)
            for line in p.stdout:
                if "connected" in line or "disconnected" in line or "unavailable" in line:
                    time.sleep(1)
                    settle()
        except Exception:
            pass
        time.sleep(5)


if __name__ == "__main__":
    main()
