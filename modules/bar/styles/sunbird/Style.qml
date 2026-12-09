import QtQuick
import QtQuick.Shapes
import Quickshell
import Quickshell.Wayland
import qs.config
import qs.theme
import qs.services
import qs.components
import "components" as C

// Sunbird L-shaped bar: top bar + left rail in one continuous surface.
//
// Per-screen layout (Caelestia pattern):
//   - topReserveZone: reserves 36 px at the top for windows (empty input mask).
//   - leftReserveZone: reserves the rail width (Config.bar.railWidth, default
//     48 px) on the left for windows (empty input mask).
//   - barWindow: draws the continuous L shape and its content; ignores
//     exclusive zones. Its input mask covers the solid top bar and rail.
//
// Content: top bar = left widgets | centre widgets
// (TopWidget.qml); rail = ported Caelestia rail (RailItems.qml,
// Workspaces.qml, StatusIcons.qml, RailData.qml, RailTokens.qml).
Scope {
    id: root

    required property ShellScreen screen

    readonly property C.RailTokens railTokens: C.RailTokens {}
    readonly property C.RailData railData: C.RailData {}

    // Opens a Settings page (same IPC call the other styles use).
    function openSettings(page: string): void {
        Quickshell.execDetached(["qs", "-c", "sunbird", "ipc", "call", "settings", "openPage", page]);
    }

    // Config list values (JsonAdapter `var`) as a plain JS array of strings.
    function _list(v: var): var {
        if (!v)
            return [];
        const out = [];
        for (let i = 0; i < v.length; i++)
            out.push(String(v[i]));
        return out;
    }

    // 1. Top reservation window: keeps 36 px free at the top for windows.
    PanelWindow {
        id: topReserveZone

        screen: root.screen
        anchors {
            top: true
            left: true
            right: true
        }
        implicitHeight: Tokens.bar.topReserve
        exclusionMode: ExclusionMode.Normal
        exclusiveZone: Tokens.bar.topReserve
        mask: Region {}
        color: "transparent"

        WlrLayershell.layer: WlrLayer.Top
        WlrLayershell.namespace: "sunbird-bar-top-reserve"
        WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
    }

    // 2. Left reservation window: keeps the rail width free on the left for windows.
    PanelWindow {
        id: leftReserveZone

        screen: root.screen
        anchors {
            top: true
            bottom: true
            left: true
        }
        implicitWidth: Tokens.bar.railReserve
        exclusionMode: ExclusionMode.Normal
        exclusiveZone: Tokens.bar.railReserve
        mask: Region {}
        color: "transparent"

        WlrLayershell.layer: WlrLayer.Top
        WlrLayershell.namespace: "sunbird-bar-left-reserve"
        WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
    }

    // 3. Drawing window: single L-shaped surface (top bar + left rail).
    PanelWindow {
        id: barWindow

        screen: root.screen
        anchors {
            top: true
            bottom: true
            left: true
            right: true
        }
        exclusionMode: ExclusionMode.Ignore
        color: "transparent"

        WlrLayershell.layer: WlrLayer.Top
        WlrLayershell.namespace: "sunbird-bar"
        WlrLayershell.keyboardFocus: WlrKeyboardFocus.None

        // Mask covers the top bar and solid rail; corner curves pass clicks through.
        mask: Region {
            Region {
                x: 0
                y: 0
                width: barWindow.width
                height: Tokens.bar.height
            }
            Region {
                x: 0
                y: Tokens.bar.height
                width: Tokens.bar.railWidth
                height: Math.max(0, barWindow.height - Tokens.bar.height)
            }
        }

        // Continuous L-shaped shape path.
        Shape {
            id: lShape

            anchors.fill: parent
            preferredRendererType: Shape.CurveRenderer

            readonly property real w: Tokens.bar.railWidth
            readonly property real h: Tokens.bar.height
            readonly property real r: Tokens.bar.filletRadius
            readonly property real fr: Tokens.bar.flareRadius
            readonly property real totalWidth: barWindow.width
            readonly property real totalHeight: barWindow.height

            ShapePath {
                strokeWidth: -1
                strokeColor: "transparent"
                fillColor: Theme.alpha(Theme.surface, 0.94)

                // Top edge: flush to top from left to right.
                startX: 0
                startY: 0
                PathLine { x: lShape.totalWidth; y: 0 }

                // Right edge of top bar: down past the bar height to the flare.
                PathLine { x: lShape.totalWidth; y: lShape.h + lShape.fr }

                // Outward flare into the right screen edge (radius 18), like the
                // rail's flare into the bottom edge.
                PathArc {
                    x: lShape.totalWidth - lShape.fr
                    y: lShape.h
                    radiusX: lShape.fr
                    radiusY: lShape.fr
                    direction: PathArc.Counterclockwise
                }

                // Underside of top bar: left towards the rail, past the fillet.
                PathLine { x: lShape.w + lShape.r; y: lShape.h }

                // Inner concave curve (radius 8): bridges underside to rail right edge.
                PathArc {
                    x: lShape.w
                    y: lShape.h + lShape.r
                    radiusX: lShape.r
                    radiusY: lShape.r
                    direction: PathArc.Counterclockwise
                }

                // Right edge of rail: straight down towards bottom flare.
                PathLine { x: lShape.w; y: lShape.totalHeight - lShape.fr }

                // Outward flare into the bottom screen edge (radius 18).
                PathArc {
                    x: lShape.w + lShape.fr
                    y: lShape.totalHeight
                    radiusX: lShape.fr
                    radiusY: lShape.fr
                    direction: PathArc.Counterclockwise
                }

                // Bottom edge of rail: back to bottom-left corner.
                PathLine { x: 0; y: lShape.totalHeight }

                // Left edge: flush to left edge, back to (0, 0).
                PathLine { x: 0; y: 0 }
            }
        }

        // Top bar content: left widgets | centre widgets (bell removed, user).
        // Widgets come from Config.bar.leftWidgets / centreWidgets
        // ("windowTitle", "clock", "media"); see TopWidget.qml.
        Item {
            id: topBar

            readonly property var leftList: root._list(Config.bar.leftWidgets)
            readonly property var centreList: root._list(Config.bar.centreWidgets)
            readonly property var rightList: root._list(Config.bar.rightWidgets)
            readonly property int pad: Tokens.padding.md

            anchors {
                top: parent.top
                left: parent.left
                right: parent.right
            }
            height: Tokens.bar.height

            Row {
                id: centreRow

                anchors.centerIn: parent
                spacing: Tokens.spacing.xl

                Repeater {
                    model: topBar.centreList

                    C.TopWidget {
                        required property var modelData

                        name: modelData
                        maxWidth: Math.max(0, topBar.width / 3)
                        visible: implicitWidth > 0
                    }
                }
            }

            Row {
                id: rightRow

                anchors {
                    right: parent.right
                    rightMargin: topBar.pad
                    verticalCenter: parent.verticalCenter
                }
                spacing: Tokens.spacing.md

                // Screen recording controls, in a capsule, left of the keyboard (user).
                C.RecordingBar {
                    anchors.verticalCenter: parent.verticalCenter
                }

                // Mic / camera (task 41): always shown, red off / green in use (user).
                C.PrivacyIndicator {
                    anchors.verticalCenter: parent.verticalCenter
                }

                Repeater {
                    model: topBar.rightList

                    C.TopWidget {
                        required property var modelData

                        name: modelData
                        visible: implicitWidth > 0
                    }
                }
            }

            Row {
                id: leftRow

                // Space between the rail edge and the centre group (or the right edge).
                readonly property real available: Math.max(0, (centreRow.width > 0 ? centreRow.x : rightRow.x) - x - topBar.pad)

                anchors {
                    left: parent.left
                    leftMargin: Tokens.bar.railWidth + topBar.pad
                    verticalCenter: parent.verticalCenter
                }
                spacing: Tokens.spacing.xl

                Repeater {
                    model: topBar.leftList

                    C.TopWidget {
                        required property var modelData

                        name: modelData
                        maxWidth: Math.min(420, leftRow.available / Math.max(1, topBar.leftList.length) - (topBar.leftList.length > 1 ? leftRow.spacing : 0))
                        visible: implicitWidth > 0
                    }
                }
            }

            // Sunbird logo in the top-left corner of the L (user); opens the launcher.
            C.RailButton {
                id: cornerLogo

                // Placed by hand by the user (dragged into place, 2026-11-24).
                x: 10
                y: 7
                cell: 30
                tooltipBelow: true
                tooltip: "Launcher"
                onClicked: b => {
                    if (b === Qt.LeftButton)
                        Quickshell.execDetached(["qs", "-c", "sunbird", "ipc", "call", "launcher", "toggle"]);
                }

                SunbirdLogo {
                    anchors.centerIn: parent
                    size: 24
                    color: cornerLogo.hovered ? Theme.primary : Theme.onSurface
                }
            }

        }

        // Left rail content: ported Caelestia RailItems (logo, workspaces,
        // spacer, statusIcons). Width follows Config.bar.railWidth (40..64 px).
        C.RailItems {
            x: 0
            y: Tokens.bar.height
            width: Tokens.bar.railWidth
            height: Math.max(0, barWindow.height - Tokens.bar.height - Tokens.bar.flareRadius)
            tokens: root.railTokens
            showLogo: false
            enabledWidgets: root._list(Config.bar.railWidgets)
            workspaces: root.railData.workspaceView.slots
            activeWorkspace: root.railData.workspaceView.activeIndex
            status: root.railData.status
            windowTitle: root.railData.windowTitle
            windowIcon: root.railData.windowIcon
            trayItems: root.railData.trayItems
            onWorkspaceClicked: id => root.railData.focusWorkspace(id)
            onWorkspaceScrolled: dir => root.railData.cycleWorkspace(dir)
            onLauncherClicked: Quickshell.execDetached(["qs", "-c", "sunbird", "ipc", "call", "launcher", "toggle"])
            onPowerClicked: Quickshell.execDetached(["qs", "-c", "sunbird", "ipc", "call", "session", "toggle"])
            onQuickSettingsClicked: quickSettings.toggle()
            onOpenSettings: page => root.openSettings(page)
        }
    }

    // Small quick-settings popup next to the rail's status icons (task 34).
    C.QuickSettings {
        id: quickSettings

        screen: root.screen
    }

    // Rotating quotes in the free spaces beside the clock (user), in their own small window above the top bar:
    // their motes move all the time, and in the bar's window (the whole screen, the L shape) every step redrew the
    // whole screen (2026-12-09: ~half the shell's and much of Hyprland's idle use). Click-through; loaded only while
    // quotes are on (memory). Same x as the top bar (both start at the screen's left edge).
    PanelWindow {
        id: quotesWindow

        screen: root.screen
        // shown after the bar: a layer shown later sits above it (shown together it ended up under the bar)
        property bool afterBar: false
        visible: Config.bar.quotes && afterBar

        Timer {
            interval: 500
            running: true
            onTriggered: quotesWindow.afterBar = true
        }
        anchors {
            top: true
            left: true
            right: true
        }
        implicitHeight: Tokens.bar.height
        exclusionMode: ExclusionMode.Ignore
        mask: Region {}
        color: "transparent"
        WlrLayershell.layer: WlrLayer.Top
        WlrLayershell.namespace: "sunbird-bar-quotes"
        WlrLayershell.keyboardFocus: WlrKeyboardFocus.None

        Loader {
            anchors.fill: parent
            active: Config.bar.quotes

            sourceComponent: C.QuoteTicker {
                leftStart: leftRow.x + leftRow.width + 20
                leftEnd: centreRow.x - 20
                rightStart: centreRow.x + centreRow.width + 20
                rightEnd: rightRow.x - 20
            }
        }
    }
}
