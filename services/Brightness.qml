pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import qs.config

// Laptop backlight (CLI-backed: brightnessctl for discovery and writes,
// sysfs read for the current value).
//
// On machines without a backlight device `available` stays false and the
// setters are no-ops. External monitors (DDC/CI) are not handled here.
Singleton {
    id: root

    readonly property bool available: device !== ""
    // backlight device name, e.g. "intel_backlight"
    readonly property string device: _device
    // 0..1
    readonly property real value: _max > 0 ? _current / _max : 0
    readonly property int percent: Math.round(value * 100)
    readonly property real step: Config.services.brightnessStep

    // Sets brightness, 0..1. Values below 1 % are raised to 1 % so the panel
    // never goes fully dark.
    function set(v: real): void {
        if (!available)
            return;
        const pct = Math.max(1, Math.min(100, Math.round(v * 100)));
        _current = Math.round(pct / 100 * _max); // optimistic
        _pendingPct = pct;
        if (!setProc.running)
            _flush();
    }
    function change(delta: real): void {
        set(value + delta);
    }
    function refresh(): void {
        if (available)
            current.reload();
    }

    function snapshot(): var {
        return {
            available: available,
            device: device,
            percent: percent
        };
    }

    property string _device: ""
    property int _max: 0
    property int _current: 0
    property int _pendingPct: -1

    function _flush(): void {
        if (_pendingPct < 0)
            return;
        setProc.command = ["brightnessctl", "-q", "-d", _device, "set", `${_pendingPct}%`];
        _pendingPct = -1;
        setProc.running = true;
    }

    // `brightnessctl -l -m -c backlight` -> "name,backlight,cur,pct%,max" per device.
    Process {
        id: discover

        running: true
        command: ["brightnessctl", "-l", "-m", "-c", "backlight"]
        stdout: StdioCollector {
            onStreamFinished: {
                const line = text.split("\n").find(l => l.split(",")[1] === "backlight");
                if (!line)
                    return;
                const f = line.split(",");
                root._max = parseInt(f[4]) || 0;
                root._current = parseInt(f[2]) || 0;
                root._device = root._max > 0 ? f[0] : "";
            }
        }
        // brightnessctl exits non-zero when no device matches; that is fine.
        stderr: StdioCollector {}
    }

    Process {
        id: setProc

        stderr: StdioCollector {
            onStreamFinished: if (text.trim().length > 0)
                console.warn(`Brightness: ${text.trim()}`)
        }
        onExited: {
            if (root._pendingPct >= 0)
                root._flush();
            else
                current.reload();
        }
    }

    FileView {
        id: current

        path: root.available ? `/sys/class/backlight/${root._device}/brightness` : ""
        printErrors: false
        onLoaded: {
            const v = parseInt(text());
            if (!isNaN(v))
                root._current = v;
        }
    }

    // sysfs does not emit change notifications; poll (cheap file read) so
    // changes from hotkeys or hypridle show up.
    Timer {
        interval: 2000
        repeat: true
        running: root.available
        onTriggered: current.reload()
    }
}
