import QtQuick 2.15
import QtQuick.Layouts
import qs.config
import Quickshell.Io
import "../../components"

ColumnLayout {
    id: root
    spacing: 16
    Layout.fillWidth: true

    property var settings: null

    readonly property var railWidgetChoices: [
        { id: "workspaces", name: "Workspaces" },
        { id: "window", name: "Window name" },
        { id: "tray", name: "Tray" },
        { id: "audio", name: "Audio" },
        { id: "network", name: "Network" },
        { id: "bluetooth", name: "Bluetooth" },
        { id: "battery", name: "Battery" }
    ]

    readonly property var topWidgetChoices: [
        { id: "windowTitle", name: "Window title" },
        { id: "clock", name: "Clock" },
        { id: "media", name: "Media" }
    ]

    function _has(list, id) {
        if (!list) return false;
        for (let i = 0; i < list.length; i++)
            if (String(list[i]) === id) return true;
        return false;
    }

    function _withItem(list, choices, id, on) {
        return choices.map(c => c.id).filter(c => c === id ? on : _has(list, c));
    }

    function toggleRailWidget(id, on) {
        if (!root.settings) return;
        root.settings.change("bar.railWidgets", _withItem(Config.bar.railWidgets, railWidgetChoices, id, on));
    }

    // Tray icon key: id without trailing numbers ("Claude_status_icon_1" -> "Claude_status_icon").
    // The tray icons there now, asked from the shell (Settings is its own app and has no tray of its own).
    property var trayNow: []
    Process {
        running: true
        command: ["qs", "-c", "sunbird", "ipc", "call", "sunbird", "trayKeys"]
        stdout: StdioCollector {
            onStreamFinished: {
                try { root.trayNow = JSON.parse(text); }
                catch (e) { root.trayNow = []; }
            }
        }
    }
    function toggleTrayHidden(key, hide) {
        if (!root.settings) return;
        const cur = (Config.bar.trayHidden || []).filter(k => k !== key);
        if (hide) cur.push(key);
        root.settings.change("bar.trayHidden", cur);
    }

    function toggleTopWidget(side, id, on) {
        if (!root.settings) return;
        const key = side === "left" ? "leftWidgets" : "centreWidgets";
        const otherKey = side === "left" ? "centreWidgets" : "leftWidgets";
        if (on && _has(Config.bar[otherKey], id))
            root.settings.change("bar." + otherKey, _withItem(Config.bar[otherKey], topWidgetChoices, id, false));
        root.settings.change("bar." + key, _withItem(Config.bar[key], topWidgetChoices, id, on));
    }

    function toggleRightLayout(on) {
        if (!root.settings) return;
        root.settings.change("bar.rightWidgets", on ? ["layout"] : []);
    }

    // ── Left Rail ──────────────────────────────
    SectionLabel {
        text: "Sunbird L — left rail"
        Layout.topMargin: 4
    }

    Card {
        SettingRow {
            icon: "straighten"
            title: "Rail width"
            description: "Width of the left rail"
            SliderControl {
                id: railSlider
                value: (Math.max(40, Math.min(64, Config.bar.railWidth || 48)) - 40) / 24
                minimumValue: 40
                maximumValue: 64
                unit: "px"
                Binding on value {
                    value: (Math.max(40, Math.min(64, Config.bar.railWidth || 48)) - 40) / 24
                    when: !railSlider.pressed
                }
                onMoved: function(v) {
                    const px = Math.round(40 + v * 24);
                    if (root.settings && px !== Config.bar.railWidth)
                        root.settings.change("bar.railWidth", px);
                }
            }
        }

        Item {
            Layout.fillWidth: true
            implicitHeight: railCol.implicitHeight + 24

            Rectangle {
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.top: parent.top
                height: 1
                color: Palette.border
            }

            ColumnLayout {
                id: railCol
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.top: parent.top
                anchors.margins: 16
                spacing: 10

                RowLayout {
                    spacing: 12
                    Icon {
                        name: "widgets"
                        size: 18
                        color: Palette.muted
                    }
                    ColumnLayout {
                        spacing: 2
                        Text {
                            text: "Rail widgets"
                            font.family: "Inter"
                            font.pixelSize: 14
                            font.weight: Font.Medium
                            color: Palette.text
                        }
                        Text {
                            text: "Widgets active in the vertical side rail"
                            font.family: "Inter"
                            font.pixelSize: 12
                            color: Palette.muted
                        }
                    }
                }

                Flow {
                    Layout.fillWidth: true
                    spacing: 6

                    Repeater {
                        model: root.railWidgetChoices

                        Chip {
                            required property var modelData
                            text: modelData.name
                            checked: root._has(Config.bar.railWidgets, modelData.id)
                            onClicked: root.toggleRailWidget(modelData.id, !checked)
                        }
                    }
                }
            }
        }
    }

    // Tray icons the user hides (e.g. an app's own status icon).
    Card {
        SettingRow {
            icon: "visibility_off"
            title: "Hidden tray icons"
            description: "Tap an icon's name to hide it from the rail (tap again to show it)"
        }

        Flow {
            Layout.fillWidth: true
            Layout.leftMargin: 16
            Layout.rightMargin: 16
            Layout.bottomMargin: 14
            spacing: 6

            Repeater {
                // Hidden keys first (so they can be shown again even when the
                // app is closed), then the icons that are in the tray now.
                model: {
                    const keys = (Config.bar.trayHidden || []).slice();
                    for (const k of root.trayNow)
                        if (k && keys.indexOf(k) === -1) keys.push(k);
                    return keys;
                }

                Chip {
                    required property var modelData
                    text: modelData.replace(/_/g, " ")
                    checked: (Config.bar.trayHidden || []).indexOf(modelData) !== -1
                    onClicked: root.toggleTrayHidden(modelData, !checked)
                }
            }
        }
    }

    // ── Top Bar ────────────────────────────────
    SectionLabel {
        text: "Sunbird L — top bar"
        Layout.topMargin: 4
    }

    Card {
        SettingRow {
            icon: "west"
            title: "Left widgets"
            description: "Widgets aligned to the left of the top bar"

            Repeater {
                model: root.topWidgetChoices

                Chip {
                    required property var modelData
                    text: modelData.name
                    checked: root._has(Config.bar.leftWidgets, modelData.id)
                    onClicked: root.toggleTopWidget("left", modelData.id, !checked)
                }
            }
        }

        SettingRow {
            icon: "horizontal_distribute"
            title: "Centre widgets"
            description: "Widgets centred on the top bar"
            showDivider: true

            Repeater {
                model: root.topWidgetChoices

                Chip {
                    required property var modelData
                    text: modelData.name
                    checked: root._has(Config.bar.centreWidgets, modelData.id)
                    onClicked: root.toggleTopWidget("centre", modelData.id, !checked)
                }
            }
        }

        SettingRow {
            icon: "keyboard"
            title: "Keyboard layout"
            description: "Show active keyboard layout indicator on the right"
            showDivider: true
            Toggle {
                checked: root._has(Config.bar.rightWidgets, "layout")
                onToggled: function(c) { root.toggleRightLayout(c); }
            }
        }

        SettingRow {
            icon: "format_quote"
            title: "Quotes"
            description: "Show rotating quotes beside the clock"
            showDivider: true
            Toggle {
                checked: Config.bar.quotes
                onToggled: function(c) { if (root.settings) root.settings.change("bar.quotes", c); }
            }
        }

        SettingRow {
            icon: "translate"
            title: "Quotes language"
            description: "English, Arabic or both"
            showDivider: true
            Segmented {
                options: ["English", "Arabic", "Both"]
                currentIndex: Math.max(0, ["en", "ar", "both"].indexOf(Config.bar.quotesLang))
                onSelected: function(idx) { if (root.settings) root.settings.change("bar.quotesLang", ["en", "ar", "both"][idx]); }
            }
        }

        SettingRow {
            icon: "calendar_today"
            title: "Date on hover"
            description: "Reveal the calendar date when hovering the bar clock"
            showDivider: true
            Toggle {
                checked: Config.bar.showDate
                onToggled: function(c) { if (root.settings) root.settings.change("bar.showDate", c); }
            }
        }

        SettingRow {
            icon: "schedule"
            title: "Clock format & seconds"
            description: "12/24-hour format and seconds are configured in Date & Time"
            showDivider: true
            Chip {
                text: "Date & Time"
                checked: false
                onClicked: if (root.settings) root.settings.openPage("DateTime")
            }
        }
    }
}
