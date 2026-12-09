import QtQuick 2.15
import QtQuick.Layouts
import qs.config
import "../components"

ColumnLayout {
    id: root
    spacing: 16
    Layout.fillWidth: true

    property var settings: null

    Text {
        text: "Launcher"
        font.family: "Inter"
        font.pixelSize: 16
        font.weight: Font.DemiBold
        color: Palette.text
        Layout.bottomMargin: 4
    }

    // ── General ────────────────────────────────
    SectionLabel {
        text: "General"
    }

    Card {
        SettingRow {
            icon: "format_list_numbered"
            title: "Visible rows"
            description: "Number of visible app rows before scrolling"
            SliderControl {
                id: maxResSlider
                value: (Config.launcher.maxResults - 4) / (16 - 4)
                minimumValue: 4
                maximumValue: 16
                unit: ""
                onMoved: function(v) {
                    root.settings.change("launcher.maxResults", Math.round(4 + v * 12));
                }
                Binding on value {
                    value: (Config.launcher.maxResults - 4) / (16 - 4)
                    when: !maxResSlider.pressed
                }
            }
        }

        SettingRow {
            icon: "waving_hand"
            title: "Show greeting"
            description: "Show time-of-day greeting below the search bar when empty"
            showDivider: true
            Toggle {
                checked: Config.launcher.showGreeting
                onToggled: function(c) { root.settings.change("launcher.showGreeting", c); }
            }
        }

        SettingRow {
            icon: "schedule"
            title: "Show clock"
            description: "Show clock below the search bar when empty"
            showDivider: true
            Toggle {
                checked: Config.launcher.showClock
                onToggled: function(c) { root.settings.change("launcher.showClock", c); }
            }
        }

        SettingRow {
            icon: "trending_up"
            title: "Sort by usage"
            description: "Promote frequently launched applications to the top of results"
            showDivider: true
            Toggle {
                checked: Config.launcher.sortByUsage
                onClicked: root.settings.change("launcher.sortByUsage", !Config.launcher.sortByUsage)
            }
        }
    }

    // ── Layout & Appearance ────────────────────
    SectionLabel {
        text: "Layout & appearance"
        Layout.topMargin: 4
    }

    Card {
        SettingRow {
            icon: "width"
            title: "Launcher width"
            description: "How wide the launcher is"
            SliderControl {
                id: widthSlider
                minimumValue: 400
                maximumValue: 760
                unit: "px"
                Binding on value { value: (Config.launcher.cardWidth - 400) / 360; when: !widthSlider.pressed }
                onMoved: function(v) { root.settings.change("launcher.cardWidth", Math.round(400 + v * 360)); }
            }
        }

        SettingRow {
            icon: "blur_on"
            title: "Backdrop blur"
            description: "Frosted glass behind the launcher card"
            showDivider: true
            Toggle {
                checked: Config.launcher.backdropBlur
                onToggled: function(c) { root.settings.change("launcher.backdropBlur", c); }
            }
        }
    }

    // ── Terminal Integration ───────────────────
    SectionLabel {
        text: "Terminal"
        Layout.topMargin: 4
    }

    Card {
        SettingRow {
            icon: "terminal"
            title: "Terminal application"
            description: "Terminal emulator used to launch CLI applications"
            Dropdown {
                options: ["kitty", "alacritty", "foot", "wezterm"]
                currentIndex: Math.max(0, options.indexOf(Config.general.terminal))
                onSelected: function(idx, opt) {
                    root.settings.change("general.terminal", opt);
                }
            }
        }
    }
}
