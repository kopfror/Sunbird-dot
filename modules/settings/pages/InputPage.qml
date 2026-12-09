import QtQuick 2.15
import QtQuick.Layouts
import qs.services
import "../components"

ColumnLayout {
    id: root
    spacing: 16
    Layout.fillWidth: true

    property var settings: null

    // Keyboard layouts live in Hyprland's input:kb_layout ("us,ara") and the
    // switch key in input:kb_options (a grp:* entry).
    readonly property var layouts: (settings ? String(settings.hypr("input:kb_layout", "us")) : "us").split(",").filter(l => l !== "")
    readonly property var layoutNames: ({ us: "English (US)", gb: "English (UK)", ara: "Arabic", fr: "French", de: "German",
                                          es: "Spanish", it: "Italian", tr: "Turkish", ru: "Russian", il: "Hebrew", fa: "Persian" })
    readonly property var switchKeys: [
        { label: "Alt + Shift", opt: "grp:alt_shift_toggle" },
        { label: "Ctrl + Shift", opt: "grp:ctrl_shift_toggle" },
        { label: "Caps Lock", opt: "grp:caps_toggle" },
        { label: "Right Alt", opt: "grp:toggle" }
    ]
    readonly property string kbOptions: settings ? String(settings.hypr("input:kb_options", "")) : ""
    function setLayouts(list) { settings.change("hypr:input:kb_layout", list.join(",")); }
    function setSwitchKey(opt) {
        const rest = kbOptions.split(",").filter(o => o !== "" && !o.startsWith("grp:"));
        settings.change("hypr:input:kb_options", rest.concat([opt]).join(","));
    }

    Text {
        text: "Input"
        font.family: "Inter"
        font.pixelSize: 16
        font.weight: Font.DemiBold
        color: Palette.text
        Layout.bottomMargin: 4
    }

    // ── Keyboard Layouts ───────────────────────
    SectionLabel {
        text: "Keyboard layouts"
    }

    Card {
        SettingRow {
            icon: "language"
            title: "Layouts"
            description: "Now typing: " + (Hypr.keyboardLayout !== "" ? Hypr.keyboardLayout : "—") + "   ·   click × to remove"
            RowLayout {
                spacing: 8
                Repeater {
                    model: root.layouts
                    Chip {
                        required property string modelData
                        text: (root.layoutNames[modelData] || modelData) + (root.layouts.length > 1 ? "  ×" : "")
                        checked: true
                        onClicked: {
                            if (root.layouts.length > 1)
                                root.setLayouts(root.layouts.filter(l => l !== modelData));
                        }
                    }
                }
            }
        }

        SettingRow {
            icon: "keyboard"
            title: "Switch layout shortcut"
            description: "Key combination to cycle between installed layouts"
            showDivider: true
            Dropdown {
                options: root.switchKeys.map(k => k.label)
                currentIndex: Math.max(0, root.switchKeys.findIndex(k => root.kbOptions.split(",").indexOf(k.opt) !== -1))
                onSelected: function(i, opt) { root.setSwitchKey(root.switchKeys[i].opt); }
            }
        }

        SettingRow {
            icon: "add"
            title: "Add keyboard layout"
            description: "Configure an additional input language"
            showDivider: true
            Dropdown {
                readonly property var codes: Object.keys(root.layoutNames).filter(c => root.layouts.indexOf(c) === -1)
                options: ["Add…"].concat(codes.map(c => root.layoutNames[c]))
                currentIndex: 0
                onSelected: function(i, opt) {
                    if (i > 0)
                        root.setLayouts(root.layouts.concat([codes[i - 1]]));
                    currentIndex = 0;
                }
            }
        }
    }

    // ── Key Repeat ─────────────────────────────
    SectionLabel {
        text: "Keyboard repeat"
        Layout.topMargin: 4
    }

    Card {
        SettingRow {
            icon: "timer"
            title: "Repeat delay"
            description: "Time a key must be held before repetition starts"
            HyprSlider {
                settings: root.settings
                path: "input:repeat_delay"
                fallback: 600
                minimumValue: 150
                maximumValue: 1000
                unit: "ms"
            }
        }

        SettingRow {
            icon: "speed"
            title: "Repeat rate"
            description: "Speed at which held keystrokes are repeated"
            showDivider: true
            HyprSlider {
                settings: root.settings
                path: "input:repeat_rate"
                fallback: 25
                minimumValue: 10
                maximumValue: 60
                unit: "/s"
            }
        }
    }

    // ── Mouse & Pointer ────────────────────────
    SectionLabel {
        text: "Pointer & touchpad"
        Layout.topMargin: 4
    }

    Card {
        SettingRow {
            icon: "mouse"
            title: "Pointer speed"
            description: "How fast the cursor moves"
            HyprSlider {
                settings: root.settings
                path: "input:sensitivity"
                fallback: 0
                minimumValue: -1
                maximumValue: 1
                decimals: 2
                unit: ""
                valueText: (current > 0 ? "+" : "") + Math.round(current * 100) + " %"
            }
        }

        SettingRow {
            icon: "timeline"
            title: "Acceleration profile"
            description: "How cursor speed responds to fast movement"
            showDivider: true
            Segmented {
                options: ["Adaptive", "Flat"]
                currentIndex: root.settings && root.settings.hypr("input:accel_profile", "") === "flat" ? 1 : 0
                onSelected: function(i, opt) { root.settings.change("hypr:input:accel_profile", i === 1 ? "flat" : "adaptive"); }
            }
        }

        SettingRow {
            icon: "touch_app"
            title: "Tap-to-click"
            description: "Tap the touchpad surface with one finger to click"
            showDivider: true
            HyprToggle {
                settings: root.settings
                path: "input:touchpad:tap_to_click"
                fallback: true
            }
        }

        SettingRow {
            icon: "swap_vert"
            title: "Natural scrolling"
            description: "Scroll content in the direction your fingers move"
            showDivider: true
            HyprToggle {
                settings: root.settings
                path: "input:touchpad:natural_scroll"
                fallback: false
            }
        }

        SettingRow {
            icon: "keyboard_hide"
            title: "Disable while typing"
            description: "Temporarily pause touchpad while keyboard keys are pressed"
            showDivider: true
            HyprToggle {
                settings: root.settings
                path: "input:touchpad:disable_while_typing"
                fallback: true
            }
        }
    }
}
