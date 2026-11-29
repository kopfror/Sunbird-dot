pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import qs.config

// CPU, memory and CPU temperature from /proc and /sys (no external tools).
//
// Sampling only runs while at least one consumer holds a reference:
//   SystemStatsRef {}                      // declarative, auto-released
//   SystemStats.acquire() / release()     // imperative
// Values keep their last sample when sampling stops.
Singleton {
    id: root

    readonly property bool sampling: _refs > 0
    readonly property int refCount: _refs

    // 0..1
    readonly property real cpu: _cpu
    // Bytes.
    readonly property real memTotal: _memTotal
    readonly property real memUsed: _memUsed
    readonly property real memPercent: _memTotal > 0 ? _memUsed / _memTotal : 0
    readonly property real swapTotal: _swapTotal
    readonly property real swapUsed: _swapUsed
    // Degrees Celsius; NaN when no CPU sensor was found.
    readonly property real cpuTemp: _temp
    readonly property bool hasTemp: _tempPath !== ""

    function acquire(): void {
        _refs++;
    }
    function release(): void {
        _refs = Math.max(0, _refs - 1);
    }

    function snapshot(): var {
        return {
            sampling: sampling,
            refCount: _refs,
            cpu: Math.round(_cpu * 1000) / 10,
            memUsedMiB: Math.round(_memUsed / 1048576),
            memTotalMiB: Math.round(_memTotal / 1048576),
            memPercent: Math.round(memPercent * 1000) / 10,
            swapUsedMiB: Math.round(_swapUsed / 1048576),
            cpuTemp: isNaN(_temp) ? null : Math.round(_temp * 10) / 10,
            tempSensor: _tempPath || null
        };
    }

    property int _refs: 0
    property real _cpu: 0
    property real _memTotal: 0
    property real _memUsed: 0
    property real _swapTotal: 0
    property real _swapUsed: 0
    property real _temp: NaN
    property string _tempPath: ""
    property var _prevCpu: null

    function _sample(): void {
        stat.reload();
        meminfo.reload();
        if (_tempPath)
            temp.reload();
    }

    Timer {
        interval: Config.services.statsIntervalMs
        repeat: true
        triggeredOnStart: true
        running: root.sampling
        onTriggered: root._sample()
    }

    FileView {
        id: stat

        path: "/proc/stat"
        onLoaded: {
            const f = text().split("\n", 1)[0].trim().split(/\s+/).slice(1).map(Number);
            // user nice system idle iowait irq softirq steal
            const idle = f[3] + (f[4] || 0);
            const total = f.slice(0, 8).reduce((a, b) => a + (b || 0), 0);
            const prev = root._prevCpu;
            if (prev && total > prev.total)
                root._cpu = 1 - (idle - prev.idle) / (total - prev.total);
            root._prevCpu = {
                idle: idle,
                total: total
            };
        }
    }

    FileView {
        id: meminfo

        path: "/proc/meminfo"
        onLoaded: {
            const kv = {};
            for (const line of text().split("\n")) {
                const m = line.match(/^(\w+):\s+(\d+)/);
                if (m)
                    kv[m[1]] = Number(m[2]) * 1024;
            }
            root._memTotal = kv.MemTotal ?? 0;
            root._memUsed = (kv.MemTotal ?? 0) - (kv.MemAvailable ?? 0);
            root._swapTotal = kv.SwapTotal ?? 0;
            root._swapUsed = (kv.SwapTotal ?? 0) - (kv.SwapFree ?? 0);
        }
    }

    FileView {
        id: temp

        path: root._tempPath
        printErrors: false
        onLoaded: root._temp = Number(text()) / 1000
    }

    // Find a CPU package sensor once at startup.
    Process {
        running: true
        command: ["sh", "-c", "for d in /sys/class/hwmon/hwmon*; do printf '%s %s\\n' \"$d\" \"$(cat \"$d/name\" 2>/dev/null)\"; done"]
        stdout: StdioCollector {
            onStreamFinished: {
                const preferred = ["coretemp", "k10temp", "zenpower", "cpu_thermal", "acpitz"];
                const rows = text.trim().split("\n").map(l => l.split(" "));
                for (const name of preferred) {
                    const row = rows.find(r => r[1] === name);
                    if (row) {
                        root._tempPath = `${row[0]}/temp1_input`;
                        return;
                    }
                }
            }
        }
    }
}
