import QtQuick 2.15
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import "../../components"

ColumnLayout {
    id: root
    spacing: 16
    Layout.fillWidth: true

    readonly property string configDir: (Quickshell.env("XDG_CONFIG_HOME") || (Quickshell.env("HOME") + "/.config")) + "/sunbird"
    readonly property string configPath: configDir + "/kairos.json"

    FileView {
        id: fileView
        path: root.configPath
        watchChanges: true
        atomicWrites: true
        printErrors: false

        onFileChanged: fileView.reload()

        JsonAdapter {
            id: adapter
            property real scale: 1.0
            property real topGap: 6
            property bool clock12h: false
            property bool clockSeconds: false
            property bool dateWheel: true
            property bool music: true
            property bool tray: true
            property real musicPeek: 100
            property bool showLocation: true
        }
    }

    Process {
        id: mkdirProc
        command: ["mkdir", "-p", root.configDir]
        onExited: fileView.writeAdapter()
    }

    function save() {
        mkdirProc.running = true;
    }

    SectionLabel {
        text: "Kairos — Island"
        Layout.topMargin: 4
    }

    Card {
        SettingRow {
            icon: "aspect_ratio"
            title: "Island scale"
            description: "Size multiplier for the floating island"
            SliderControl {
                id: scaleSlider
                value: (Math.max(0.8, Math.min(1.3, adapter.scale)) - 0.8) / 0.5
                minimumValue: 80
                maximumValue: 130
                unit: "%"
                valueText: Math.round(adapter.scale * 100) + " %"
                Binding on value {
                    value: (Math.max(0.8, Math.min(1.3, adapter.scale)) - 0.8) / 0.5
                    when: !scaleSlider.pressed
                }
                onMoved: function(v) {
                    const s = Math.round((0.8 + v * 0.5) * 20) / 20;
                    if (s !== adapter.scale) {
                        adapter.scale = s;
                        root.save();
                    }
                }
            }
        }

        SettingRow {
            icon: "vertical_align_top"
            title: "Top gap"
            description: "Distance from the top edge of the screen"
            showDivider: true
            SliderControl {
                id: gapSlider
                value: Math.max(0, Math.min(24, adapter.topGap)) / 24
                minimumValue: 0
                maximumValue: 24
                unit: "px"
                Binding on value {
                    value: Math.max(0, Math.min(24, adapter.topGap)) / 24
                    when: !gapSlider.pressed
                }
                onMoved: function(v) {
                    const px = Math.round(v * 24);
                    if (px !== adapter.topGap) {
                        adapter.topGap = px;
                        root.save();
                    }
                }
            }
        }

        SettingRow {
            icon: "schedule"
            title: "Clock format"
            description: "Use 12-hour or 24-hour time"
            showDivider: true
            Segmented {
                options: ["12h", "24h"]
                currentIndex: adapter.clock12h ? 0 : 1
                onSelected: function(i, opt) {
                    adapter.clock12h = (i === 0);
                    root.save();
                }
            }
        }

        SettingRow {
            icon: "timer"
            title: "Show seconds"
            description: "Include seconds in the island clock"
            showDivider: true
            Toggle {
                checked: adapter.clockSeconds
                onToggled: function(c) {
                    adapter.clockSeconds = c;
                    root.save();
                }
            }
        }

        SettingRow {
            icon: "calendar_month"
            title: "Date wheel"
            description: "Expand the date wheel when hovering the island"
            showDivider: true
            Toggle {
                checked: adapter.dateWheel
                onToggled: function(c) {
                    adapter.dateWheel = c;
                    root.save();
                }
            }
        }

        SettingRow {
            icon: "music_note"
            title: "Music bubble"
            description: "Show now-playing bubble beside the clock"
            showDivider: true
            Toggle {
                checked: adapter.music
                onToggled: function(c) {
                    adapter.music = c;
                    root.save();
                }
            }
        }

        SettingRow {
            icon: "expand"
            title: "Music peek height"
            description: "Height of the music card on hover"
            showDivider: true
            visible: adapter.music
            SliderControl {
                id: peekSlider
                value: (Math.max(70, Math.min(140, adapter.musicPeek)) - 70) / 70
                minimumValue: 70
                maximumValue: 140
                unit: "px"
                Binding on value {
                    value: (Math.max(70, Math.min(140, adapter.musicPeek)) - 70) / 70
                    when: !peekSlider.pressed
                }
                onMoved: function(v) {
                    const px = Math.round(70 + v * 70);
                    if (px !== adapter.musicPeek) {
                        adapter.musicPeek = px;
                        root.save();
                    }
                }
            }
        }

        SettingRow {
            icon: "apps"
            title: "System tray"
            description: "Show system tray icons inside the island"
            showDivider: true
            Toggle {
                checked: adapter.tray
                onToggled: function(c) {
                    adapter.tray = c;
                    root.save();
                }
            }
        }

        SettingRow {
            icon: "location_on"
            title: "Weather location"
            description: "Display location name on the island weather card"
            showDivider: true
            Toggle {
                checked: adapter.showLocation
                onToggled: function(c) {
                    adapter.showLocation = c;
                    root.save();
                }
            }
        }
    }
}
