import QtQuick 2.15
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import "../components"

// Default apps: lists the apps really installed for each kind of file and
// changes the system default (xdg-mime) right away, via scripts/default-apps.py.
ColumnLayout {
    id: root
    spacing: 16
    Layout.fillWidth: true

    property var settings: null

    readonly property string script: Quickshell.env("HOME") + "/.config/quickshell/sunbird/scripts/default-apps.py"
    property var appData: ({})
    property string message: ""

    readonly property var rows: [
        { key: "browser",  icon: "language",     title: "Web browser",    desc: "Opens web links" },
        { key: "terminal", icon: "terminal",     title: "Terminal",       desc: "Opened with the terminal shortcut" },
        { key: "files",    icon: "folder",       title: "File manager",   desc: "Opens folders" },
        { key: "editor",   icon: "edit_note",    title: "Text editor",    desc: "Opens text files" },
        { key: "image",    icon: "image",        title: "Image viewer",   desc: "Opens pictures" },
        { key: "video",    icon: "movie",        title: "Video player",   desc: "Opens video files" },
        { key: "media",    icon: "music_note",   title: "Audio player",   desc: "Opens audio files" }
    ]

    function reload() { reader.running = true; }

    Process {
        id: reader
        running: true
        command: ["python3", root.script]
        stdout: StdioCollector {
            onStreamFinished: {
                try { root.appData = JSON.parse(text); }
                catch (e) { console.warn("AppsPage: " + e); }
            }
        }
    }

    Process {
        id: setter
        stdout: StdioCollector {
            onStreamFinished: {
                const out = text.trim();
                root.message = out === "ok" ? "" : out.replace(/^error: /, "");
                root.reload();
            }
        }
    }

    Text {
        text: "Default apps"
        font.family: "Inter"
        font.pixelSize: 16
        font.weight: Font.DemiBold
        color: Palette.text
        Layout.bottomMargin: 4
    }

    SectionLabel {
        text: "Default apps"
    }

    Card {
        Repeater {
            model: root.rows

            SettingRow {
                id: row
                required property var modelData
                required property int index

                readonly property var entry: root.appData[modelData.key] || ({ current: "", apps: [] })
                // The installed apps, plus the current default if it is a hidden one.
                readonly property var choices: {
                    const list = entry.apps.slice();
                    if (entry.current && !list.some(a => a.id === entry.current))
                        list.unshift({ id: entry.current, name: entry.current.replace(/\.desktop$/, "") });
                    return list;
                }

                icon: modelData.icon
                title: modelData.title
                description: choices.length === 0 ? "No compatible app installed" : modelData.desc
                showDivider: index > 0

                Dropdown {
                    visible: row.choices.length > 0
                    options: row.choices.map(a => a.name)
                    currentIndex: Math.max(0, row.choices.findIndex(a => a.id === row.entry.current))
                    onSelected: function(i, opt) {
                        const app = row.choices[i];
                        if (!app || app.id === row.entry.current)
                            return;
                        setter.command = ["python3", root.script, "set", row.modelData.key, app.id];
                        setter.running = true;
                    }
                }
            }
        }
    }

    Text {
        visible: root.message !== ""
        text: "⚠ " + root.message
        font.family: "Inter"
        font.pixelSize: 12
        color: Palette.muted
    }
}
