import QtQuick 2.15
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import "../../components"

ColumnLayout {
    id: root
    spacing: 16
    Layout.fillWidth: true

    readonly property string cacheDir: Quickshell.env("HOME") + "/.cache"
    readonly property string cachePath: cacheDir + "/quickshell_widgets_v2"

    // Default 53-token layout matching modules/bar/styles/qsbar/Theme.qml saveWidgets().
    readonly property var defaultTokens: [
        "1", "1", "1", "1", "1",
        "10", "tanzaku", "0", "0", "1",
        "0", "0", "0", "default", "top", "1",
        "1", "1", "1", "1", "1", "-", "0",
        "text", "sunbird", "sunbird", "0", "0",
        "1", "1", "1", "1", "1", "1", "1", "1", "0",
        "color01", "1", "1", "1", "-", "-", "auto", "0", "-",
        "default", "full", "1", "1", "1", "1", "88"
    ]

    property var tokens: defaultTokens.slice()
    property int wsField: 5

    property string barShellStyle: "full"
    property int barAnim: 1
    property bool barBorderEnabled: true
    property string workspaceStyle: "default"

    readonly property var formChoices: [
        { id: "full", name: "Full" },
        { id: "islands", name: "Islands" },
        { id: "fit", name: "Fit" },
        { id: "dock", name: "Dock" },
        { id: "notch", name: "Notch" }
    ]

    readonly property var animChoices: [
        { v: 0, name: "Off" },
        { v: 1, name: "Stream" },
        { v: 2, name: "Surge" },
        { v: 3, name: "Bolt" },
        { v: 4, name: "Bolt-2" },
        { v: 7, name: "Reactor" },
        { v: 8, name: "Quotes" }
    ]

    readonly property var wsStyleChoices: [
        { id: "default", name: "Default" },
        { id: "numbers", name: "Numbers" },
        { id: "magic", name: "Magic" },
        { id: "kanji", name: "Kanji" },
        { id: "rings", name: "Rings" },
        { id: "aurora", name: "Aurora" }
    ]

    function parseContent(text) {
        const raw = String(text || "").trim();
        if (!raw) {
            tokens = defaultTokens.slice();
            wsField = 5;
        } else {
            const parts = raw.split(/\s+/);
            const wsIdx = (parts.length >= 5 && (parts[4] === "5" || parts[4] === "active" || parts[4] === "10")) ? 4 : 5;
            wsField = wsIdx;
            const padded = parts.slice();
            while (padded.length < wsIdx + 48) {
                const defIdx = padded.length - wsIdx + 5;
                padded.push(defIdx >= 0 && defIdx < defaultTokens.length ? defaultTokens[defIdx] : "0");
            }
            tokens = padded;
        }
        const f = tokens[wsField + 42];
        barShellStyle = (f === "islands" || f === "full" || f === "fit" || f === "dock" || f === "notch") ? f : "full";
        const ba = parseInt(tokens[wsField + 45], 10);
        barAnim = (isFinite(ba) && ba >= 0 && ba <= 8) ? ba : 1;
        barBorderEnabled = tokens[wsField + 43] !== "0";
        const wss = tokens[wsField + 8];
        workspaceStyle = (wss === "numbers" || wss === "magic" || wss === "kanji" || wss === "rings" || wss === "aurora" || wss === "default") ? wss : "default";
    }

    function writeTokens() {
        const next = tokens.slice();
        while (next.length < wsField + 48) {
            const defIdx = next.length - wsField + 5;
            next.push(defIdx >= 0 && defIdx < defaultTokens.length ? defaultTokens[defIdx] : "0");
        }
        next[wsField + 8] = workspaceStyle;
        next[wsField + 42] = barShellStyle;
        next[wsField + 43] = barBorderEnabled ? "1" : "0";
        next[wsField + 45] = String(barAnim);
        tokens = next;
        saveProc.command = ["bash", "-c", "mkdir -p '" + root.cacheDir + "' && echo '" + next.join(" ") + "' > '" + root.cachePath + "'"];
        saveProc.running = false;
        saveProc.running = true;
    }

    FileView {
        id: cacheView
        path: root.cachePath
        watchChanges: true
        printErrors: false
        onLoaded: root.parseContent(cacheView.text())
        onFileChanged: cacheView.reload()
    }

    Process {
        id: saveProc
    }

    SectionLabel {
        text: "QS Bar"
        Layout.topMargin: 4
    }

    Card {
        SettingRow {
            icon: "view_carousel"
            title: "Bar form"
            description: "Outer shape of the bar surface"

            Flow {
                spacing: 6
                Repeater {
                    model: root.formChoices
                    Chip {
                        required property var modelData
                        text: modelData.name
                        checked: root.barShellStyle === modelData.id
                        onClicked: {
                            root.barShellStyle = modelData.id;
                            root.writeTokens();
                        }
                    }
                }
            }
        }

        SettingRow {
            icon: "animation"
            title: "Moving strip"
            description: "Gap animation flowing between bar widgets"
            showDivider: true

            Flow {
                spacing: 6
                Repeater {
                    model: root.animChoices
                    Chip {
                        required property var modelData
                        text: modelData.name
                        checked: root.barAnim === modelData.v
                        onClicked: {
                            root.barAnim = modelData.v;
                            root.writeTokens();
                        }
                    }
                }
            }
        }

        SettingRow {
            icon: "border_outer"
            title: "Outer border"
            description: "Draw a subtle border around the bar shell"
            showDivider: true
            Toggle {
                checked: root.barBorderEnabled
                onToggled: function(c) {
                    root.barBorderEnabled = c;
                    root.writeTokens();
                }
            }
        }

        SettingRow {
            icon: "workspaces"
            title: "Workspace style"
            description: "Visual style of workspace indicators"
            showDivider: true
            Dropdown {
                options: root.wsStyleChoices.map(s => s.name)
                currentIndex: Math.max(0, root.wsStyleChoices.findIndex(s => s.id === root.workspaceStyle))
                onSelected: function(i, opt) {
                    root.workspaceStyle = root.wsStyleChoices[i].id;
                    root.writeTokens();
                }
            }
        }
    }
}
