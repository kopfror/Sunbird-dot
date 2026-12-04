#!/usr/bin/env python3
"""Blue Line's on-screen character: Roamies' web front end in a see-through layer.

Shows modules/assistant/companion/web/desktop.html (Roamies by Ken Kai, AGPL-3.0,
run as it is) in a WebKitGTK view on a wlr-layer-shell surface over the whole
monitor the pointer is on, and plays the part of Roamies' Tauri shell for it:

  - the pointer: read from Hyprland ~60 times a second -> __roamiePtr(x, y)
  - clicks pass through everywhere except the areas the page reports
    (set_hit_rects: the bubble, the ask box, cards)
  - the keyboard is taken only while the page has a field open (set_typing)
  - stdin: one JSON message per line from Blue Line (modules/assistant/Companion.qml)
    -> __roamieHost(msg); {"host": "quit"} ends it
  - stdout: what the page sends to the brain (sidecar_send), one JSON line each

Needs gtk4-layer-shell (loaded before libwayland: this script re-runs itself with
LD_PRELOAD), python-gobject, python-cairo and webkitgtk-6.0.
--window: a normal window instead of the layer (for testing).
"""

import json
import os
import select
import struct
import threading
import socket
import sys
import time

LAYER_LIB = "/usr/lib/libgtk4-layer-shell.so"
TEST_WINDOW = "--window" in sys.argv
if not TEST_WINDOW and os.path.exists(LAYER_LIB) and LAYER_LIB not in os.environ.get("LD_PRELOAD", ""):
    os.environ["LD_PRELOAD"] = (LAYER_LIB + " " + os.environ.get("LD_PRELOAD", "")).strip()
    os.execv(sys.executable, [sys.executable] + sys.argv)

import gi  # noqa: E402

gi.require_version("Gtk", "4.0")
gi.require_version("Gdk", "4.0")
gi.require_version("WebKit", "6.0")
from gi.repository import Gdk, GLib, Gtk, WebKit  # noqa: E402

LayerShell = None
if not TEST_WINDOW:
    try:
        gi.require_version("Gtk4LayerShell", "1.0")
        from gi.repository import Gtk4LayerShell as LayerShell  # noqa: E402
    except (ValueError, ImportError):
        print("blueline-overlay: gtk4-layer-shell is not installed (sudo pacman -S gtk4-layer-shell)",
              file=sys.stderr)
        sys.exit(3)
try:
    import cairo  # noqa: E402
except ImportError:
    cairo = None
    if not TEST_WINDOW:
        # Without it the see-through layer would catch every click on the screen: never start like that.
        print("blueline-overlay: python-cairo is not installed (sudo pacman -S python-cairo)", file=sys.stderr)
        sys.exit(3)

HERE = os.path.dirname(os.path.abspath(__file__))
PAGE = os.path.join(os.path.dirname(HERE), "modules", "assistant", "companion", "web", "desktop.html")
HYPR = os.path.join(os.environ.get("XDG_RUNTIME_DIR", "/run/user/%d" % os.getuid()), "hypr",
                    os.environ.get("HYPRLAND_INSTANCE_SIGNATURE", ""), ".socket.sock")


def hypr(cmd):
    """One request to Hyprland's socket (j/... answers JSON)."""
    try:
        s = socket.socket(socket.AF_UNIX, socket.SOCK_STREAM)
        s.settimeout(0.5)
        s.connect(HYPR)
        s.sendall(cmd.encode())
        data = b""
        while True:
            chunk = s.recv(65536)
            if not chunk:
                break
            data += chunk
        s.close()
        return json.loads(data or b"null")
    except (OSError, ValueError):
        return None


def out(msg):
    sys.stdout.write(json.dumps(msg, ensure_ascii=False) + "\n")
    sys.stdout.flush()


