#!/usr/bin/env python3
"""Sunbird smart float: a window that is alone on its workspace floats, big and
centred (so it can be resized by its edges); as soon as a second window joins,
it goes back to normal tiling, side by side. Started at login (hypr/sunbird.lua).

App windows count whether they open tiled or floating (terminals, Sunbird
Settings, ...). Windows whose floating you change yourself (Super+Shift+V)
and small dialogs/pop-ups are left alone.
"""
import json
import os
import socket
import subprocess
import time

MARGIN = 20          # gap around the big floating window (logical px)
DEBOUNCE = 0.12      # seconds to wait for a burst of events to settle

managed = set()      # addresses this script floated
ours = {}            # address -> time of our last float change (to tell ours from yours)
user_choice = set()  # addresses whose floating you changed yourself: never touched again


def hypr(*args):
    try:
        return json.loads(subprocess.check_output(["hyprctl", "-j", *args], text=True))
    except Exception:
        return []


def dispatch(expr):
    subprocess.run(["hyprctl", "dispatch", expr], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)


def set_float(addr, on):
    ours[addr] = time.time()
    dispatch('hl.dsp.window.float({ action = "%s", window = "address:%s" })' % ("set" if on else "unset", addr))


def place_big(addr, mon):
    scale = mon.get("scale") or 1
    w = round(mon["width"] / scale)
    h = round(mon["height"] / scale)
    left, top, right, bottom = mon.get("reserved", [0, 0, 0, 0])
    x = mon["x"] + left + MARGIN
    y = mon["y"] + top + MARGIN
    ww = w - left - right - 2 * MARGIN
    hh = h - top - bottom - 2 * MARGIN
    dispatch('hl.dsp.window.resize({ x = %d, y = %d, relative = false, window = "address:%s" })' % (ww, hh, addr))
    dispatch('hl.dsp.window.move({ x = %d, y = %d, relative = false, window = "address:%s" })' % (x, y, addr))


def is_big(c, mon):
    scale = mon.get("scale") or 1
    w = mon["width"] / scale
    h = mon["height"] / scale
    cw, ch = c.get("size", [0, 0])
    return cw >= 0.45 * w and ch >= 0.45 * h


def reconcile():
    clients = hypr("clients")
    monitors = {m["id"]: m for m in hypr("monitors")}
    present = {c["address"] for c in clients}
    managed.intersection_update(present)
    user_choice.intersection_update(present)

    by_ws = {}
    for c in clients:
        ws = c.get("workspace", {})
        if ws.get("id", -1) <= 0 or not c.get("mapped") or c.get("hidden"):
            continue
        if c.get("fullscreen") or c.get("pinned") or c.get("grouped"):
            continue
        if c["address"] in user_choice:
            continue
        # Count tiled windows, the ones we floated, and app windows that open
        # floating on their own (terminals, Sunbird Settings, ...). Small
        # floating windows are dialogs/pop-ups and do not count.
        if c.get("floating") and c["address"] not in managed:
            mon = monitors.get(c.get("monitor"))
            if not mon or not is_big(c, mon):
                continue
        by_ws.setdefault(ws["id"], []).append(c)

    for wins in by_ws.values():
        if len(wins) == 1:
            c = wins[0]
            if not c.get("floating"):
                set_float(c["address"], True)
                managed.add(c["address"])
                mon = monitors.get(c.get("monitor"))
                if mon:
                    place_big(c["address"], mon)
        else:
            # Two or more app windows: all of them tile side by side.
            for c in wins:
                if c.get("floating"):
                    set_float(c["address"], False)
                    managed.discard(c["address"])


def main():
    sig = os.environ.get("HYPRLAND_INSTANCE_SIGNATURE")
    run = os.environ.get("XDG_RUNTIME_DIR", "/tmp")
    path = os.path.join(run, "hypr", sig or "", ".socket2.sock")
    sock = socket.socket(socket.AF_UNIX, socket.SOCK_STREAM)
    sock.connect(path)
    sock.settimeout(DEBOUNCE)
    reconcile()
    buf = b""
    dirty = False
    while True:
        try:
            data = sock.recv(4096)
            if not data:
                break
            buf += data
            while b"\n" in buf:
                line, buf = buf.split(b"\n", 1)
                ev, _, arg = line.decode(errors="replace").partition(">>")
                if ev in ("openwindow", "closewindow", "movewindow", "movewindowv2"):
                    dirty = True
                elif ev == "changefloatingmode":
                    addr = "0x" + arg.split(",")[0]
                    # A change we did not make in the last second is yours.
                    if time.time() - ours.get(addr, 0) > 1.0:
                        user_choice.add(addr)
                        managed.discard(addr)
                    dirty = True
        except socket.timeout:
            if dirty:
                dirty = False
                reconcile()


if __name__ == "__main__":
    main()
