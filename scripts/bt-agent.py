#!/usr/bin/env python3
"""Sunbird's Bluetooth pairing helper (a BlueZ agent), started at login from hypr/sunbird.lua.

Without an agent, pairing from Settings > Bluetooth fails for devices that ask for a code (phones, many
keyboards). This answers BlueZ and shows the code in a notification:
  - a phone shows a number: the same number is shown here; confirm it on the phone
  - a keyboard needs a code typed on it: a code is made up and shown; type it on the keyboard, then Enter
  - an already paired device asking to use a service is allowed
  - a new device asking to pair by itself is allowed only while the computer is visible (Discoverable)
Uses python-gobject (Gio), which Sunbird already needs."""
import random
import subprocess
import sys

from gi.repository import Gio, GLib

AGENT_PATH = "/org/sunbird/btagent"
XML = """
<node>
  <interface name="org.bluez.Agent1">
    <method name="Release"/>
    <method name="RequestPinCode"><arg type="o" direction="in"/><arg type="s" direction="out"/></method>
    <method name="DisplayPinCode"><arg type="o" direction="in"/><arg type="s" direction="in"/></method>
    <method name="RequestPasskey"><arg type="o" direction="in"/><arg type="u" direction="out"/></method>
    <method name="DisplayPasskey"><arg type="o" direction="in"/><arg type="u" direction="in"/><arg type="q" direction="in"/></method>
    <method name="RequestConfirmation"><arg type="o" direction="in"/><arg type="u" direction="in"/></method>
    <method name="RequestAuthorization"><arg type="o" direction="in"/></method>
    <method name="AuthorizeService"><arg type="o" direction="in"/><arg type="s" direction="in"/></method>
    <method name="Cancel"/>
  </interface>
</node>"""

bus = Gio.bus_get_sync(Gio.BusType.SYSTEM, None)


def prop(path, iface, name, default=None):
    try:
        v = bus.call_sync("org.bluez", path, "org.freedesktop.DBus.Properties", "Get",
                          GLib.Variant("(ss)", (iface, name)), GLib.VariantType("(v)"),
                          Gio.DBusCallFlags.NONE, 3000, None)
        return v.unpack()[0]
    except GLib.Error:
        return default


def name_of(dev):
    return prop(dev, "org.bluez.Device1", "Alias") or prop(dev, "org.bluez.Device1", "Name") or "A device"


def notify(title, body):
    subprocess.Popen(["notify-send", "-a", "Bluetooth", "-i", "bluetooth", "-u", "critical", title, body])


def discoverable(dev):
    adapter = prop(dev, "org.bluez.Device1", "Adapter")
    return bool(adapter and prop(adapter, "org.bluez.Adapter1", "Discoverable", False))


def reject(inv, why="Rejected"):
    inv.return_dbus_error("org.bluez.Error.Rejected", why)


def on_call(_conn, _sender, _path, _iface, method, params, inv):
    a = params.unpack() if params is not None else ()
    if method == "RequestPinCode":
        pin = "%06d" % random.randint(0, 999999)
        notify("Pairing with " + name_of(a[0]), "Type " + pin + " on the device, then press Enter.")
        inv.return_value(GLib.Variant("(s)", (pin,)))
    elif method == "RequestPasskey":
        key = random.randint(0, 999999)
        notify("Pairing with " + name_of(a[0]), "Type %06d on the device, then press Enter." % key)
        inv.return_value(GLib.Variant("(u)", (key,)))
    elif method == "DisplayPinCode":
        notify("Pairing with " + name_of(a[0]), "Type " + a[1] + " on the device.")
        inv.return_value(None)
    elif method == "DisplayPasskey":
        notify("Pairing with " + name_of(a[0]), "Type %06d on the device." % a[1])
        inv.return_value(None)
    elif method == "RequestConfirmation":
        notify("Pairing with " + name_of(a[0]), "Code %06d. If the device shows the same code, accept it there." % a[1])
        inv.return_value(None)
    elif method == "RequestAuthorization":          # a new device pairing by itself, no code
        if discoverable(a[0]):
            inv.return_value(None)
        else:
            reject(inv, "Not discoverable")
    elif method == "AuthorizeService":              # a device using a service (audio, input...)
        if prop(a[0], "org.bluez.Device1", "Paired", False) or discoverable(a[0]):
            inv.return_value(None)
        else:
            reject(inv, "Not paired")
    else:                                           # Release, Cancel
        inv.return_value(None)


def register():
    try:
        for m, args in (("RegisterAgent", GLib.Variant("(os)", (AGENT_PATH, "KeyboardDisplay"))),
                        ("RequestDefaultAgent", GLib.Variant("(o)", (AGENT_PATH,)))):
            bus.call_sync("org.bluez", "/org/bluez", "org.bluez.AgentManager1", m, args, None,
                          Gio.DBusCallFlags.NONE, 5000, None)
        print("bt-agent: ready", flush=True)
    except GLib.Error as e:
        if "AlreadyExists" not in str(e):
            print("bt-agent: " + e.message, file=sys.stderr, flush=True)
    return False


node = Gio.DBusNodeInfo.new_for_xml(XML)
bus.register_object(AGENT_PATH, node.interfaces[0], on_call, None, None)
register()
# bluetoothd restarted (or started after us): register again
Gio.bus_watch_name_on_connection(bus, "org.bluez", Gio.BusNameWatcherFlags.NONE,
                                 lambda *_: GLib.timeout_add(500, register), None)
GLib.MainLoop().run()
