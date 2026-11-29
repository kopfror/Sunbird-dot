import QtQuick 2.15
import QtQuick.Layouts
import qs.config
import qs.services
import "../components"

ColumnLayout {
    id: root
    spacing: 16
    Layout.fillWidth: true

    property var settings: null

    // Apps seen in the notification history, for muting.
    readonly property var seenApps: {
        const out = [];
        for (let i = 0; i < Notifications.history.count; i++) {
            const a = Notifications.history.get(i).appName;
            if (a && out.indexOf(a) === -1) out.push(a);
        }
        return out.sort();
    }
    readonly property var muted: Config.notifications.mutedApps || []

    Text {
        text: "Notifications"
        font.family: "Inter"
        font.pixelSize: 16
        font.weight: Font.DemiBold
        color: Palette.text
        Layout.bottomMargin: 4
    }

    // ── Display & Behaviour ────────────────────
    SectionLabel {
        text: "Display & behaviour"
    }

    Card {
        SettingRow {
            icon: "align_horizontal_right"
            title: "Screen position"
            description: "Screen corner where notification popups appear"
            Segmented {
                readonly property var keys: ["top-left", "top-right", "bottom-left", "bottom-right"]
                options: ["Top left", "Top right", "Bottom left", "Bottom right"]
                currentIndex: Math.max(0, keys.indexOf(Config.notifications.position))
                onSelected: function(i, opt) { root.settings.change("notifications.position", keys[i]); }
            }
        }

        SettingRow {
            icon: "timer"
            title: "Display duration"
            description: "How long notification popups stay on screen"
            showDivider: true
            Dropdown {
                options: ["3 seconds", "5 seconds", "6 seconds", "8 seconds", "12 seconds"]
                currentIndex: Math.max(0, [3000, 5000, 6000, 8000, 12000].indexOf(Config.notifications.timeoutMs))
                onSelected: function(idx, opt) {
                    const durations = [3000, 5000, 6000, 8000, 12000];
                    if (durations[idx])
                        root.settings.change("notifications.timeoutMs", durations[idx]);
                }
            }
        }

        SettingRow {
            icon: "format_list_numbered"
            title: "Maximum visible"
            description: "Maximum notification popups shown at once"
            showDivider: true
            Segmented {
                readonly property var counts: [3, 5, 8]
                options: ["3", "5", "8"]
                currentIndex: Math.max(0, counts.indexOf(Config.notifications.maxVisible))
                onSelected: function(i, opt) { root.settings.change("notifications.maxVisible", counts[i]); }
            }
        }
    }

    // ── Do Not Disturb ─────────────────────────
    SectionLabel {
        text: "Do not disturb"
        Layout.topMargin: 4
    }

    Card {
        SettingRow {
            icon: "do_not_disturb_on"
            title: "Do not disturb"
            description: "Hide notification popups and mute sounds (critical alerts still show)"
            Toggle {
                checked: Config.notifications.doNotDisturb
                onClicked: root.settings.change("notifications.doNotDisturb", !Config.notifications.doNotDisturb)
            }
        }

        SettingRow {
            icon: "bedtime"
            title: "Scheduled quiet hours"
            description: "Hide non-critical popups and mute sounds during these hours"
            showDivider: true
            Dropdown {
                readonly property var keys: ["off", "22-07", "23-08"]
                options: ["Off", "22:00 – 07:00", "23:00 – 08:00"]
                currentIndex: Math.max(0, keys.indexOf(Config.notifications.quietHours))
                onSelected: function(i, opt) { root.settings.change("notifications.quietHours", keys[i]); }
            }
        }
    }

    // ── Privacy & Sound ────────────────────────
    SectionLabel {
        text: "Privacy & sound"
        Layout.topMargin: 4
    }

    Card {
        SettingRow {
            icon: "volume_up"
            title: "Sound effects"
            description: "Play a sound when a notification arrives"
            showDivider: true
            Toggle {
                checked: Config.notifications.sound
                onToggled: function(c) { root.settings.change("notifications.sound", c); }
            }
        }

        SettingRow {
            icon: "tune"
            title: "Muted apps"
            description: "Popups from these apps are hidden (still kept in history)"
            showDivider: true
            RowLayout {
                spacing: 6
                Repeater {
                    model: root.muted
                    Chip {
                        required property string modelData
                        text: modelData + "  ×"
                        checked: true
                        onClicked: root.settings.change("notifications.mutedApps", root.muted.filter(a => a !== modelData))
                    }
                }
                Dropdown {
                    readonly property var apps: root.seenApps.filter(a => root.muted.indexOf(a) === -1)
                    visible: apps.length > 0
                    options: ["Mute an app…"].concat(apps)
                    currentIndex: 0
                    onSelected: function(i, opt) {
                        if (i > 0) root.settings.change("notifications.mutedApps", root.muted.concat([apps[i - 1]]));
                        currentIndex = 0;
                    }
                }
            }
        }
    }
}
