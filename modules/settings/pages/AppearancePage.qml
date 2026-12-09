import QtQuick 2.15
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import qs.theme
import qs.config
import "../components"

ColumnLayout {
    id: root
    spacing: 16
    Layout.fillWidth: true

    property var settings: null

    // Named colour themes from scripts/palette.py (Catppuccin, Nord, ...).
    readonly property string paletteScript: Quickshell.env("HOME") + "/.config/quickshell/sunbird/scripts/palette.py"
    property var palettes: []
    Process {
        running: true
        command: ["python3", root.paletteScript, "list"]
        stdout: StdioCollector { onStreamFinished: { try { root.palettes = JSON.parse(this.text); } catch (e) {} } }
    }
    // A named theme wins over mode, accent and wallpaper (apply-colors.sh),
    // so choosing one of those drops the theme.
    function clearPalette(): void {
        if ((Config.appearance.palette || "") !== "")
            root.settings.change("appearance.palette", "");
    }
    readonly property var accents: ["#9e9e9e", "#5c6bc0", "#7e57c2", "#26a69a", "#ffa726", "#ef5350"]
    property var themes: ({ icons: [], cursors: [] })
    Process {
        running: true
        command: ["python3", Quickshell.env("HOME") + "/.config/quickshell/sunbird/scripts/look.py", "list"]
        stdout: StdioCollector {
            onStreamFinished: { try { root.themes = JSON.parse(text); } catch (e) {} }
        }
    }

    Text {
        text: "Appearance"
        font.family: "Inter"
        font.pixelSize: 16
        font.weight: Font.DemiBold
        color: Palette.text
        Layout.bottomMargin: 4
    }

    // ── Theme ──────────────────────────────────
    SectionLabel {
        text: "Colours"
    }

    Card {
        SettingRow {
            icon: "dark_mode"
            title: "Colour mode"
            description: "System interface appearance"
            Segmented {
                options: ["Dark", "Light"]
                currentIndex: Config.appearance.mode === "light" ? 1 : 0
                onSelected: function(idx, opt) {
                    root.settings.change("appearance.mode", opt.toLowerCase());
                    root.clearPalette();
                }
            }
        }

        SettingRow {
            icon: "wallpaper"
            title: "Colours from wallpaper"
            description: "Generate shell colours from the current wallpaper"
            showDivider: true
            Toggle {
                checked: Config.appearance.accent === "" && ["", "wallpaper"].indexOf(Config.appearance.palette || "") >= 0
                onToggled: function(c) {
                    root.settings.change("appearance.accent", c ? "" : root.accents[1]);
                    root.clearPalette();
                }
            }
        }

        SettingRow {
            icon: "palette"
            title: "Accent colour"
            description: "Use a fixed accent colour instead of the wallpaper"
            showDivider: true

            RowLayout {
                spacing: 8
                Repeater {
                    model: root.accents
                    Rectangle {
                        required property string modelData
                        readonly property bool active: Config.appearance.accent === modelData
                        width: 22
                        height: 22
                        radius: 11
                        color: modelData
                        border.width: active ? 2 : 0
                        border.color: Palette.accent
                        Rectangle {
                            visible: parent.active
                            anchors.centerIn: parent
                            width: 8
                            height: 8
                            radius: 4
                            color: Palette.accentText
                        }
                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                root.settings.change("appearance.accent", modelData);
                                root.clearPalette();
                            }
                        }
                    }
                }
            }
        }
    }

    // ── Colour themes ─────────────────────────────
    SectionLabel {
        text: "Colour presets"
        Layout.topMargin: 4
    }

    Card {
        Flow {
            Layout.fillWidth: true
            Layout.margins: 14
            spacing: 10

            Repeater {
                model: [{ id: "", name: "Wallpaper", swatch: [] }].concat(root.palettes)

                Rectangle {
                    id: themeCard
                    required property var modelData
                    readonly property bool active: (Config.appearance.palette || "") === modelData.id
                    width: 148
                    height: 64
                    radius: 12
                    color: themeArea.containsMouse ? Palette.cardHover : "transparent"
                    border.width: active ? 2 : 1
                    border.color: active ? Palette.accent : Palette.border

                    Column {
                        anchors.fill: parent
                        anchors.margins: 10
                        spacing: 8

                        Row {
                            spacing: 4
                            visible: themeCard.modelData.swatch.length > 0
                            Repeater {
                                model: themeCard.modelData.swatch
                                Rectangle {
                                    required property string modelData
                                    width: 18
                                    height: 18
                                    radius: 9
                                    color: modelData
                                    border.width: 1
                                    border.color: Qt.rgba(1, 1, 1, 0.12)
                                }
                            }
                        }
                        Icon {
                            visible: themeCard.modelData.swatch.length === 0
                            name: "wallpaper"
                            size: 18
                            color: Palette.muted
                        }
                        Text {
                            text: themeCard.modelData.name
                            color: Palette.text
                            font.pixelSize: 12
                            font.weight: themeCard.active ? Font.DemiBold : Font.Normal
                            elide: Text.ElideRight
                            width: parent.width
                        }
                    }

                    MouseArea {
                        id: themeArea
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            // Applied at once; Save keeps it, Reset goes back.
                            root.settings.change("appearance.palette", themeCard.modelData.id);
                            Quickshell.execDetached(["python3", root.paletteScript, "apply",
                                                     themeCard.modelData.id === "" ? "wallpaper" : themeCard.modelData.id]);
                        }
                    }
                }
            }
        }
    }

    // ── Effects & Style ────────────────────────
    SectionLabel {
        text: "Effects & style"
        Layout.topMargin: 4
    }

    Card {
        SettingRow {
            icon: "blur_on"
            title: "Glass effect strength"
            description: "How see-through the glass effect is"
            HyprSlider {
                settings: root.settings
                path: "plugin:hyprglass:glass_opacity"
                fallback: 1
                minimumValue: 0
                maximumValue: 1
                decimals: 2
                unit: ""
                valueText: Math.round(current * 100) + " %"
            }
        }

    }

    // ── Typography ─────────────────────────────
    SectionLabel {
        text: "Typography"
        Layout.topMargin: 4
    }

    Card {
        SettingRow {
            icon: "font_download"
            title: "UI font"
            description: "Primary typeface for system labels and headers"
            Dropdown {
                options: ["Rubik", "Inter", "Roboto", "Cantarell", "Noto Sans"]
                currentIndex: Math.max(0, options.indexOf(Config.appearance.fontSans))
                onSelected: function(idx, opt) {
                    root.settings.change("appearance.fontSans", opt);
                }
            }
        }

        SettingRow {
            icon: "terminal"
            title: "Monospace font"
            description: "Font used for numbers, shortcuts, and labels in the shell"
            showDivider: true
            Dropdown {
                options: ["JetBrainsMono Nerd Font", "JetBrains Mono", "Fira Code", "Source Code Pro"]
                currentIndex: Math.max(0, options.indexOf(Config.appearance.fontMono))
                onSelected: function(idx, opt) {
                    root.settings.change("appearance.fontMono", opt);
                }
            }
        }

        SettingRow {
            icon: "format_size"
            title: "Font size"
            description: "Text size in the bar, launcher and other shell parts"
            showDivider: true
            Segmented {
                readonly property var scales: [0.9, 1.0, 1.15]
                options: ["Small", "Normal", "Large"]
                currentIndex: Math.max(0, scales.indexOf(Number(Config.appearance.fontScale)))
                onSelected: function(i, opt) { root.settings.change("appearance.fontScale", scales[i]); }
            }
        }
    }

    // ── Icons & Cursor ─────────────────────────
    SectionLabel {
        text: "Icons & cursor"
        Layout.topMargin: 4
    }

    Card {
        SettingRow {
            icon: "category"
            title: "Icon theme"
            description: "Icon set for applications and file types"
            Dropdown {
                options: root.themes.icons.length ? root.themes.icons : [Config.appearance.iconTheme]
                currentIndex: Math.max(0, options.indexOf(Config.appearance.iconTheme))
                onSelected: function(i, opt) { root.settings.change("appearance.iconTheme", opt); }
            }
        }

        SettingRow {
            icon: "near_me"
            title: "Cursor theme"
            description: "Pointer look"
            showDivider: true
            Dropdown {
                options: root.themes.cursors.length ? root.themes.cursors : [Config.appearance.cursorTheme]
                currentIndex: Math.max(0, options.indexOf(Config.appearance.cursorTheme))
                onSelected: function(i, opt) { root.settings.change("appearance.cursorTheme", opt); }
            }
        }

        SettingRow {
            icon: "pan_tool_alt"
            title: "Cursor size"
            description: "Pointer size"
            showDivider: true
            Segmented {
                readonly property var sizes: [24, 32, 48]
                options: ["24 px", "32 px", "48 px"]
                currentIndex: Math.max(0, sizes.indexOf(Number(Config.appearance.cursorSize)))
                onSelected: function(i, opt) { root.settings.change("appearance.cursorSize", sizes[i]); }
            }
        }
    }
}