class Overlay:
    def __init__(self, app):
        self.app = app
        self.ready = False
        self.queue = []                 # messages for the page before it has loaded
        self.monitors = []              # Hyprland's, refreshed every 2 s
        self.mon = None                 # the one the layer is on
        self.last_ptr = None
        self.away = None             # [screen name, since, last asked]: the pointer on another screen
        self.typing = False
        self.dragging = False           # Blue Line held with the mouse: it may be thrown to another screen
        self.drag_since = 0.0
        self.rects = []

        self.win = Gtk.Window(application=app, title="Blue Line overlay")
        self.win.set_decorated(False)       # no client-side frame: GTK then leaves the input region to us
        css = Gtk.CssProvider()
        css.load_from_string("window, window.background { background: transparent; }")
        Gtk.StyleContext.add_provider_for_display(Gdk.Display.get_default(), css,
                                                  Gtk.STYLE_PROVIDER_PRIORITY_APPLICATION)
        if LayerShell:
            LayerShell.init_for_window(self.win)
            LayerShell.set_namespace(self.win, "sunbird-blueline")
            LayerShell.set_layer(self.win, LayerShell.Layer.OVERLAY)
            for edge in (LayerShell.Edge.TOP, LayerShell.Edge.BOTTOM, LayerShell.Edge.LEFT, LayerShell.Edge.RIGHT):
                LayerShell.set_anchor(self.win, edge, True)
            LayerShell.set_exclusive_zone(self.win, -1)
            LayerShell.set_keyboard_mode(self.win, LayerShell.KeyboardMode.NONE)
        else:
            self.win.set_default_size(1280, 800)

        ucm = WebKit.UserContentManager()
        ucm.register_script_message_handler("sunbird", None)
        ucm.connect("script-message-received::sunbird", self.on_page_message)
        self.view = WebKit.WebView(user_content_manager=ucm)
        st = self.view.get_settings()
        st.set_allow_file_access_from_file_urls(True)
        st.set_allow_universal_access_from_file_urls(True)
        st.set_media_playback_requires_user_gesture(False)
        st.set_enable_developer_extras(True)
        try:
            st.set_hardware_acceleration_policy(WebKit.HardwareAccelerationPolicy.ALWAYS)
        except (AttributeError, TypeError):
            pass
        rgba = Gdk.RGBA()
        rgba.parse("rgba(0,0,0,0)")
        self.view.set_background_color(rgba)
        self.view.connect("load-changed", self.on_load)
        self.win.set_child(self.view)

        self.refresh_monitors()
        self.place()
        self.view.load_uri("file://" + PAGE)
        # Click-through from the very first frame (empty input region), and again whenever GTK
        # (re)makes the surface or its size changes, in case it resets the region.
        self.win.connect("realize", lambda *_: self.apply_input_region())
        self.win.connect("map", lambda *_: self.apply_input_region())
        self.win.connect("notify::default-width", lambda *_: self.apply_input_region())
        self.win.present()
        GLib.timeout_add(1000, lambda: (self.apply_input_region(), True)[1])

        GLib.timeout_add(16, self.tick_pointer)
        threading.Thread(target=self.watch_clicks, daemon=True).start()
        GLib.timeout_add(2000, self.tick_monitors)
        GLib.timeout_add(500, self.tick_window)
        ch = GLib.IOChannel.unix_new(sys.stdin.fileno())
        ch.set_encoding(None)
        GLib.io_add_watch(ch, GLib.PRIORITY_DEFAULT, GLib.IOCondition.IN | GLib.IOCondition.HUP, self.on_stdin)

    # ---- monitors and the pointer -------------------------------------------------
    def refresh_monitors(self):
        mons = hypr("j/monitors")
        if isinstance(mons, list) and mons:
            self.monitors = mons

    def tick_monitors(self):
        self.refresh_monitors()
        if TEST_WINDOW:     # a normal window: the pointer is read relative to where the window is
            for c in hypr("j/clients") or []:
                if c.get("title") == "Blue Line overlay":
                    self.mon = {"name": "test", "x": c["at"][0], "y": c["at"][1], "width": c["size"][0],
                                "height": c["size"][1], "scale": 1, "reserved": [0, 0, 0, 0]}
                    self.send_safe()
        return True

    def monitor_at(self, x, y):
        for m in self.monitors:
            w, h = m["width"] / m["scale"], m["height"] / m["scale"]
            if m["x"] <= x < m["x"] + w and m["y"] <= y < m["y"] + h:
                return m
        return None

    def place(self, mon=None):
        """Puts the layer on the monitor with the pointer (or `mon`)."""
        if mon is None:
            p = hypr("j/cursorpos") or {}
            mon = self.monitor_at(p.get("x", 0), p.get("y", 0)) or next(
                (m for m in self.monitors if m.get("focused")), self.monitors[0] if self.monitors else None)
        if not mon:
            return
        if LayerShell:
            disp = Gdk.Display.get_default()
            mlist = disp.get_monitors()
            for i in range(mlist.get_n_items()):
                g = mlist.get_item(i)
                if g.get_connector() == mon["name"]:
                    LayerShell.set_monitor(self.win, g)
                    break
        self.mon = mon
        self.last_ptr = None
        self.send_safe()

    def send_safe(self):
        m = self.mon
        if not m or not self.ready:
            return
        r = m.get("reserved") or [0, 0, 0, 0]     # Hyprland: left, top, right, bottom
        safe = {"left": r[0], "top": r[1], "right": r[2], "bottom": r[3], "ox": m["x"], "oy": m["y"]}
        self.js("window.__roamieSafe && window.__roamieSafe(%s)" % json.dumps(safe))

    def tick_pointer(self):
        if self.dragging and time.time() - self.drag_since > 20:
            # never held for good: let it go (a release that got lost)
            self.dragging = False
            self.js("document.getElementById('stage')?.dispatchEvent(new PointerEvent('pointercancel', {bubbles: true}))")
            self.apply_input_region()
        p = hypr("j/cursorpos")
        if not p or not self.ready:
            return True
        x, y = p["x"], p["y"]
        m = None if TEST_WINDOW else self.monitor_at(x, y)
        if m and self.mon and m["name"] != self.mon["name"]:
            # The pointer is on another screen. If Blue Line was being held, it is let go at the edge (the release
            # would happen on the other screen and never reach it, so it stayed stuck to the mouse). Otherwise it
            # follows the pointer there once it has stayed a moment (the user asked for that), but not while
            # something is drawn on this screen: the page answers "follow" only when nothing is.
            if self.dragging:
                self.dragging = False
                self.js("document.getElementById('stage')?.dispatchEvent(new PointerEvent('pointercancel', {bubbles: true}))")
                self.apply_input_region()
                self.away = None
                return True
            now = time.time()
            if not self.away or self.away[0] != m["name"]:
                self.away = [m["name"], now, 0]
            elif now - self.away[1] > 0.5 and now - self.away[2] > 1.5:
                self.away[2] = now
                self.js("(window.Roamie && Roamie.ink && Roamie.ink.busy) || window.webkit.messageHandlers.sunbird"
                        ".postMessage(JSON.stringify({cmd: 'follow', args: {mon: %s}}))" % json.dumps(m["name"]))
            return True
        self.away = None
        if not self.mon:
            return True
        lx, ly = x - self.mon["x"], y - self.mon["y"]
        if (lx, ly) != self.last_ptr:
            self.last_ptr = (lx, ly)
            self.js("window.__roamiePtr && window.__roamiePtr(%d, %d)" % (lx, ly))
        return True

    # ---- the user's clicks (a walkthrough step waits for the click on its target) -----
    def watch_clicks(self):
        """Mouse clicks and touchpad taps, read from /dev/input (the user is in the input group); each one goes to
        the page as Roamie.ink.click(x, y) where the pointer is, like Roamies' own helper does on a Mac. Without
        access it just stays quiet: walkthrough steps then go on by themselves after a while."""
        BTN_LEFT, BTN_TOUCH, EV_KEY, KEY_ESC = 0x110, 0x14a, 1, 1
        fds, pads, kbds = {}, set(), set()
        try:
            text = open("/proc/bus/input/devices").read()
        except OSError:
            return
        for block in text.split("\n\n"):
            handlers = next((l for l in block.splitlines() if l.startswith("H: Handlers=")), "")
            ev = next((h for h in handlers.split() if h.startswith("event")), None)
            kbd = "kbd" in handlers and "EV=12001" in block      # a real keyboard (only Esc is looked at)
            if not ev or ("mouse" not in handlers and not kbd):
                continue
            try:
                fd = os.open("/dev/input/" + ev, os.O_RDONLY | os.O_NONBLOCK)
            except OSError:
                continue
            fds[fd] = ev
            if kbd and "mouse" not in handlers:
                kbds.add(fd)
            if "touchpad" in block.lower():
                pads.add(fd)
        if not fds:
            return
        size = struct.calcsize("llHHi")
        touch_at = {}
        while True:
            ready, _, _ = select.select(list(fds), [], [], 5)
            for fd in ready:
                try:
                    data = os.read(fd, size * 64)
                except OSError:
                    continue
                for i in range(0, len(data) - size + 1, size):
                    _, _, typ, code, value = struct.unpack("llHHi", data[i:i + size])
                    if typ != EV_KEY:
                        continue
                    if fd in kbds:
                        if code == KEY_ESC and value == 1:
                            GLib.idle_add(self.on_esc)
                        continue
                    if code == BTN_LEFT and value == 1:
                        GLib.idle_add(self.on_click)
                    elif code == BTN_TOUCH and fd in pads:      # a quick tap on the touchpad is a click too
                        if value == 1:
                            touch_at[fd] = time.time()
                        elif value == 0 and time.time() - touch_at.pop(fd, 0) < 0.22:
                            GLib.idle_add(self.on_click)

    def on_esc(self):
        """Esc takes a drawing away, like Roamies (only then: Esc in other apps does nothing else here)."""
        self.js("window.Roamie && Roamie.ink && Roamie.ink.busy && window.__roamieHost"
                " && window.__roamieHost({kind: 'esc'})")
        return False

    def tick_window(self):
        """Another window came to the front: the drawing was about the old one, so it fades (Roamies' ink_stale).
        Not while it is still playing (a walkthrough step's click may open a window)."""
        w = hypr("j/activewindow") or {}
        addr = w.get("address")
        if addr != getattr(self, "front", None):
            if getattr(self, "front", None) is not None:
                self.js("window.Roamie && Roamie.ink && Roamie.ink.busy && !Roamie.ink.playing && Roamie.ink.stale()")
            self.front = addr
        return True

    def tick_listen(self):
        w = getattr(self, "listen_wait", None)
        if not w:
            return False
        if time.time() - w[0] > 180:            # never finished (stopped, or the voice failed): give up
            self.listen_wait = None
            return False
        if time.time() - w[0] < 1.2:            # the last sounds may still be on their way to the page
            return True
        # Quiet for two checks in a row (0.6 s), so the mic doesn't catch the end of its own voice.
        self.js("(window.Roamie && Roamie.voiceOut && Roamie.voiceOut.finished(%s) && !(Roamie.ink && Roamie.ink.playing))"
                " ? (window.__sbQuiet = (window.__sbQuiet || 0) + 1) >= 2 && !(window.__sbQuiet = 0)"
                " && window.webkit.messageHandlers.sunbird.postMessage(JSON.stringify({cmd: 'listen_now'}))"
                " : (window.__sbQuiet = 0)" % json.dumps(w[1] or None))
        return True

    def on_click(self):
        p = hypr("j/cursorpos")
        if p and self.mon and self.ready:
            m = self.monitor_at(p["x"], p["y"])
            if m and m["name"] == self.mon["name"]:
                self.js("window.Roamie && Roamie.ink && Roamie.ink.click(%d, %d)"
                        % (p["x"] - self.mon["x"], p["y"] - self.mon["y"]))
        return False

    # ---- the page ------------------------------------------------------------------
    def js(self, code):
        self.view.evaluate_javascript(code, -1, None, None, None, None, None)

    def on_load(self, view, event):
        if event == WebKit.LoadEvent.FINISHED:
            self.ready = True
            self.send_safe()
            for m in self.queue:
                self.to_page(m)
            self.queue = []
            out({"type": "overlay_ready"})

    def to_page(self, msg):
        if not self.ready:
            self.queue.append(msg)
            return
        self.js("window.__roamieHost && window.__roamieHost(%s)" % json.dumps(msg, ensure_ascii=False))

    def on_page_message(self, ucm, value):
        try:
            m = json.loads(value.to_string())
        except (ValueError, AttributeError):
            return
        cmd, args = m.get("cmd"), m.get("args") or {}
        if cmd == "set_hit_rects":
            r = args.get("rects") or []
            self.rects = [r[i:i + 4] for i in range(0, len(r) - 3, 4)]
            self.apply_input_region()
        elif cmd == "drag":
            # While it is held, the whole screen takes the pointer, so letting go is always seen
            # (let go over a click-through spot, the release went to the app below and it stayed stuck).
            self.dragging = bool(args.get("on"))
            self.drag_since = time.time()
            self.apply_input_region()
        elif cmd == "set_typing":
            self.set_typing(bool(args.get("on")))
        elif cmd == "sidecar_send":
            out(args.get("msg") or {})
        elif cmd == "listen_now":
            if getattr(self, "listen_wait", None):
                self.listen_wait = None
                out({"type": "listen_now"})
        elif cmd == "follow":
            p = hypr("j/cursorpos") or {}
            m = self.monitor_at(p.get("x", 0), p.get("y", 0))
            if m and m["name"] == args.get("mon") and self.mon and m["name"] != self.mon["name"]:
                self.place(m)
                self.away = None
        elif cmd == "log":
            print("page:", args.get("level"), args.get("msg"), file=sys.stderr)

    def apply_input_region(self):
        if not cairo or not LayerShell:
            return
        surf = self.win.get_surface()
        if not surf:
            return
        if self.dragging:
            a = self.win.get_allocation()
            rects = [cairo.RectangleInt(0, 0, max(1, a.width), max(1, a.height))]
        else:
            rects = [cairo.RectangleInt(int(x), int(y), max(1, int(w)), max(1, int(h))) for x, y, w, h in self.rects]
        surf.set_input_region(cairo.Region(rects))

    def set_typing(self, on):
        self.typing = on
        if LayerShell:
            LayerShell.set_keyboard_mode(self.win, LayerShell.KeyboardMode.EXCLUSIVE if on
                                         else LayerShell.KeyboardMode.NONE)
        if on:
            self.view.grab_focus()

    # ---- Blue Line ------------------------------------------------------------------
    def on_stdin(self, ch, cond):
        if cond & GLib.IOCondition.HUP:
            self.app.quit()
            return False
        try:
            status, line, _, _ = ch.read_line()
        except GLib.Error:
            return True
        if status == GLib.IOStatus.EOF:
            self.app.quit()
            return False
        if not line:
            return True
        try:
            msg = json.loads(line if isinstance(line, str) else line.decode("utf-8", "replace"))
        except ValueError:
            return True
        if msg.get("host") == "quit":
            self.app.quit()
            return False
        if msg.get("host") == "listen_after":   # it asked something: open the mic once it has finished talking
            self.listen_wait = [time.time(), str(msg.get("rid") or "")]
            GLib.timeout_add(300, self.tick_listen)
            return True
        if msg.get("host") == "here":       # called (ask / talk): come to the screen the pointer is on
            p = hypr("j/cursorpos") or {}
            m = self.monitor_at(p.get("x", 0), p.get("y", 0))
            if m and self.mon and m["name"] != self.mon["name"]:
                self.place(m)
            return True
        self.to_page(msg)
        return True


def main():
    app = Gtk.Application(application_id="org.sunbird.BlueLineOverlay" + ("Test" if TEST_WINDOW else ""))
    app.connect("activate", lambda a: setattr(a, "overlay", Overlay(a)))
    app.run([sys.argv[0]])


if __name__ == "__main__":
    main()
