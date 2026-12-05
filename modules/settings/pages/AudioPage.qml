import QtQuick 2.15
import QtQuick.Layouts
import qs.config
import Quickshell.Io
import Quickshell
import qs.services
import "../components"

ColumnLayout {
    id: root
    spacing: 16
    Layout.fillWidth: true

    property var settings: null

    // Sound themes installed under /usr/share/sounds; applied at once (gsettings).
    property var soundThemes: []
    property string soundTheme: ""
    Process {
        id: soundReader
        running: true
        command: ["sh", "-c", "for d in /usr/share/sounds/*/ $HOME/.local/share/sounds/*/; do [ -f \"$d/index.theme\" ] && basename \"$d\"; done; echo @@; gsettings get org.gnome.desktop.sound theme-name"]
        stdout: StdioCollector {
            onStreamFinished: {
                const parts = text.split("@@");
                root.soundThemes = parts[0].split("\n").filter(t => t !== "");
                root.soundTheme = (parts[1] || "").trim().replace(/'/g, "");
            }
        }
    }

    Text {
        text: "Audio"
        font.family: "Inter"
        font.pixelSize: 16
        font.weight: Font.DemiBold
        color: Palette.text
        Layout.bottomMargin: 4
    }

    // ── Output (PipeWire) ──────────────────────
    SectionLabel {
        text: "Output (PipeWire)"
    }

    Card {
        SettingRow {
            icon: "headphones"
            title: "Output device"
            description: Audio.sinkName !== "" ? Audio.sinkName : "Active speaker or headphone output"
            Dropdown {
                options: Audio.sinks.length > 0
                         ? Audio.sinks.map(s => s.description || s.nickname || s.name)
                         : ["Default output device"]
                currentIndex: Math.max(0, Audio.sinks.indexOf(Audio.sink))
                onSelected: function(idx, opt) {
                    if (Audio.sinks[idx])
                        Audio.setDefaultSink(Audio.sinks[idx]);
                }
            }
        }

        SettingRow {
            icon: "volume_up"
            title: "Output volume"
            description: "Master playback volume level"
            showDivider: true
            SliderControl {
                id: outVolSlider
                value: Audio.volume
                onMoved: function(v) {
                    Audio.setVolume(v);
                }
                Binding on value {
                    value: Audio.volume
                    when: !outVolSlider.pressed
                }
            }
        }

        SettingRow {
            icon: "volume_off"
            title: "Mute output"
            description: "Silence all sound output channels"
            showDivider: true
            Toggle {
                checked: Audio.muted
                onClicked: Audio.toggleMute()
            }
        }
    }

    // ── Input (Microphone) ─────────────────────
    SectionLabel {
        text: "Input (Microphone)"
        Layout.topMargin: 4
    }

    Card {
        SettingRow {
            icon: "mic"
            title: "Microphone"
            description: Audio.mic ? (Audio.mic.description || Audio.mic.nickname || Audio.mic.name) : "No microphone found"
            Dropdown {
                options: Audio.mics.length > 0
                         ? Audio.mics.map(s => s.description || s.nickname || s.name)
                         : ["No microphone"]
                currentIndex: Math.max(0, Audio.mics.indexOf(Audio.mic))
                onSelected: function(idx, opt) {
                    if (Audio.mics[idx])
                        Audio.setMic(Audio.mics[idx]);
                }
            }
        }

        SettingRow {
            icon: "tune"
            title: "Microphone volume"
            description: "How loud the microphone records (" + Math.round(Audio.micVolume * 100) + "%). Around 70% is clear; near 100% your voice can distort."
            showDivider: true
            SliderControl {
                id: inVolSlider
                value: Audio.micVolume
                onMoved: function(v) {
                    Audio.setNodeVolume(Audio.mic, v);
                }
                Binding on value {
                    value: Audio.micVolume
                    when: !inVolSlider.pressed
                }
            }
        }

        SettingRow {
            visible: Audio.cleanSource !== null
            icon: "noise_control_off"
            title: "Clean microphone"
            description: "Takes the fan, the keyboard and room noise out of your voice (EasyEffects: RNNoise, DeepFilterNet, Speex). Off: the plain microphone."
            showDivider: true
            Toggle {
                checked: Audio.cleanMicOn
                onClicked: Audio.setCleanMic(!Audio.cleanMicOn)
            }
        }

        SettingRow {
            visible: Audio.cleanSource !== null
            icon: "graphic_eq"
            title: "Fine-tune the clean microphone"
            description: "Opens EasyEffects to change each effect yourself."
            showDivider: true
            SmallButton {
                label: "Open"
                onClicked: Quickshell.execDetached(["easyeffects"])
            }
        }

        SettingRow {
            icon: "mic_off"
            title: "Mute microphone"
            description: "Silence the microphone"
            showDivider: true
            Toggle {
                checked: Audio.micMuted
                onClicked: Audio.setNodeMuted(Audio.mic, !Audio.micMuted)
            }
        }
    }

    // ── Per-Application Volume ─────────────────
    SectionLabel {
        text: "Application volume"
        Layout.topMargin: 4
    }

    Card {
        Repeater {
            model: Audio.streams

            SettingRow {
                id: streamRow
                required property var modelData
                required property int index

                readonly property string appName: streamRow.modelData.properties["application.name"] || streamRow.modelData.description || streamRow.modelData.name || "Unknown app"
                readonly property string streamDesc: streamRow.modelData.properties["media.name"] || streamRow.modelData.description || "Active playback stream"

                icon: "volume_up"
                title: appName
                description: streamDesc
                showDivider: streamRow.index > 0

                SliderControl {
                    id: streamVol
                    value: streamRow.modelData.audio ? streamRow.modelData.audio.volume : 1.0
                    onMoved: function(v) {
                        Audio.setNodeVolume(streamRow.modelData, v);
                    }
                    Binding on value {
                        value: streamRow.modelData.audio ? streamRow.modelData.audio.volume : 1.0
                        when: !streamVol.pressed
                    }
                }
            }
        }

        // Nothing playing: say so instead of showing made-up apps.
        SettingRow {
            visible: Audio.streams.length === 0
            icon: "volume_off"
            title: "No app is playing sound"
            description: "Apps appear here with their own volume while they play"
        }
    }

    // ── Alert Sounds ───────────────────────────
    SectionLabel {
        text: "System alert sounds"
        Layout.topMargin: 4
    }

    Card {
        SettingRow {
            icon: "notifications"
            title: "Alert sound theme"
            description: "Sound theme for system alerts and errors"
            Dropdown {
                options: root.soundThemes.length ? root.soundThemes : [root.soundTheme || "freedesktop"]
                currentIndex: Math.max(0, options.indexOf(root.soundTheme))
                onSelected: function(i, opt) {
                    Quickshell.execDetached(["gsettings", "set", "org.gnome.desktop.sound", "theme-name", opt]);
                    root.soundTheme = opt;
                }
            }
        }

        SettingRow {
            icon: "volume_up"
            title: "Notification sound volume"
            description: "Volume of notification sounds (when enabled in Notifications)"
            showDivider: true
            SliderControl {
                id: alertSlider
                minimumValue: 0
                maximumValue: 100
                unit: "%"
                Binding on value { value: Config.notifications.soundVolume; when: !alertSlider.pressed }
                onMoved: function(v) { root.settings.change("notifications.soundVolume", Math.round(v * 100) / 100); }
            }
        }
    }

    component SmallButton: Rectangle {
        id: sb
        property string label: ""
        property bool primary: false
        signal clicked()
        implicitWidth: sbText.implicitWidth + 22
        implicitHeight: 30
        radius: 10
        color: primary ? (sbArea.containsMouse ? Palette.buttonHover : Palette.accent)
                       : (sbArea.containsMouse ? Palette.cardHover : Palette.page)
        border.width: primary ? 0 : 1
        border.color: Palette.borderStrong

        Text {
            id: sbText
            anchors.centerIn: parent
            text: sb.label
            font.family: "Inter"
            font.pixelSize: 12
            font.weight: sb.primary ? Font.DemiBold : Font.Normal
            color: sb.primary ? Palette.accentText : Palette.text
        }

        MouseArea {
            id: sbArea
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: sb.clicked()
        }
    }
}
