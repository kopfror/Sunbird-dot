import QtQuick 2.15
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import qs.services
import "../components"

ColumnLayout {
    id: root
    spacing: 16
    Layout.fillWidth: true

    property var settings: null

    SystemStatsRef {}

    // Live facts read from this machine when the page opens ("—" until known).
    property var info: ({})
    function fact(key) {
        return info[key] !== undefined && info[key] !== "" ? info[key] : "—";
    }
    function gib(bytes) {
        return (Number(bytes) / 1073741824).toFixed(1) + " GiB";
    }
    readonly property real diskUsed: Number(info.diskUsed || 0)
    readonly property real diskSize: Number(info.diskSize || 0)

    // Sunbird updates (scripts/sunbird-update.sh): checked quietly when the page opens; the button checks again
    // or installs. updateHint is the line under the button (a result shows for a few seconds).
    property string updateState: ""   // "" | uptodate | available | updated | error
    property string updateHint: ""
    property int updateBehind: 0
    property bool updateAsked: false  // the user clicked (the quiet check at page open shows nothing)
    function runUpdate(mode) {
        root.updateAsked = mode !== "quiet";
        root.updateHint = "";
        hintTimer.stop();
        updateProc.command = [Quickshell.env("HOME") + "/.config/quickshell/sunbird/scripts/sunbird-update.sh",
                              mode === "apply" ? "apply" : "check"];
        updateProc.running = true;
    }
    function showHint(text, ms) {
        root.updateHint = text;
        hintTimer.stop();
        if (ms > 0) {
            hintTimer.interval = ms;
            hintTimer.start();
        }
    }
    Component.onCompleted: runUpdate("quiet")

    Timer {
        id: hintTimer
        interval: 5000
        onTriggered: root.updateHint = ""
    }

    Process {
        id: updateProc
        stdout: StdioCollector {
            onStreamFinished: {
                const out = {};
                for (const line of text.split("\n")) {
                    const i = line.indexOf("=");
                    if (i > 0)
                        out[line.slice(0, i)] = line.slice(i + 1).trim();
                }
                root.updateBehind = Number(out.behind || 0);
                root.updateState = out.status || "error";
                if (root.updateState === "available")
                    root.showHint(root.updateBehind === 1 ? "1 new change" : root.updateBehind + " new changes", 0);
                else if (!root.updateAsked)
                    root.updateHint = "";
                else if (root.updateState === "uptodate")
                    root.showHint("You're on the latest version", 5000);
                else if (root.updateState === "updated") {
                    root.showHint("Updated. Sunbird is reloading", 5000);
                    infoProc.running = true;   // new build number
                } else
                    root.showHint(out.message || "The update check did not work", 8000);
            }
        }
    }

    Process {
        id: infoProc
        running: true
        command: ["sh", "-c",
            "printf 'hypr=%s\\n' \"$(hyprctl version -j 2>/dev/null | sed -n 's/.*\"version\": *\"\\([^\"]*\\)\".*/\\1/p' | head -1)\"; " +
            "printf 'cpu=%s\\n' \"$(lscpu | sed -n 's/^Model name: *//p' | head -1 | sed 's/(R)//g; s/(TM)//g')\"; " +
            "printf 'threads=%s\\n' \"$(nproc)\"; " +
            "printf 'cores=%s\\n' \"$(lscpu | awk -F: '/^Core\\(s\\) per socket/{c=$2} /^Socket\\(s\\)/{s=$2} END{gsub(/ /,\"\",c); gsub(/ /,\"\",s); print c*(s?s:1)}')\"; " +
            "printf 'maxmhz=%s\\n' \"$(lscpu | sed -n 's/^CPU max MHz: *//p' | head -1)\"; " +
            "if command -v nvidia-smi >/dev/null 2>&1; then printf 'gpu=%s\\n' \"$(nvidia-smi --query-gpu=name,memory.total --format=csv,noheader 2>/dev/null | head -1)\"; " +
            "else printf 'gpu=%s\\n' \"$(lspci 2>/dev/null | grep -iE 'vga|3d' | head -1 | sed 's/^[^:]*: *//')\"; fi; " +
            "df -B1 --output=used,size,source / | tail -1 | awk '{print \"diskUsed=\"$1; print \"diskSize=\"$2; print \"diskDev=\"$3}'; " +
            "printf 'build=%s\\n' \"$(git -C \"$HOME/.config/quickshell/sunbird\" rev-list --count HEAD 2>/dev/null)\"; " +
            "printf 'commit=%s\\n' \"$(git -C \"$HOME/.config/quickshell/sunbird\" rev-parse --short HEAD 2>/dev/null)\""]
        stdout: StdioCollector {
            onStreamFinished: {
                const out = {};
                for (const line of text.split("\n")) {
                    const i = line.indexOf("=");
                    if (i > 0)
                        out[line.slice(0, i)] = line.slice(i + 1).trim();
                }
                root.info = out;
            }
        }
    }

    Text {
        text: "About"
        font.family: "Inter"
        font.pixelSize: 16
        font.weight: Font.DemiBold
        color: Palette.text
        Layout.bottomMargin: 4
    }

    // ── Sunbird Banner ─────────────────────────
    Card {
        Item {
            Layout.fillWidth: true
            implicitHeight: bannerRow.implicitHeight + 32

            RowLayout {
                id: bannerRow
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                anchors.leftMargin: 16
                anchors.rightMargin: 16
                spacing: 16

                Rectangle {
                    width: 52
                    height: 52
                    radius: 14
                    color: Palette.page
                    border.width: 1
                    border.color: Palette.borderStrong

                    Icon {
                        anchors.centerIn: parent
                        name: "desktop_windows"
                        size: 28
                        color: Palette.accent
                    }
                }

                ColumnLayout {
                    spacing: 3
                    Layout.fillWidth: true

                    Text {
                        text: "Sunbird Desktop"
                        font.family: "Inter"
                        font.pixelSize: 18
                        font.weight: Font.DemiBold
                        color: Palette.text
                    }

                    Text {
                        text: (root.info.build ? "Build " + root.info.build + " · " + root.fact("commit") : "Build —") + " (Quickshell · Wayland)"
                        font.family: "Inter"
                        font.pixelSize: 12
                        color: Palette.muted
                    }

                    Text {
                        text: "By kopfror · Free software (GPL-3.0) · github.com/kopfror/Sunbird-dot"
                        font.family: "Inter"
                        font.pixelSize: 12
                        color: Palette.muted
                    }
                }

                // Update: always there. Grey "Check for updates" (click checks); white "Update" with a red dot when
                // a newer Sunbird is on GitHub (click installs). The result shows under it for a few seconds.
                ColumnLayout {
                    id: updateBox
                    spacing: 6
                    Layout.alignment: Qt.AlignVCenter
                    readonly property bool lit: root.updateState === "available"
                    readonly property bool busy: updateProc.running && root.updateAsked

                    Item {
                        id: updateBtn
                        implicitWidth: btnRow.implicitWidth + 28
                        implicitHeight: 34
                        Layout.alignment: Qt.AlignRight

                        Rectangle {
                            anchors.fill: parent
                            radius: 10
                            color: updateBox.lit
                                ? (updateArea.containsMouse ? Palette.buttonHover : Palette.accent)
                                : (updateArea.containsMouse && !updateBox.busy ? Palette.cardHover : Palette.page)
                            border.width: updateBox.lit ? 0 : 1
                            border.color: updateArea.containsMouse && !updateBox.busy ? Palette.borderHover : Palette.borderStrong
                            Behavior on color { ColorAnimation { duration: 150 } }
                        }

                        RowLayout {
                            id: btnRow
                            anchors.centerIn: parent
                            spacing: 6

                            Icon {
                                id: btnIcon
                                name: updateBox.busy ? "progress_activity" : (updateBox.lit ? "download" : "refresh")
                                size: 16
                                color: updateBox.lit ? Palette.accentText : Palette.muted
                                RotationAnimation on rotation {
                                    running: updateBox.busy
                                    from: 0; to: 360; duration: 900
                                    loops: Animation.Infinite
                                    onRunningChanged: if (!running) btnIcon.rotation = 0
                                }
                            }

                            Text {
                                text: updateBox.busy
                                    ? (updateProc.command[1] === "apply" ? "Updating…" : "Checking…")
                                    : (updateBox.lit ? "Update" : "Check for updates")
                                font.family: "Inter"
                                font.pixelSize: 12
                                font.weight: updateBox.lit ? Font.DemiBold : Font.Medium
                                color: updateBox.lit ? Palette.accentText : (updateArea.containsMouse ? Palette.text : Palette.muted)
                            }
                        }

                        // red dot: an update is waiting
                        Rectangle {
                            visible: updateBox.lit && !updateBox.busy
                            width: 10
                            height: 10
                            radius: 5
                            color: "#f87171"
                            border.width: 2
                            border.color: Palette.card
                            x: parent.width - 7
                            y: -3
                        }

                        MouseArea {
                            id: updateArea
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: updateBox.busy ? Qt.BusyCursor : Qt.PointingHandCursor
                            onClicked: {
                                if (!updateProc.running)
                                    root.runUpdate(updateBox.lit ? "apply" : "check");
                            }
                        }
                    }

                    // the result, under the button
                    Text {
                        Layout.alignment: Qt.AlignRight
                        Layout.preferredHeight: 14
                        Layout.maximumWidth: 260
                        horizontalAlignment: Text.AlignRight
                        text: root.updateHint
                        opacity: root.updateHint !== "" ? 1 : 0
                        Behavior on opacity { NumberAnimation { duration: 200 } }
                        elide: Text.ElideRight
                        font.family: "Inter"
                        font.pixelSize: 11
                        color: root.updateState === "error" ? "#f87171" : Palette.muted
                    }
                }
            }
        }
    }

    // ── Account (was the Profile page) ─────────
    SectionLabel {
        text: "Account"
        Layout.topMargin: 4
    }

    Card {
        SettingRow {
            icon: "person"
            title: "User"
            description: "Your account on this computer"
            Text {
                text: root.settings && root.settings.profileUser ? root.settings.profileUser : "—"
                font.family: "JetBrainsMono Nerd Font"
                font.pixelSize: 12
                color: Palette.text
            }
        }

        SettingRow {
            icon: "dns"
            id: hostRow
            title: "Computer name"
            description: hostRow.message !== "" ? hostRow.message : "On the network and Bluetooth. Type a new name, then Enter."
            showDivider: true
            property string message: ""
            readonly property string current: root.settings && root.settings.profileHostname ? root.settings.profileHostname : ""

            Process {
                id: hostSet
                stdout: StdioCollector {
                    onStreamFinished: {
                        const out = text.trim();
                        if (out.startsWith("error:") || out === "") {
                            hostRow.message = out ? out.slice(6).trim() : "Not renamed";
                            hostInput.text = hostRow.current;
                        } else {
                            hostRow.message = "Renamed";
                            if (root.settings)
                                root.settings.profileHostname = out;
                        }
                    }
                }
            }

            Rectangle {
                implicitWidth: 200
                implicitHeight: 32
                radius: 10
                color: hostInput.activeFocus ? Palette.cardHover : Palette.page
                border.width: 1
                border.color: hostInput.activeFocus ? Palette.borderFocus : Palette.borderStrong

                TextInput {
                    id: hostInput
                    anchors.fill: parent
                    anchors.leftMargin: 10
                    anchors.rightMargin: 10
                    verticalAlignment: TextInput.AlignVCenter
                    horizontalAlignment: TextInput.AlignRight
                    font.family: "JetBrainsMono Nerd Font"
                    font.pixelSize: 12
                    color: Palette.text
                    selectionColor: Palette.accent
                    selectedTextColor: Palette.accentText
                    selectByMouse: true
                    clip: true
                    maximumLength: 63
                    validator: RegularExpressionValidator { regularExpression: /[A-Za-z0-9-]*/ }

                    Binding on text {
                        value: hostRow.current
                        when: !hostInput.activeFocus && !hostSet.running
                    }

                    onAccepted: {
                        const n = hostInput.text.trim();
                        hostInput.focus = false;
                        if (n === "" || n === hostRow.current)
                            return;
                        hostRow.message = "Renaming… (asks for your password)";
                        hostSet.command = ["bash", Quickshell.shellDir + "/scripts/set-hostname.sh", n];
                        hostSet.running = true;
                    }
                }
            }
        }
    }

    // ── System Specifications ──────────────────
    SectionLabel {
        text: "System specifications"
        Layout.topMargin: 4
    }

    Card {
        SettingRow {
            icon: "computer"
            title: "Operating system"
            description: root.settings && root.settings.profileDistroVersion === "rolling" ? "Rolling release" : ("Version " + (root.settings ? root.settings.profileDistroVersion : "—"))
            Text {
                text: (root.settings && root.settings.profileDistro !== "—") ? root.settings.profileDistro : "—"
                font.family: "JetBrainsMono Nerd Font"
                font.pixelSize: 12
                color: Palette.text
            }
        }

        SettingRow {
            icon: "terminal"
            title: "Linux kernel"
            description: "Running kernel release"
            showDivider: true
            Text {
                text: (root.settings && root.settings.profileKernel !== "—") ? root.settings.profileKernel : "—"
                font.family: "JetBrainsMono Nerd Font"
                font.pixelSize: 12
                color: Palette.text
            }
        }

        SettingRow {
            icon: "grid_view"
            title: "Window manager"
            description: "Wayland dynamic tiling compositor"
            showDivider: true
            Text {
                text: "Hyprland " + root.fact("hypr") + (Hypr.usingLua ? " (Lua)" : "")
                font.family: "JetBrainsMono Nerd Font"
                font.pixelSize: 12
                color: Palette.text
            }
        }

        SettingRow {
            icon: "developer_board"
            title: "Processor (CPU)"
            description: root.fact("cores") + " cores, " + root.fact("threads") + " threads" + (root.info.maxmhz ? ", up to " + (Number(root.info.maxmhz) / 1000).toFixed(1) + " GHz" : "")
            showDivider: true
            Text {
                text: root.fact("cpu")
                font.family: "JetBrainsMono Nerd Font"
                font.pixelSize: 12
                color: Palette.text
            }
        }

        SettingRow {
            icon: "videogame_asset"
            title: "Graphics (GPU)"
            description: "Display adapter"
            showDivider: true
            Text {
                text: root.fact("gpu")
                font.family: "JetBrainsMono Nerd Font"
                font.pixelSize: 12
                color: Palette.text
            }
        }
    }

    // ── Memory & Storage ───────────────────────
    SectionLabel {
        text: "Memory & storage"
        Layout.topMargin: 4
    }

    Card {
        SettingRow {
            icon: "memory"
            title: "Memory (RAM)"
            description: SystemStats.memTotal > 0
                         ? ((SystemStats.memUsed / 1073741824).toFixed(1) + " GiB active of " + (SystemStats.memTotal / 1073741824).toFixed(1) + " GiB total (" + Math.round(SystemStats.memPercent * 100) + "%)")
                         : "—"
            SliderControl {
                value: SystemStats.memPercent > 0 ? SystemStats.memPercent : 0
                enabled: false
            }
        }

        SettingRow {
            icon: "hard_drive"
            title: "System storage (/)"
            description: root.diskSize > 0 ? root.gib(root.diskUsed) + " used of " + root.gib(root.diskSize) + " (" + Math.round(root.diskUsed / root.diskSize * 100) + "%) · " + root.fact("diskDev") : "—"
            showDivider: true
            SliderControl {
                value: root.diskSize > 0 ? root.diskUsed / root.diskSize : 0
                enabled: false
            }
        }
    }
}
