import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import qs.config
import qs.theme
import qs.services
import qs.components

// Clipboard history (Super+V): everything copied, text and images, newest
// first, from cliphist (started at login by hypr/sunbird.lua).
//   Enter / click   copy the entry back and close
//   Delete          remove the entry from history
//   Esc             close
// IPC: qs -c sunbird ipc call clipboard toggle
Scope {
    id: root

    property bool open: false
    property string query: ""
    property int selected: 0
    // [{ id, text, image }]  image = true for binary image entries
    property var entries: []

    readonly property string cacheDir: (Quickshell.env("XDG_RUNTIME_DIR") || "/tmp") + "/sunbird-clipboard"

    readonly property var shown: {
        const q = root.query.trim().toLowerCase();
        if (!q)
            return root.entries;
        return root.entries.filter(e => !e.image && e.text.toLowerCase().indexOf(q) >= 0);
    }

    function toggle(): void { root.open ? root.hide() : root.show() }
    function show(): void {
        root.query = "";
        root.selected = 0;
        listProc.running = false;
        listProc.running = true;
        root.open = true;
    }
    function hide(): void { root.open = false }

    function copy(entry): void {
        if (!entry) return;
        Quickshell.execDetached(["sh", "-c", "printf '%s\\t\\n' \"$1\" | cliphist decode | wl-copy", "sh", entry.id]);
        root.hide();
    }
    function remove(entry): void {
        if (!entry) return;
        Quickshell.execDetached(["sh", "-c", "printf '%s\\t\\n' \"$1\" | cliphist delete", "sh", entry.id]);
        root.entries = root.entries.filter(e => e.id !== entry.id);
        root.selected = Math.min(root.selected, Math.max(0, root.shown.length - 1));
    }
    function clearAll(): void {
        Quickshell.execDetached(["cliphist", "wipe"]);
        root.entries = [];
    }

    // Lists history and writes small previews of image entries to cacheDir.
    Process {
        id: listProc
        command: ["sh", "-c",
            "mkdir -p \"$1\"; cliphist list | head -n 200 | while IFS=$(printf '\\t') read -r id rest; do " +
            "  case \"$rest\" in '[[ binary data'*) f=\"$1/$id.png\"; [ -s \"$f\" ] || printf '%s\\t\\n' \"$id\" | cliphist decode > \"$f\" 2>/dev/null; esac; " +
            "  printf '%s\\t%s\\n' \"$id\" \"$rest\"; done",
            "sh", root.cacheDir]
        stdout: StdioCollector {
            onStreamFinished: {
                const out = [];
                for (const line of this.text.split("\n")) {
                    const tab = line.indexOf("\t");
                    if (tab <= 0) continue;
                    const id = line.slice(0, tab);
                    const text = line.slice(tab + 1);
                    out.push({ id: id, text: text, image: text.startsWith("[[ binary data") });
                }
                root.entries = out;
            }
        }
    }

    IpcHandler {
        target: "clipboard"
        function toggle(): void { root.toggle() }
        function open(): void { root.show() }
        function close(): void { root.hide() }
    }

    LazyLoader {
        active: root.open

        PanelWindow {
            id: win
            screen: Quickshell.screens.find(s => s.name === (Hypr.focusedMonitor?.name ?? "")) ?? Quickshell.screens[0]
            anchors { top: true; bottom: true; left: true; right: true }
            color: "transparent"
            exclusionMode: ExclusionMode.Ignore
            WlrLayershell.namespace: "sunbird-clipboard"
            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.keyboardFocus: WlrKeyboardFocus.Exclusive

            Rectangle {
                anchors.fill: parent
                color: Qt.rgba(0, 0, 0, 0.3)
                MouseArea { anchors.fill: parent; onClicked: root.hide() }
            }

            Rectangle {
                id: card
                width: Math.min(560, parent.width - 48)
                height: Math.min(620, parent.height - 96)
                anchors.centerIn: parent
                radius: 18
                color: Theme.alpha(Theme.surfaceContainer, 0.97)
                border.width: 1
                border.color: Theme.alpha(Theme.outlineVariant, 0.6)

                // Swallow clicks so they do not reach the scrim.
                MouseArea { anchors.fill: parent }

                ColumnLayout {
                    anchors.fill: parent
                    anchors.margins: 14
                    spacing: 10

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 10

                        MaterialIcon {
                            icon: "content_paste"
                            size: 20
                            color: Theme.onSurfaceVariant
                        }
                        TextInput {
                            id: search
                            Layout.fillWidth: true
                            focus: true
                            color: Theme.onSurface
                            font.pixelSize: 15
                            clip: true
                            onTextChanged: { root.query = text; root.selected = 0 }
                            Text {
                                anchors.fill: parent
                                visible: !search.text
                                text: "Search clipboard"
                                color: Theme.alpha(Theme.onSurface, 0.45)
                                font: search.font
                            }
                            Keys.onPressed: event => {
                                const n = root.shown.length;
                                if (event.key === Qt.Key_Escape) { root.hide(); event.accepted = true; }
                                else if (event.key === Qt.Key_Down) { root.selected = Math.min(n - 1, root.selected + 1); list.positionViewAtIndex(root.selected, ListView.Contain); event.accepted = true; }
                                else if (event.key === Qt.Key_Up) { root.selected = Math.max(0, root.selected - 1); list.positionViewAtIndex(root.selected, ListView.Contain); event.accepted = true; }
                                else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) { root.copy(root.shown[root.selected]); event.accepted = true; }
                                else if (event.key === Qt.Key_Delete) { root.remove(root.shown[root.selected]); event.accepted = true; }
                            }
                        }
                        Rectangle {
                            implicitWidth: clearText.implicitWidth + 16
                            implicitHeight: 26
                            radius: 13
                            color: clearArea.containsMouse ? Theme.alpha(Theme.error, 0.18) : "transparent"
                            visible: root.entries.length > 0
                            Text {
                                id: clearText
                                anchors.centerIn: parent
                                text: "Clear all"
                                color: Theme.error
                                font.pixelSize: 12
                            }
                            MouseArea {
                                id: clearArea
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: root.clearAll()
                            }
                        }
                    }

                    Rectangle { Layout.fillWidth: true; height: 1; color: Theme.alpha(Theme.outlineVariant, 0.5) }

                    ListView {
                        id: list
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        clip: true
                        spacing: 4
                        model: root.shown
                        boundsBehavior: Flickable.StopAtBounds

                        delegate: Rectangle {
                            id: row
                            required property var modelData
                            required property int index
                            width: list.width
                            height: modelData.image ? 96 : Math.min(72, Math.max(40, label.implicitHeight + 20))
                            radius: 10
                            color: index === root.selected ? Theme.alpha(Theme.primary, 0.18)
                                 : rowArea.containsMouse ? Theme.alpha(Theme.onSurface, 0.06) : "transparent"

                            Image {
                                visible: row.modelData.image
                                anchors.left: parent.left
                                anchors.leftMargin: 10
                                anchors.verticalCenter: parent.verticalCenter
                                height: parent.height - 14
                                width: Math.min(parent.width - 60, 200)
                                fillMode: Image.PreserveAspectFit
                                horizontalAlignment: Image.AlignLeft
                                asynchronous: true
                                cache: false
                                sourceSize.height: 160
                                source: row.modelData.image ? "file://" + root.cacheDir + "/" + row.modelData.id + ".png" : ""
                            }
                            Text {
                                id: label
                                visible: !row.modelData.image
                                anchors.left: parent.left
                                anchors.right: del.left
                                anchors.leftMargin: 12
                                anchors.rightMargin: 8
                                anchors.verticalCenter: parent.verticalCenter
                                text: row.modelData.text
                                color: Theme.onSurface
                                font.pixelSize: 13
                                wrapMode: Text.Wrap
                                maximumLineCount: 2
                                elide: Text.ElideRight
                            }
                            MouseArea {
                                id: rowArea
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: root.copy(row.modelData)
                            }
                            // Delete this entry
                            Rectangle {
                                id: del
                                anchors.right: parent.right
                                anchors.rightMargin: 8
                                anchors.verticalCenter: parent.verticalCenter
                                width: 26
                                height: 26
                                radius: 13
                                visible: rowArea.containsMouse || delArea.containsMouse || row.index === root.selected
                                color: delArea.containsMouse ? Theme.alpha(Theme.error, 0.2) : "transparent"
                                MaterialIcon {
                                    anchors.centerIn: parent
                                    icon: "close"
                                    size: 16
                                    color: Theme.onSurfaceVariant
                                }
                                MouseArea {
                                    id: delArea
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: root.remove(row.modelData)
                                }
                            }
                        }

                        Text {
                            anchors.centerIn: parent
                            visible: list.count === 0
                            text: root.entries.length === 0 ? "Nothing copied yet" : "No match"
                            color: Theme.alpha(Theme.onSurface, 0.5)
                            font.pixelSize: 13
                        }
                    }
                }
            }
        }
    }
}
