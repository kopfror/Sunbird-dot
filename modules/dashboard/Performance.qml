import QtQuick
import QtQuick.Layouts
import Quickshell.Io
import qs.config
import qs.theme
import qs.services
import qs.components

// Dashboard "Performance" tab: one card per part, nothing mixed.
//   CPU      usage ring, temperature
//   GPU      usage ring, temperature, video memory (VRAM) used / total
//   Memory   RAM ring, used / total, swap (zram/zswap) used / total
//   Storage  disk ring for /, used / total
// Numbers are read only while this tab is shown.
RowLayout {
    id: root

    property bool active: true
    spacing: 12

    // GPU (nvidia-smi)
    property bool hasGpu: false
    property real gpuPerc: 0
    property real gpuTemp: 0
    property real vramUsed: 0     // MiB
    property real vramTotal: 0    // MiB
    property string gpuName: ""
    // Disk of / in bytes
    property real diskUsed: 0
    property real diskTotal: 0

    function size(bytes: real): string {
        const u = ["B", "KiB", "MiB", "GiB", "TiB"];
        let v = bytes, i = 0;
        while (v >= 1024 && i < u.length - 1) { v /= 1024; i++; }
        return (v >= 100 ? Math.round(v) : +v.toFixed(1)) + " " + u[i];
    }

    Component.onCompleted: if (root.active) SystemStats.acquire()
    Component.onDestruction: if (root.active) SystemStats.release()
    onActiveChanged: root.active ? SystemStats.acquire() : SystemStats.release()

    Timer {
        running: root.active
        interval: 2000
        repeat: true
        triggeredOnStart: true
        onTriggered: { gpuProc.running = true; diskProc.running = true }
    }
    Process {
        id: gpuProc
        command: ["sh", "-c", "command -v nvidia-smi >/dev/null && exec nvidia-smi --query-gpu=utilization.gpu,temperature.gpu,memory.used,memory.total,name --format=csv,noheader,nounits"]
        stdout: StdioCollector {
            onStreamFinished: {
                const p = this.text.trim().split(",").map(x => x.trim());
                if (p.length >= 5 && !isNaN(Number(p[0]))) {
                    root.hasGpu = true;
                    root.gpuPerc = Number(p[0]) / 100;
                    root.gpuTemp = Number(p[1]);
                    root.vramUsed = Number(p[2]);
                    root.vramTotal = Number(p[3]);
                    root.gpuName = p[4].replace(/^NVIDIA (GeForce )?/, "");
                }
            }
        }
    }
    Process {
        id: diskProc
        command: ["df", "-B1", "--output=used,size", "/"]
        stdout: StdioCollector {
            onStreamFinished: {
                const l = this.text.trim().split("\n").pop().trim().split(/\s+/).map(Number);
                if (l.length === 2 && l[1] > 0) { root.diskUsed = l[0]; root.diskTotal = l[1]; }
            }
        }
    }

    PartCard {
        icon: "memory"
        title: "CPU"
        value: SystemStats.cpu
        accent: Theme.primary
        centre: Math.round(SystemStats.cpu * 100) + "%"
        under: "usage"
        lines: [
            ["Temperature", SystemStats.hasTemp ? Math.round(SystemStats.cpuTemp) + "°C" : "—"]
        ]
    }

    PartCard {
        icon: "developer_board"
        title: root.gpuName || "GPU"
        value: root.gpuPerc
        accent: Theme.secondary
        centre: root.hasGpu ? Math.round(root.gpuPerc * 100) + "%" : "—"
        under: "usage"
        lines: [
            ["Temperature", root.hasGpu ? Math.round(root.gpuTemp) + "°C" : "—"],
            ["Video memory", root.hasGpu ? root.size(root.vramUsed * 1048576) + " / " + root.size(root.vramTotal * 1048576) : "—"]
        ]
    }

    PartCard {
        icon: "memory_alt"
        title: "Memory"
        value: SystemStats.memPercent
        accent: Theme.tertiary
        centre: Math.round(SystemStats.memPercent * 100) + "%"
        under: "RAM used"
        lines: [
            ["RAM", root.size(SystemStats.memUsed) + " / " + root.size(SystemStats.memTotal)],
            ["Swap (zram)", SystemStats.swapTotal > 0 ? root.size(SystemStats.swapUsed) + " / " + root.size(SystemStats.swapTotal) : "off"]
        ]
    }

    PartCard {
        icon: "hard_disk"
        title: "Storage"
        value: root.diskTotal > 0 ? root.diskUsed / root.diskTotal : 0
        accent: Theme.primary
        centre: root.diskTotal > 0 ? Math.round(root.diskUsed / root.diskTotal * 100) + "%" : "—"
        under: "disk used"
        lines: [
            ["Used", root.size(root.diskUsed) + " / " + root.size(root.diskTotal)]
        ]
    }

    // One part: title, a ring with the main percentage, then labelled lines.
    component PartCard: Rectangle {
        id: card
        property string icon
        property string title
        property real value
        property color accent
        property string centre
        property string under
        property var lines: []

        Layout.preferredWidth: 200
        Layout.fillHeight: true
        implicitHeight: col.implicitHeight + 28
        radius: 22
        color: Theme.surfaceContainer

        ColumnLayout {
            id: col
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.margins: 14
            spacing: 10

            RowLayout {
                spacing: 8
                MaterialIcon { icon: card.icon; size: 20; color: card.accent }
                StyledText {
                    Layout.fillWidth: true
                    text: card.title
                    color: Theme.onSurface
                    font.pixelSize: 14
                    font.weight: Font.DemiBold
                    elide: Text.ElideRight
                }
            }

            Item {
                Layout.alignment: Qt.AlignHCenter
                implicitWidth: 120
                implicitHeight: 120
                CircularProgress {
                    anchors.fill: parent
                    strokeWidth: 10
                    value: card.value
                    fgColour: card.accent
                    bgColour: Theme.alpha(card.accent, 0.18)
                }
                Column {
                    anchors.centerIn: parent
                    StyledText {
                        anchors.horizontalCenter: parent.horizontalCenter
                        text: card.centre
                        color: Theme.onSurface
                        font.pixelSize: 26
                        font.weight: Font.DemiBold
                    }
                    StyledText {
                        anchors.horizontalCenter: parent.horizontalCenter
                        text: card.under
                        color: Theme.onSurfaceVariant
                        font.pixelSize: 11
                    }
                }
            }

            Repeater {
                model: card.lines
                RowLayout {
                    required property var modelData
                    Layout.fillWidth: true
                    StyledText {
                        text: modelData[0]
                        color: Theme.onSurfaceVariant
                        font.pixelSize: 12
                    }
                    Item { Layout.fillWidth: true }
                    StyledText {
                        text: modelData[1]
                        color: Theme.onSurface
                        font.pixelSize: 12
                        font.weight: Font.Medium
                    }
                }
            }
        }
    }
}
