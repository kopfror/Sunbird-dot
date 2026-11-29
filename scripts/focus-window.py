#!/usr/bin/env python3
"""Focus a window by address, also when it is a hidden tab of a window group.

Used by Alt+Tab (modules/switcher) and Super+Tab (modules/overview).
Hyprland's focus does not switch a group to an inactive tab, so after focusing
we step through the group until the wanted window is the active one.

    focus-window.py 0x55861e9efde0
"""
import json
import subprocess
import sys
import time


def hypr(*args):
    try:
        return json.loads(subprocess.check_output(["hyprctl", "-j", *args], text=True))
    except Exception:
        return {}


def dispatch(expr):
    subprocess.run(["hyprctl", "dispatch", expr], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)


def focus(addr):
    client = next((c for c in hypr("clients") or [] if c.get("address") == addr), None)
    if client is None:
        return
    group = client.get("grouped") or []
    if len(group) < 2:
        dispatch('hl.dsp.focus({ window = "address:%s" })' % addr)
        return
    # Focus the group (its visible tab), then step to the wanted tab.
    visible = next((c["address"] for c in hypr("clients") or []
                    if c.get("address") in group and not c.get("hidden")), group[0])
    dispatch('hl.dsp.focus({ window = "address:%s" })' % visible)
    for _ in range(len(group)):
        if (hypr("activewindow") or {}).get("address") == addr:
            return
        dispatch("hl.dsp.group.next()")


def main():
    if len(sys.argv) != 2:
        sys.exit("usage: focus-window.py ADDRESS")
    addr = sys.argv[1] if sys.argv[1].startswith("0x") else "0x" + sys.argv[1]
    # The switcher/overview panel is closing at this moment; when it unmaps,
    # Hyprland gives focus back to the old window. Wait for that first, and
    # try once more if something still took focus back.
    time.sleep(0.2)
    for _ in range(2):
        focus(addr)
        time.sleep(0.1)
        if (hypr("activewindow") or {}).get("address") == addr:
            return


if __name__ == "__main__":
    main()
