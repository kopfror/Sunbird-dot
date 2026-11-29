import QtQuick 2.15
import QtQuick.Layouts
import "../components"

ColumnLayout {
    id: root
    spacing: 16
    Layout.fillWidth: true

    property var settings: null

    Text {
        text: "Windows"
        font.family: "Inter"
        font.pixelSize: 16
        font.weight: Font.DemiBold
        color: Palette.text
        Layout.bottomMargin: 4
    }

    // ── Layout ─────────────────────────────────
    SectionLabel {
        text: "Layout"
    }

    Card {
        SettingRow {
            icon: "grid_view"
            title: "Window layout"
            description: "Hyprland automatic tiling layout engine"
            Segmented {
                options: ["Dwindle", "Master"]
                currentIndex: root.settings && root.settings.hypr("general:layout", "dwindle") === "master" ? 1 : 0
                onSelected: function(i, opt) { root.settings.change("hypr:general:layout", opt.toLowerCase()); }
            }
        }

        SettingRow {
            icon: "space_bar"
            title: "Inner gap"
            description: "Spacing between adjacent tiled windows"
            showDivider: true
            HyprSlider {
                settings: root.settings
                path: "general:gaps_in"
                fallback: 5
                minimumValue: 0
                maximumValue: 32
                decimals: 0
                unit: "px"
            }
        }

        SettingRow {
            icon: "margin"
            title: "Outer gap"
            description: "Spacing between windows and screen edges"
            showDivider: true
            HyprSlider {
                settings: root.settings
                path: "general:gaps_out"
                fallback: 20
                minimumValue: 0
                maximumValue: 48
                decimals: 0
                unit: "px"
            }
        }
    }

    // ── Borders & Shape ────────────────────────
    SectionLabel {
        text: "Borders & shape"
        Layout.topMargin: 4
    }

    Card {
        SettingRow {
            icon: "border_all"
            title: "Border size"
            description: "Width of active and inactive window frames"
            HyprSlider {
                settings: root.settings
                path: "general:border_size"
                fallback: 2
                minimumValue: 0
                maximumValue: 8
                decimals: 0
                unit: "px"
            }
        }

        SettingRow {
            icon: "rounded_corner"
            title: "Corner rounding"
            description: "Curvature radius of window corners"
            showDivider: true
            HyprSlider {
                settings: root.settings
                path: "decoration:rounding"
                fallback: 15
                minimumValue: 0
                maximumValue: 32
                decimals: 0
                unit: "px"
            }
        }

        SettingRow {
            icon: "open_in_full"
            title: "Resize windows by dragging edges"
            description: "Grab any window edge or corner to resize it"
            showDivider: true
            HyprToggle {
                settings: root.settings
                path: "general:resize_on_border"
                fallback: true
            }
        }

        SettingRow {
            icon: "straighten"
            title: "Edge grab size"
            description: "How close to a window border the pointer can grab to resize"
            showDivider: true
            HyprSlider {
                settings: root.settings
                path: "general:extend_border_grab_area"
                fallback: 15
                minimumValue: 5
                maximumValue: 30
                decimals: 0
                unit: "px"
            }
        }
    }

    // ── Effects & Transparency ─────────────────
    SectionLabel {
        text: "Effects & transparency"
        Layout.topMargin: 4
    }

    Card {
        SettingRow {
            icon: "blur_on"
            title: "Background blur"
            description: "Blur behind translucent windows"
            HyprToggle {
                settings: root.settings
                path: "decoration:blur:enabled"
                fallback: true
            }
        }

        SettingRow {
            icon: "grain"
            title: "Blur size"
            description: "Radius of the background blur"
            showDivider: true
            HyprSlider {
                settings: root.settings
                path: "decoration:blur:size"
                fallback: 3
                minimumValue: 0
                maximumValue: 20
                decimals: 0
                unit: "px"
            }
        }

        SettingRow {
            icon: "filter_drama"
            title: "Window shadows"
            description: "Draw drop shadows under windows"
            showDivider: true
            HyprToggle {
                settings: root.settings
                path: "decoration:shadow:enabled"
                fallback: true
            }
        }

        SettingRow {
            icon: "opacity"
            title: "Inactive window opacity"
            description: "Opacity of unfocused windows"
            showDivider: true
            HyprSlider {
                settings: root.settings
                path: "decoration:inactive_opacity"
                fallback: 1
                minimumValue: 0.3
                maximumValue: 1
                decimals: 2
                unit: ""
                valueText: Math.round(current * 100) + " %"
            }
        }
    }

    // ── Animations ─────────────────────────────
    SectionLabel {
        text: "Animations"
        Layout.topMargin: 4
    }

    Card {
        SettingRow {
            icon: "animation"
            title: "Window animations"
            description: "Animate opening, closing, and switching workspaces"
            Segmented {
                options: ["Off", "On"]
                currentIndex: root.settings && root.settings.hypr("animations:enabled", true) ? 1 : 0
                onSelected: function(i, opt) { root.settings.change("hypr:animations:enabled", i === 1); }
            }
        }

        SettingRow {
            icon: "motion_play"
            title: "Keep apps moving in the background"
            description: "Apps you are not using keep their animations running (e.g. a spinner while you look at another window)"
            showDivider: true
            Segmented {
                options: ["Off", "On"]
                currentIndex: root.settings && root.settings.hypr("sunbird:render_unfocused", true) ? 1 : 0
                onSelected: function(i, opt) { root.settings.change("hypr:sunbird:render_unfocused", i === 1); }
            }
        }
    }
}
