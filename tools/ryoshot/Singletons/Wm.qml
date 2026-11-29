pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io

// Window and output geometry for ryoshot's click-a-window capture, read once
// from Hyprland at launch (the screen is frozen, so a snapshot is enough).
// Shape matches what Ryoku's Wm provided:
//   windows: [{ x, y, width, height, workspace, focusOrder }]  (global, logical px;
//            lower focusOrder = more recently focused = on top)
//   outputs: [{ name, activeWorkspace }]
Singleton {
    id: root

    property var windows: []
    property var outputs: []

    readonly property QtObject caps: QtObject {
        readonly property bool windowGeometry: root.windows.length > 0
    }

    Process {
        running: true
        command: ["hyprctl", "-j", "clients"]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const list = JSON.parse(text);
                    root.windows = list
                        .filter(c => c.mapped && !c.hidden)
                        .map(c => ({
                            x: c.at[0],
                            y: c.at[1],
                            width: c.size[0],
                            height: c.size[1],
                            workspace: String(c.workspace.id),
                            focusOrder: c.focusHistoryID
                        }));
                } catch (e) {
                    console.warn("ryoshot Wm: cannot read hyprctl clients: " + e);
                }
            }
        }
    }

    Process {
        running: true
        command: ["hyprctl", "-j", "monitors"]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    root.outputs = JSON.parse(text).map(m => ({
                        name: m.name,
                        activeWorkspace: String(m.activeWorkspace.id)
                    }));
                } catch (e) {
                    console.warn("ryoshot Wm: cannot read hyprctl monitors: " + e);
                }
            }
        }
    }
}
