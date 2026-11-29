import QtQuick 2.15
import QtQuick.Layouts
import qs.config
import Quickshell.Io
import Quickshell
import "../components"

ColumnLayout {
    id: root
    spacing: 16
    Layout.fillWidth: true

    property var settings: null

    property var themes: []
    Process {
        running: true
        command: [Quickshell.env("HOME") + "/.config/quickshell/sunbird/scripts/lock.sh", "--list"]
        stdout: StdioCollector { onStreamFinished: root.themes = text.split("\n").filter(t => t !== "") }
    }

    // A dropdown of times (seconds; 0 = never) bound to one lock.* setting.
    component TimeChoice: Dropdown {
        id: tc
        property string key: ""
        property var seconds: []
        property var labels: []
        options: labels
        currentIndex: Math.max(0, seconds.indexOf(Number(Config.lock[key])))
        onSelected: function(i, opt) { root.settings.change("lock." + key, seconds[i]); }
    }

    Text {
        text: "Lock & idle"
        font.family: "Inter"
        font.pixelSize: 16
        font.weight: Font.DemiBold
        color: Palette.text
        Layout.bottomMargin: 4
    }

    // ── Idle Timeouts ──────────────────────────
    SectionLabel {
        text: "Idle timeouts"
    }

    Card {
        SettingRow {
            icon: "brightness_low"
            title: "Dim screen after"
            description: "Reduce backlight intensity when no input is detected"
            TimeChoice {
                key: "dimAfter"
                seconds: [60, 120, 300, 600, 0]
                labels: ["1 minute", "2 minutes", "5 minutes", "10 minutes", "Never"]
            }
        }

        SettingRow {
            icon: "lock_clock"
            title: "Lock session after"
            description: "Protect session and require authentication to resume"
            showDivider: true
            TimeChoice {
                key: "lockAfter"
                seconds: [300, 600, 900, 1800, 0]
                labels: ["5 minutes", "10 minutes", "15 minutes", "30 minutes", "Never"]
            }
        }

        SettingRow {
            icon: "power_settings_new"
            title: "Turn off screen after"
            description: "Turn off displays to save power"
            showDivider: true
            TimeChoice {
                key: "screenOffAfter"
                seconds: [300, 600, 900, 3600, 0]
                labels: ["5 minutes", "10 minutes", "15 minutes", "1 hour", "Never"]
            }
        }

        SettingRow {
            icon: "bedtime"
            title: "Sleep system after"
            description: "Suspend to RAM after prolonged inactivity"
            showDivider: true
            TimeChoice {
                key: "sleepAfter"
                seconds: [900, 1800, 3600, 7200, 0]
                labels: ["15 minutes", "30 minutes", "1 hour", "2 hours", "Never"]
            }
        }
    }

    // ── Security Behaviour ─────────────────────
    SectionLabel {
        text: "Security behaviour"
        Layout.topMargin: 4
    }

    Card {
        SettingRow {
            icon: "security"
            title: "Lock on sleep"
            description: "Lock the session before the system goes to sleep"
            Toggle {
                checked: Config.lock.lockOnSleep
                onToggled: function(c) { root.settings.change("lock.lockOnSleep", c); }
            }
        }
    }

    // ── Lock Screen Appearance ─────────────────
    SectionLabel {
        text: "Lock screen appearance"
        Layout.topMargin: 4
    }

    Card {
        SettingRow {
            icon: "schedule"
            title: "Lock screen theme"
            description: "Each theme has its own clock and look"
            Dropdown {
                options: root.themes.length ? root.themes : [Config.lock.theme]
                currentIndex: Math.max(0, options.indexOf(Config.lock.theme))
                onSelected: function(i, opt) { root.settings.change("lock.theme", opt); }
            }
        }

    }
}
