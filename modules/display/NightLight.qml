import QtQuick
import Quickshell
import Quickshell.Io
import qs.config
import qs.services

// Settings > Display > Night light: runs hyprsunset at the chosen warmth while
// enabled and inside the schedule window; stops it outside the window so the
// screen returns to normal.
//
// Uses Time (native SystemClock, minute precision) instead of a fixed Timer so
// schedule boundaries fire on the exact minute, survive suspend/resume, and
// take effect immediately whenever the setting or schedule changes.
Scope {
    id: root

    property bool installed: false
    property int _appliedTemp: -1
    property int _retries: 0

    // Optional override ("HH:MM") used only when QS_TESTING=1 via IPC.
    property int _testMinutes: -1

    readonly property int nowMinutes: _testMinutes >= 0 ? _testMinutes : (Time.hours * 60 + Time.minutes)

    function parseMinutes(tok: string): int {
        const s = String(tok || "").trim();
        const m = /^(\d{1,2})(?::(\d{2}))?$/.exec(s);
        if (!m)
            return -1;
        const h = Number(m[1]);
        const min = m[2] !== undefined ? Number(m[2]) : 0;
        if (h < 0 || h > 24 || min < 0 || min > 59 || (h === 24 && min > 0))
            return -1;
        return (h % 24) * 60 + min;
    }

    function checkSchedule(spec: string, mins: int): bool {
        const s = String(spec || "").trim().toLowerCase();
        if (s === "always")
            return true;
        const parts = s.split("-");
        if (parts.length !== 2)
            return false;
        const start = parseMinutes(parts[0]);
        const end = parseMinutes(parts[1]);
        if (start < 0 || end < 0)
            return false;
        if (start === end)
            return true;
        return start > end ? (mins >= start || mins < end) : (mins >= start && mins < end);
    }

    readonly property bool inSchedule: checkSchedule(Config.display.nightSchedule, nowMinutes)
    readonly property bool active: installed && Config.display.nightLight && inSchedule
    readonly property int temp: Math.max(1500, Math.min(6500, Math.round(Config.display.nightTemp)))

    function sync(): void {
        if (!root.active) {
            restartTimer.stop();
            retryTimer.stop();
            root._retries = 0;
            if (sunset.running)
                sunset.running = false;
            return;
        }
        if (sunset.running) {
            if (root._appliedTemp === root.temp)
                return;
            // Warmth changed while active: stop and restart after a short debounce.
            sunset.running = false;
            restartTimer.restart();
            return;
        }
        if (restartTimer.running)
            return;
        retryTimer.stop();
        sunset.command = ["hyprsunset", "-t", String(root.temp)];
        root._appliedTemp = root.temp;
        sunset.running = true;
    }

    onActiveChanged: {
        _retries = 0;
        sync();
    }

    onTempChanged: {
        if (!root.active)
            return;
        if (sunset.running)
            sunset.running = false;
        restartTimer.restart();
    }

    Component.onCompleted: sync()

    Process {
        running: true
        command: ["sh", "-c", "command -v hyprsunset"]
        onExited: code => {
            root.installed = code === 0;
            root.sync();
        }
    }

    Timer {
        id: restartTimer
        interval: 300
        onTriggered: root.sync()
    }

    Timer {
        id: retryTimer
        interval: 2000
        onTriggered: root.sync()
    }

    Process {
        id: sunset
        command: ["hyprsunset", "-t", String(root.temp)]
        onExited: (code, status) => {
            root._appliedTemp = -1;
            if (root.active && !restartTimer.running && root._retries < 5) {
                root._retries += 1;
                retryTimer.restart();
            }
        }
    }

    IpcHandler {
        target: "nightlight"

        function status(): string {
            return JSON.stringify({
                installed: root.installed,
                enabled: Config.display.nightLight,
                schedule: Config.display.nightSchedule,
                temp: root.temp,
                nowMinutes: root.nowMinutes,
                inSchedule: root.inSchedule,
                active: root.active,
                running: sunset.running
            });
        }

        // Only enabled during isolated tests (QS_TESTING=1) to verify schedule transitions.
        function setTestTime(hhmm: string): string {
            if (Quickshell.env("QS_TESTING") !== "1")
                return "error: testing only";
            if (hhmm === "" || hhmm === "real") {
                root._testMinutes = -1;
                root.sync();
                return "ok";
            }
            const m = root.parseMinutes(hhmm);
            if (m < 0)
                return "error: invalid time";
            root._testMinutes = m;
            root.sync();
            return "ok";
        }
    }
}
