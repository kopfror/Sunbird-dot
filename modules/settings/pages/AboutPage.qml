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

    Process {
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
