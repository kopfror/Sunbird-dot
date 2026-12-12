import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Widgets
import qs.config
import qs.theme
import qs.services
import qs.components

// Before big screen mode starts (scripts/big-picture.sh): every app that is not on the allowed list is closed by
// force, so the user agrees first. Lists the apps that would close now. "Don't show this again" skips it from
// then on (Settings > Big screen mode can bring it back). Cancel, Esc or a click outside: the mode does not start.
// With no Steam installed, it asks to install it instead (scripts/steam-install.sh, in a terminal).
// IPC: qs -c sunbird ipc call bigscreen confirm | needSteam
Scope {
    id: root

    property bool open: false
    property string kind: "close"          // "close": the warning before apps close; "steam": Steam is missing
    property bool dontAsk: false
    property var apps: []                  // [{class, title}] from bigscreen.py preview
    property bool loading: false
    readonly property string scripts: Quickshell.shellDir + "/scripts/"

    function show(): void {
        root.kind = "close";
        root.dontAsk = false;
        root.apps = [];
        root.loading = true;
        previewProc.running = true;
        root.open = true;
    }
    function askSteam(): void {
        root.kind = "steam";
        root.loading = false;
        root.open = true;
    }
    function installSteam(): void {
        root.open = false;
        Quickshell.execDetached([Config.general.terminal || "kitty", "-e", root.scripts + "steam-install.sh"]);
    }
    function cancel(): void {
        root.open = false;
    }
    function accept(): void {
        if (root.dontAsk)
            Config.set("bigScreen.skipWarning", true);
        root.open = false;
        Quickshell.execDetached([root.scripts + "big-picture.sh", "--confirmed"]);
    }

    // A window class -> the app's name and icon, from its desktop entry
    function entryFor(cls: string): var {
        return DesktopEntries.heuristicLookup(cls) ?? null;
    }

    Process {
        id: previewProc
        command: ["python3", root.scripts + "bigscreen.py", "preview"]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const seen = {};
                    const list = [];
                    for (const a of JSON.parse(text)) {
                        const e = root.entryFor(a.class);
                        const name = e ? e.name : (a.class || "App");
                        if (seen[name])
                            continue;      // one row per app, however many windows it has
                        seen[name] = true;
                        list.push({ name: name, icon: e ? e.icon : "", title: a.title });
                    }
                    root.apps = list;
                } catch (err) {
                    console.warn("BigScreenWarning: cannot read the apps: " + err);
                }
                root.loading = false;
            }
        }
    }

    IpcHandler {
        target: "bigscreen"
        function confirm(): void { root.show() }
        function needSteam(): void { root.askSteam() }
    }

    LazyLoader {
        active: root.open

        PanelWindow {
            id: win

            screen: Quickshell.screens.find(s => s.name === (Hypr.focusedMonitor?.name ?? "")) ?? Quickshell.screens[0]
            anchors { top: true; bottom: true; left: true; right: true }
            color: "transparent"
            exclusionMode: ExclusionMode.Ignore
            WlrLayershell.namespace: "sunbird-bigscreen-warning"
            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.keyboardFocus: WlrKeyboardFocus.Exclusive

            property real reveal: 0
            Component.onCompleted: reveal = 1
            Behavior on reveal { NumberAnimation { duration: 260; easing.type: Easing.OutCubic } }

            Rectangle {
                anchors.fill: parent
                color: Qt.rgba(0, 0, 0, 0.5)
                opacity: win.reveal
                MouseArea { anchors.fill: parent; onClicked: root.cancel() }
            }

            Item {
                anchors.fill: parent
                focus: true
                Keys.onEscapePressed: root.cancel()
            }

            Rectangle {
                id: card
                anchors.centerIn: parent
                width: 460
                height: body.implicitHeight + 48
                radius: 28
                color: Theme.alpha(Theme.surfaceContainer, 0.98)
                border.width: 1
                border.color: Theme.alpha(Theme.outlineVariant, 0.5)
                opacity: win.reveal
                scale: 0.92 + 0.08 * win.reveal
                transform: Translate { y: 24 * (1 - win.reveal) }

                MouseArea { anchors.fill: parent }   // clicks here do not close

                ColumnLayout {
                    id: body
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.top: parent.top
                    anchors.margins: 24
                    spacing: 14

                    // warning sign
                    Rectangle {
                        Layout.preferredWidth: 52
                        Layout.preferredHeight: 52
                        radius: 26
                        color: root.kind === "steam" ? Theme.alpha(Theme.primary, 0.16) : Theme.alpha(Theme.error, 0.16)
                        MaterialIcon {
                            anchors.centerIn: parent
                            icon: root.kind === "steam" ? "sports_esports" : "warning"
                            size: 28
                            color: root.kind === "steam" ? Theme.primary : Theme.error
                        }
                    }

                    StyledText {
                        text: root.kind === "steam" ? "Big screen mode needs Steam" : "Start big screen mode?"
                        font.pixelSize: 20
                        font.weight: Font.DemiBold
                        color: Theme.onSurface
                    }

                    StyledText {
                        Layout.fillWidth: true
                        wrapMode: Text.WordWrap
                        text: root.kind === "steam"
                            ? "Big screen mode shows Steam Big Picture, and Steam is not installed yet. Install it now? A terminal opens: you type your password, see the download size (about 1.5 GB) and agree before anything downloads."
                            : "To give the game all the memory, every app that is not on your allowed list is closed by force. Anything unsaved in them is lost, and they do not open again by themselves. Steam and Sunbird stay."
                        font.pixelSize: 13
                        lineHeight: 1.15
                        color: Theme.onSurfaceVariant
                    }

                    // the apps that would close now
                    Rectangle {
                        Layout.fillWidth: true
                        Layout.preferredHeight: Math.min(list.contentHeight, 5 * 44) + 16
                        visible: root.kind === "close" && root.apps.length > 0
                        radius: 16
                        color: Theme.alpha(Theme.onSurface, 0.05)

                        ListView {
                            id: list
                            anchors.fill: parent
                            anchors.margins: 8
                            clip: true
                            interactive: contentHeight > height
                            model: root.apps
                            delegate: RowLayout {
                                required property var modelData
                                width: ListView.view.width
                                height: 44
                                spacing: 12

                                IconImage {
                                    Layout.leftMargin: 8
                                    implicitSize: 24
                                    source: Quickshell.iconPath(modelData.icon || "", "application-x-executable")
                                }
                                ColumnLayout {
                                    Layout.fillWidth: true
                                    spacing: 0
                                    StyledText {
                                        Layout.fillWidth: true
                                        text: modelData.name
                                        elide: Text.ElideRight
                                        font.pixelSize: 13
                                        font.weight: Font.DemiBold
                                        color: Theme.onSurface
                                    }
                                    StyledText {
                                        Layout.fillWidth: true
                                        visible: text !== ""
                                        text: modelData.title && modelData.title !== modelData.name ? modelData.title : ""
                                        elide: Text.ElideRight
                                        font.pixelSize: 11
                                        color: Theme.onSurfaceVariant
                                    }
                                }
                                MaterialIcon {
                                    Layout.rightMargin: 8
                                    icon: "close"
                                    size: 16
                                    color: Theme.error
                                }
                            }
                        }
                    }

                    StyledText {
                        visible: root.kind === "close" && root.apps.length === 0
                        Layout.fillWidth: true
                        wrapMode: Text.WordWrap
                        text: root.loading ? "Checking which apps are open…" : "No other apps are open right now, so nothing closes this time."
                        font.pixelSize: 12
                        color: Theme.onSurfaceVariant
                    }

                    // don't show this again
                    Item {
                        visible: root.kind === "close"
                        Layout.topMargin: 2
                        implicitWidth: tickRow.implicitWidth
                        implicitHeight: tickRow.implicitHeight

                        RowLayout {
                            id: tickRow
                            spacing: 10

                            Rectangle {
                                Layout.preferredWidth: 20
                                Layout.preferredHeight: 20
                                radius: 6
                                color: root.dontAsk ? Theme.primary : "transparent"
                                border.width: root.dontAsk ? 0 : 1.5
                                border.color: Theme.alpha(Theme.onSurface, 0.4)
                                Behavior on color { ColorAnimation { duration: 120 } }
                                MaterialIcon {
                                    anchors.centerIn: parent
                                    visible: root.dontAsk
                                    icon: "check"
                                    size: 15
                                    color: Theme.onPrimary
                                }
                            }
                            StyledText {
                                text: "Don't show this again"
                                font.pixelSize: 13
                                color: Theme.onSurface
                            }
                        }
                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: root.dontAsk = !root.dontAsk
                        }
                    }

                    // buttons
                    RowLayout {
                        Layout.fillWidth: true
                        Layout.topMargin: 6
                        spacing: 10

                        Item { Layout.fillWidth: true }

                        Rectangle {
                            implicitWidth: cancelText.implicitWidth + 40
                            implicitHeight: 42
                            radius: 21
                            color: cancelMouse.containsMouse ? Theme.alpha(Theme.onSurface, 0.14) : Theme.alpha(Theme.onSurface, 0.08)
                            Behavior on color { ColorAnimation { duration: 120 } }
                            StyledText {
                                id: cancelText
                                anchors.centerIn: parent
                                text: "Cancel"
                                font.pixelSize: 13
                                font.weight: Font.DemiBold
                                color: Theme.onSurface
                            }
                            MouseArea {
                                id: cancelMouse
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: root.cancel()
                            }
                        }

                        Rectangle {
                            implicitWidth: goText.implicitWidth + 40
                            implicitHeight: 42
                            radius: 21
                            color: root.kind === "steam" ? Theme.primary : Theme.error
                            opacity: root.loading ? 0.5 : (goMouse.containsMouse ? 0.88 : 1)
                            Behavior on opacity { NumberAnimation { duration: 120 } }
                            StyledText {
                                id: goText
                                anchors.centerIn: parent
                                text: root.kind === "steam" ? "Install Steam" : (root.apps.length > 0 ? "Close apps and start" : "Start")
                                font.pixelSize: 13
                                font.weight: Font.DemiBold
                                color: root.kind === "steam" ? Theme.onPrimary : Theme.onError
                            }
                            MouseArea {
                                id: goMouse
                                anchors.fill: parent
                                hoverEnabled: true
                                enabled: !root.loading
                                cursorShape: Qt.PointingHandCursor
                                onClicked: root.kind === "steam" ? root.installSteam() : root.accept()
                            }
                        }
                    }
                }
            }
        }
    }
}
