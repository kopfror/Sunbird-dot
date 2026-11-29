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
            title: "Input device"
            description: Audio.sourceName !== "" ? Audio.sourceName : "Active recording source"
            Dropdown {
                options: Audio.sources.length > 0
                         ? Audio.sources.map(s => s.description || s.nickname || s.name)
                         : ["Default input device"]
                currentIndex: Math.max(0, Audio.sources.indexOf(Audio.source))
                onSelected: function(idx, opt) {
                    if (Audio.sources[idx])
                        Audio.setDefaultSource(Audio.sources[idx]);
                }
            }
        }

        SettingRow {
            icon: "tune"
            title: "Input volume"
            description: "Microphone recording volume"
            showDivider: true
            SliderControl {
                id: inVolSlider
                value: Audio.sourceVolume
                onMoved: function(v) {
                    Audio.setSourceVolume(v);
                }
                Binding on value {
                    value: Audio.sourceVolume
                    when: !inVolSlider.pressed
                }
            }
        }

        SettingRow {
            icon: "mic_off"
            title: "Mute microphone"
            description: "Silence the active microphone"
            showDivider: true
            Toggle {
                checked: Audio.sourceMuted
                onClicked: Audio.toggleSourceMute()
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
}
