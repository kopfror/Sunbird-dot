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

    Text {
        text: "Dock"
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
            icon: "dock"
            title: "Enable dock"
            description: "Show application dock on screen"
            Toggle {
                checked: Config.dock.enabled
                onToggled: function(c) {
                    if (root.settings) root.settings.change("dock.enabled", c);
                }
            }
        }

        SettingRow {
            icon: "visibility_off"
            title: "Automatically hide"
            description: "Reveal dock only when pointer touches the screen edge"
            showDivider: true
            Toggle {
                checked: Config.dock.autohide
                onToggled: function(c) {
                    if (root.settings) root.settings.change("dock.autohide", c);
                }
            }
        }

        SettingRow {
            icon: "desktop_windows"
            title: "Stay visible on empty workspaces"
            description: "Keep dock visible when active workspace has no windows"
            showDivider: true
            Toggle {
                checked: Config.dock.revealOnEmpty
                onToggled: function(c) {
                    if (root.settings) root.settings.change("dock.revealOnEmpty", c);
                }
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
            icon: "aspect_ratio"
            title: "Icon size"
            description: "Size of dock icons and tiles"
            SliderControl {
                id: sizeSlider
                value: (Math.max(28, Math.min(72, Config.dock.size || 44)) - 28) / (72 - 28)
                minimumValue: 28
                maximumValue: 72
                unit: "px"
                Binding on value {
                    value: (Math.max(28, Math.min(72, Config.dock.size || 44)) - 28) / (72 - 28)
                    when: !sizeSlider.pressed
                }
                onMoved: function(v) {
                    if (root.settings) root.settings.change("dock.size", Math.round(28 + v * 44));
                }
            }
        }

        SettingRow {
            icon: "vertical_align_center"
            title: "Edge gap"
            description: "Extra space from the screen edge"
            showDivider: true
            SliderControl {
                id: gapSlider
                value: Math.max(0, Math.min(48, Config.dock.edgeGap || 0)) / 48
                minimumValue: 0
                maximumValue: 48
                unit: "px"
                Binding on value {
                    value: Math.max(0, Math.min(48, Config.dock.edgeGap || 0)) / 48
                    when: !gapSlider.pressed
                }
                onMoved: function(v) {
                    if (root.settings) root.settings.change("dock.edgeGap", Math.round(v * 48));
                }
            }
        }

        SettingRow {
            icon: "zoom_out_map"
            title: "Magnify on hover"
            description: "Enlarge icons on hover"
            showDivider: true
            Toggle {
                checked: Config.dock.magnify
                onToggled: function(c) {
                    if (root.settings) root.settings.change("dock.magnify", c);
                }
            }
        }

        SettingRow {
            icon: "view_week"
            title: "Dock style"
            description: "Visual style of the dock and its tiles"
            showDivider: true
            Dropdown {
                readonly property var styleKeys: ["islands", "rail", "ledger", "tanzaku", "seal"]
                options: ["Islands", "Rail", "Ledger", "Tanzaku", "Seal"]
                currentIndex: {
                    const s = (Config.dock.style || "islands").toLowerCase();
                    const idx = styleKeys.indexOf(s);
                    return idx >= 0 ? idx : 0;
                }
                onSelected: function(idx, opt) {
                    if (root.settings) root.settings.change("dock.style", styleKeys[idx]);
                }
            }
        }

        SettingRow {
            icon: "blur_on"
            title: "Translucent surface"
            description: "Make the dock background semi-transparent"
            showDivider: true
            Toggle {
                checked: Config.dock.frost
                onToggled: function(c) {
                    if (root.settings) root.settings.change("dock.frost", c);
                }
            }
        }

        SettingRow {
            icon: "layers"
            title: "Depth shadow"
            description: "Soft drop shadow beneath dock elements"
            showDivider: true
            Toggle {
                checked: Config.dock.shadow
                onToggled: function(c) {
                    if (root.settings) root.settings.change("dock.shadow", c);
                }
            }
        }

        SettingRow {
            icon: "label"
            title: "Hover labels"
            description: "Display application title above hovered dock item"
            showDivider: true
            Toggle {
                checked: Config.dock.labels
                onToggled: function(c) {
                    if (root.settings) root.settings.change("dock.labels", c);
                }
            }
        }

        SettingRow {
            icon: "music_note"
            title: "Now playing chip"
            description: "Album art and playback controls on the dock"
            showDivider: true
            Toggle {
                checked: Config.dock.media
                onToggled: function(c) {
                    if (root.settings) root.settings.change("dock.media", c);
                }
            }
        }
    }

    // ── Pinned Applications ────────────────────
    SectionLabel {
        text: "Pinned apps"
        Layout.topMargin: 4
    }

    Card {
        SettingRow {
            icon: "keep"
            title: "Pinned apps"
            description: "Apps kept on the dock in order"
            RowLayout {
                Layout.fillWidth: true
                spacing: 6

                Repeater {
                    model: Config.dock.pinned || []
                    Chip {
                        required property string modelData
                        text: {
                            const entry = Apps.byId(modelData) || Apps.guess(modelData);
                            return (entry && entry.name ? entry.name : modelData) + "  ×";
                        }
                        checked: true
                        onClicked: {
                            const cur = (Config.dock.pinned || []).slice();
                            const next = cur.filter(a => a !== modelData);
                            if (root.settings) root.settings.change("dock.pinned", next);
                        }
                    }
                }

                Dropdown {
                    readonly property var pinnedList: Config.dock.pinned || []
                    readonly property var availableApps: {
                        const out = [];
                        const seen = {};
                        for (const app of Apps.list) {
                            if (app.noDisplay) continue;
                            const id = app.id.replace(/\.desktop$/, "");
                            if (seen[id]) continue;
                            seen[id] = true;
                            if (pinnedList.indexOf(id) === -1 && pinnedList.indexOf(app.id) === -1) {
                                out.push({ id: id, name: app.name });
                            }
                        }
                        return out.sort((a, b) => a.name.localeCompare(b.name));
                    }
                    options: ["Pin an app…"].concat(availableApps.map(a => a.name))
                    currentIndex: 0
                    onSelected: function(idx, opt) {
                        if (idx > 0) {
                            const chosen = availableApps[idx - 1];
                            if (chosen && root.settings) {
                                const cur = (Config.dock.pinned || []).slice();
                                if (cur.indexOf(chosen.id) === -1) {
                                    cur.push(chosen.id);
                                    root.settings.change("dock.pinned", cur);
                                }
                            }
                        }
                        currentIndex = 0;
                    }
                }
            }
        }
    }
}
