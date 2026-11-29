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

    readonly property string folder: Config.wallpaper.folder.replace(/^~/, Quickshell.env("HOME"))
    property var files: []
    property string mainWallpaper: ""
    property var perMonitorWallpapers: ({})
    property string targetScreen: Quickshell.screens.length ? Quickshell.screens[0].name : ""
    readonly property string current: (Config.wallpaper.perMonitor && targetScreen !== "" && perMonitorWallpapers[targetScreen])
                                      ? perMonitorWallpapers[targetScreen]
                                      : mainWallpaper

    function reload() { lister.running = true; }
    // Picking a wallpaper applies at once (like choosing a default app).
    function setWallpaper(path) {
        const args = [Quickshell.env("HOME") + "/.config/quickshell/sunbird/scripts/apply-wallpaper.sh"];
        if (Config.wallpaper.perMonitor && targetScreen !== "") {
            args.push("--output", targetScreen);
            const next = Object.assign({}, perMonitorWallpapers);
            next[targetScreen] = path;
            perMonitorWallpapers = next;
            if (!mainWallpaper)
                mainWallpaper = path;
        } else {
            mainWallpaper = path;
            perMonitorWallpapers = ({});
        }
        args.push(path);
        Quickshell.execDetached(args);
    }

    Process {
        id: lister
        running: true
        command: ["sh", "-c", 'find "$1" -maxdepth 1 -type f \\( -iname "*.jpg" -o -iname "*.jpeg" -o -iname "*.png" -o -iname "*.webp" -o -iname "*.gif" \\) | sort; echo "@@"; cat "$2/wallpaper" 2>/dev/null; echo "@@"; cat "$2/wallpapers.json" 2>/dev/null',
                  "list", root.folder, Paths.stateDir]
        stdout: StdioCollector {
            onStreamFinished: {
                const parts = text.split("@@");
                root.files = parts[0].split("\n").filter(l => l !== "");
                root.mainWallpaper = (parts[1] || "").trim();
                try {
                    const parsed = JSON.parse((parts[2] || "").trim() || "{}");
                    root.perMonitorWallpapers = (parsed && typeof parsed === "object") ? parsed : ({});
                } catch (e) {
                    root.perMonitorWallpapers = ({});
                }
            }
        }
    }
    onFolderChanged: reload()

    Text {
        text: "Wallpaper"
        font.family: "Inter"
        font.pixelSize: 16
        font.weight: Font.DemiBold
        color: Palette.text
        Layout.bottomMargin: 4
    }

    // ── Wallpapers Grid (real pictures from the wallpaper folder) ──
    SectionLabel {
        text: "Wallpapers" + (root.files.length ? "  ·  " + root.files.length : "")
    }

    // Per-monitor mode: which screen a click sets.
    Segmented {
        visible: Config.wallpaper.perMonitor
        options: Quickshell.screens.map(s => s.name)
        currentIndex: Math.max(0, options.indexOf(root.targetScreen))
        onSelected: function(i, opt) { root.targetScreen = opt; }
    }

    Card {
        Item {
            Layout.fillWidth: true
            implicitHeight: root.files.length ? wallGrid.implicitHeight + 32 : 64

            Text {
                visible: root.files.length === 0
                anchors.centerIn: parent
                text: "No pictures in " + Config.wallpaper.folder
                font.family: "Inter"
                font.pixelSize: 12
                color: Palette.muted
            }

            GridLayout {
                id: wallGrid
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.top: parent.top
                anchors.margins: 16
                columns: 4
                columnSpacing: 10
                rowSpacing: 10

                Repeater {
                    model: root.files

                    Rectangle {
                        id: thumb
                        required property string modelData
                        readonly property bool current: root.current === modelData
                        Layout.fillWidth: true
                        Layout.preferredHeight: width * 9 / 16
                        radius: 10
                        color: Palette.page
                        border.width: current ? 2 : 1
                        border.color: current ? Palette.accent : (thumbMouse.containsMouse ? Palette.borderHover : Palette.border)
                        clip: true

                        Image {
                            anchors.fill: parent
                            anchors.margins: thumb.current ? 2 : 1
                            source: "file://" + thumb.modelData
                            sourceSize.width: 320
                            fillMode: Image.PreserveAspectCrop
                            asynchronous: true
                            cache: true
                        }
                        MouseArea {
                            id: thumbMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: root.setWallpaper(thumb.modelData)
                        }
                    }
                }
            }
        }
    }

    // ── Location & Display ─────────────────────
    SectionLabel {
        text: "Location & display"
        Layout.topMargin: 4
    }

    Card {
        SettingRow {
            icon: "folder"
            title: "Wallpaper folder"
            description: "Folder to scan for wallpapers (images and GIFs)"
            Dropdown {
                readonly property var folders: ["~/Wallpapers", "~/Pictures/Wallpapers", "~/Pictures", "~/livewalls", "/usr/share/backgrounds"]
                options: folders.indexOf(Config.wallpaper.folder) === -1 ? [Config.wallpaper.folder].concat(folders) : folders
                currentIndex: Math.max(0, options.indexOf(Config.wallpaper.folder))
                onSelected: function(i, opt) { root.settings.change("wallpaper.folder", opt); }
            }
        }

        SettingRow {
            icon: "fit_screen"
            title: "Fit mode"
            description: "Scaling behaviour for different aspect ratios"
            showDivider: true
            Segmented {
                readonly property var modes: ["crop", "fit", "no"]
                options: ["Fill", "Fit", "Centre"]
                currentIndex: Math.max(0, modes.indexOf(Config.wallpaper.fit))
                onSelected: function(i, opt) { root.settings.change("wallpaper.fit", modes[i]); }
            }
        }

        SettingRow {
            icon: "desktop_windows"
            title: "Monitor placement"
            description: "Apply background independently or replicate across screens"
            showDivider: true
            Segmented {
                options: ["Same on all", "Per-monitor"]
                currentIndex: Config.wallpaper.perMonitor ? 1 : 0
                onSelected: function(i, opt) { root.settings.change("wallpaper.perMonitor", i === 1); }
            }
        }
    }

    // ── Rotation ───────────────────────────────
    SectionLabel {
        text: "Rotation"
        Layout.topMargin: 4
    }

    Card {
        SettingRow {
            icon: "autorenew"
            title: "Change automatically"
            description: "Switch to a random wallpaper on a timer"
            Toggle {
                checked: Config.wallpaper.auto
                onToggled: function(c) { root.settings.change("wallpaper.auto", c); }
            }
        }

        SettingRow {
            icon: "timer"
            title: "Interval"
            description: "How often the wallpaper changes"
            showDivider: true
            Dropdown {
                readonly property var mins: [5, 15, 60, 1440]
                options: ["Every 5 minutes", "Every 15 minutes", "Every hour", "Daily"]
                currentIndex: Math.max(0, mins.indexOf(Config.wallpaper.intervalMin))
                onSelected: function(i, opt) { root.settings.change("wallpaper.intervalMin", mins[i]); }
            }
        }
    }
}
