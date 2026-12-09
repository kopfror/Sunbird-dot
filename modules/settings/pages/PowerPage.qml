import QtQuick 2.15
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import qs.config
import qs.services
import "../components"

ColumnLayout {
    id: root
    spacing: 16
    Layout.fillWidth: true

    property var settings: null

    // Battery protection (stop charging near 80 %), via scripts/battery-protect.sh.
    // Hidden on computers that do not support it. Applies at once, not via Save.
    readonly property string protectScript: Quickshell.env("HOME") + "/.config/quickshell/sunbird/scripts/battery-protect.sh"
    property string protect: "unsupported"
    property string protectMessage: ""
    Process {
        id: protectReader
        running: true
        command: [root.protectScript, "get"]
        stdout: StdioCollector { onStreamFinished: root.protect = text.trim() || "unsupported" }
    }
    // Hibernate is offered only when logind says this computer can do it
    // (it needs disk swap and a resume setting).
    property bool canHibernate: false
    Process {
        running: true
        command: ["busctl", "call", "org.freedesktop.login1", "/org/freedesktop/login1",
                  "org.freedesktop.login1.Manager", "CanHibernate"]
        stdout: StdioCollector { onStreamFinished: root.canHibernate = text.indexOf('"yes"') >= 0 }
    }
    Process {
        id: protectSetter
        stdout: StdioCollector {
            onStreamFinished: {
                const out = text.trim();
                root.protectMessage = out === "ok" ? "" : out.replace(/^error: /, "");
                protectReader.running = true;
            }
        }
    }

    Text {
        text: "Power"
        font.family: "Inter"
        font.pixelSize: 16
        font.weight: Font.DemiBold
        color: Palette.text
        Layout.bottomMargin: 4
    }

    // ── Battery Status ─────────────────────────
    SectionLabel {
        text: "Battery status"
    }

    Card {
        SettingRow {
            icon: Battery.present
                  ? (Battery.charging ? "battery_charging_full" : (Battery.low ? "battery_alert" : "battery_full"))
                  : "power"
            title: Battery.present ? "Primary battery" : "Power source"
            description: Battery.present
                         ? (Math.round(Battery.percent) + "% · " + (Battery.state === "PendingCharge" && root.protect === "on" ? "charging paused by battery protection" : Battery.state.charAt(0) + Battery.state.slice(1).replace(/([A-Z])/g, " $1").toLowerCase()) + (Battery.timeRemainingText !== "" ? (" · Estimated " + Battery.timeRemainingText + " remaining") : ""))
                         : "Connected to AC power (no battery detected)"
            Chip {
                text: Battery.present ? (Math.round(Battery.percent) + "%") : "AC"
                checked: Battery.present
            }
        }
    }

    // ── Performance Mode ───────────────────────
    SectionLabel {
        text: "Power mode"
        Layout.topMargin: 4
    }

    Card {
        SettingRow {
            icon: "speed"
            title: "Power profile"
            description: "Balance performance and battery life"
            Segmented {
                // Labels only; the profile names are what Battery expects.
                options: Battery.availableProfiles.map(p => p === "PowerSaver" ? "Power saver" : p)
                currentIndex: Math.max(0, Battery.availableProfiles.indexOf(Battery.powerProfile))
                onSelected: function(idx, opt) {
                    Battery.setPowerProfile(Battery.availableProfiles[idx]);
                }
            }
        }
    }

    // ── Battery Management ─────────────────────
    SectionLabel {
        text: "Battery management"
        Layout.topMargin: 4
    }

    Card {
        SettingRow {
            icon: "battery_alert"
            title: "Low-battery warning"
            description: "Show a warning when the battery drops to this level (0 = off)"
            SliderControl {
                id: lowSlider
                minimumValue: 0
                maximumValue: 40
                unit: "%"
                valueText: Config.power.lowBattery > 0 ? Config.power.lowBattery + " %" : "Off"
                Binding on value { value: Config.power.lowBattery / 40; when: !lowSlider.pressed }
                onMoved: function(v) { root.settings.change("power.lowBattery", Math.round(v * 40)); }
            }
        }

        SettingRow {
            visible: root.protect !== "unsupported"
            showDivider: true
            icon: "battery_saver"
            title: "Battery protection"
            description: root.protectMessage !== "" ? root.protectMessage
                         : root.protect === "on"
                           ? "On: stops charging at about 80 % so the battery lasts longer. Turn off to charge to 100 %."
                           : "Off: charges to 100 %. Turn on if the laptop stays on the charger most of the time."
            Toggle {
                checked: root.protect === "on"
                onToggled: function(on) {
                    protectSetter.command = [root.protectScript, "set", on ? "on" : "off"];
                    protectSetter.running = true;
                }
            }
        }
    }

    // ── Hardware Actions ───────────────────────
    SectionLabel {
        text: "Lid & power button"
        Layout.topMargin: 4
    }

    Card {
        SettingRow {
            icon: "laptop"
            title: "When laptop lid is closed"
            Dropdown {
                readonly property var actions: root.canHibernate ? ["suspend", "screen-off", "nothing", "hibernate"]
                                                                 : ["suspend", "screen-off", "nothing"]
                options: root.canHibernate ? ["Suspend / sleep", "Turn off screen", "Do nothing", "Hibernate"]
                                           : ["Suspend / sleep", "Turn off screen", "Do nothing"]
                currentIndex: Math.max(0, actions.indexOf(Config.power.lidAction))
                onSelected: function(i, opt) { root.settings.change("power.lidAction", actions[i]); }
            }
        }

        SettingRow {
            icon: "power_settings_new"
            title: "When power button is pressed"
            showDivider: true
            Dropdown {
                readonly property var actions: ["menu", "suspend", "poweroff", "nothing"]
                options: ["Show power menu", "Suspend / sleep", "Shut down", "Do nothing"]
                currentIndex: Math.max(0, actions.indexOf(Config.power.powerKeyAction))
                onSelected: function(i, opt) { root.settings.change("power.powerKeyAction", actions[i]); }
            }
        }
    }
}
