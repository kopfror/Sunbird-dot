#!/usr/bin/env python3
"""Sunbird float clamp: keep floating windows at least 10 px inside the
monitor work area (monitor size minus Hyprland reserved insets).

Listens to Hyprland socket2 and polls floating window geometry (~4 Hz) only
while an eligible floating window is visible. Waits ~0.4 s of unchanged
geometry before clamping so active drags/resizes are never interrupted.
"""
import json
import os
import socket
import subprocess
import time

GAP = 10             # minimum gap from work-area edges (logical px)
POLL_INTERVAL = 0.25 # ~4 Hz polling while a floating window is visible
SETTLE_TIME = 0.4    # seconds geometry must be unchanged before clamping
MIN_W = 80           # ignore tiny windows (tooltips/menus)
MIN_H = 60

WAKE_EVENTS = {
    "openwindow",
    "closewindow",
    "movewindow",
    "movewindowv2",
    "changefloatingmode",
    "workspace",
    "workspacev2",
    "focusedmon",
    "focusedmonv2",
    "fullscreen",
    "pin",
    "monitoradded",
    "monitorremoved",
}


def hypr(*args):
    try:
        out = subprocess.check_output(
            ["hyprctl", "-j", *args],
            text=True,
            stderr=subprocess.DEVNULL,
        )
        return json.loads(out)
    except Exception:
        return []


def dispatch(expr):
    subprocess.run(
        ["hyprctl", "dispatch", expr],
        stdout=subprocess.DEVNULL,
        stderr=subprocess.DEVNULL,
    )


def work_area(mon):
    scale = mon.get("scale") or 1
    w = mon["width"]
    h = mon["height"]
    if mon.get("transform", 0) % 2 == 1:
        w, h = h, w
    lw = round(w / scale)
    lh = round(h / scale)
    left, top, right, bottom = mon.get("reserved", [0, 0, 0, 0])
    min_x = mon["x"] + left + GAP
    min_y = mon["y"] + top + GAP
    max_x = mon["x"] + lw - right - GAP
    max_y = mon["y"] + lh - bottom - GAP
    return min_x, min_y, max_x, max_y


def is_eligible(c, monitors):
    if not c.get("floating"):
        return False
    if not c.get("mapped") or c.get("hidden"):
        return False
    if c.get("fullscreen") or c.get("pinFullscreened") or c.get("pinned"):
        return False
    ws = c.get("workspace", {})
    ws_id = ws.get("id", -1)
    if ws_id <= 0 or ws.get("type") == "special" or str(ws.get("name", "")).startswith("special"):
        return False
    ww, wh = c.get("size", [0, 0])
    if ww < MIN_W or wh < MIN_H:
        return False
    mon = monitors.get(c.get("monitor"))
    if not mon or mon.get("disabled"):
        return False
    if mon.get("activeWorkspace", {}).get("id") != ws_id:
        return False
    return True


def clamp_window(c, mon):
    min_x, min_y, max_x, max_y = work_area(mon)
    avail_w = max_x - min_x
    avail_h = max_y - min_y
    if avail_w < MIN_W or avail_h < MIN_H:
        return False

    wx, wy = c.get("at", [0, 0])
    ww, wh = c.get("size", [0, 0])

    # Move first; if still too big, resize to fit.
    nx = max(min_x, min(wx, max_x - ww))
    ny = max(min_y, min(wy, max_y - wh))
    nw = min(ww, avail_w)
    nh = min(wh, avail_h)

    if (nx, ny) == (wx, wy) and (nw, nh) == (ww, wh):
        return False

    addr = c["address"]
    if (nx, ny) != (wx, wy):
        dispatch(
            'hl.dsp.window.move({ x = %d, y = %d, relative = false, window = "address:%s" })'
            % (nx, ny, addr)
        )
    if (nw, nh) != (ww, wh):
        dispatch(
            'hl.dsp.window.resize({ x = %d, y = %d, relative = false, window = "address:%s" })'
            % (nw, nh, addr)
        )
    return True


def poll_and_clamp(stable, last_corrected):
    clients = hypr("clients")
    monitors_list = hypr("monitors")
    if not isinstance(clients, list) or not isinstance(monitors_list, list):
        return False

    monitors = {m["id"]: m for m in monitors_list if "id" in m}
    now = time.monotonic()
    visible_addrs = set()

    for c in clients:
        if not is_eligible(c, monitors):
            continue
        addr = c["address"]
        visible_addrs.add(addr)
        geom = (c["at"][0], c["at"][1], c["size"][0], c["size"][1])

        prev = stable.get(addr)
        if prev is None or prev[0] != geom:
            stable[addr] = (geom, now)
            continue

        if now - prev[1] < SETTLE_TIME:
            continue
        if now - last_corrected.get(addr, 0.0) < SETTLE_TIME:
            continue

        if clamp_window(c, monitors[c["monitor"]]):
            last_corrected[addr] = now
            stable.pop(addr, None)

    for addr in list(stable):
        if addr not in visible_addrs:
            del stable[addr]
    for addr in list(last_corrected):
        if addr not in visible_addrs:
            del last_corrected[addr]

    return bool(visible_addrs)


def find_socket2():
    run = os.environ.get("XDG_RUNTIME_DIR", "/tmp")
    sig = os.environ.get("HYPRLAND_INSTANCE_SIGNATURE")
    if sig:
        candidate = os.path.join(run, "hypr", sig, ".socket2.sock")
        if os.path.exists(candidate):
            return candidate
    hypr_dir = os.path.join(run, "hypr")
    if os.path.isdir(hypr_dir):
        candidates = []
        for entry in os.listdir(hypr_dir):
            sock_path = os.path.join(hypr_dir, entry, ".socket2.sock")
            if os.path.exists(sock_path):
                candidates.append((os.path.getmtime(sock_path), sock_path))
        if candidates:
            candidates.sort(reverse=True)
            return candidates[0][1]
    return None


def run_loop():
    path = find_socket2()
    if not path:
        time.sleep(1.0)
        return

    sock = socket.socket(socket.AF_UNIX, socket.SOCK_STREAM)
    try:
        sock.connect(path)
        stable = {}
        last_corrected = {}
        active = poll_and_clamp(stable, last_corrected)
        last_poll = time.monotonic()
        sock.settimeout(POLL_INTERVAL if active else None)
        buf = b""

        while True:
            try:
                data = sock.recv(4096)
                if not data:
                    break
                buf += data
                wake = False
                while b"\n" in buf:
                    line, buf = buf.split(b"\n", 1)
                    ev, _, _ = line.decode(errors="replace").partition(">>")
                    if ev in WAKE_EVENTS:
                        wake = True

                now = time.monotonic()
                if (not active and wake) or (active and now - last_poll >= POLL_INTERVAL):
                    active = poll_and_clamp(stable, last_corrected)
                    last_poll = now
                    sock.settimeout(POLL_INTERVAL if active else None)
            except socket.timeout:
                active = poll_and_clamp(stable, last_corrected)
                last_poll = time.monotonic()
                sock.settimeout(POLL_INTERVAL if active else None)
    finally:
        try:
            sock.close()
        except OSError:
            pass


def main():
    while True:
        try:
            run_loop()
        except OSError:
            time.sleep(1.0)
        except Exception:
            time.sleep(1.0)


if __name__ == "__main__":
    main()
