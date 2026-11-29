import QtQuick
import qs.components
import qs.services
import qs.theme

// A single workspace card showing its number, active/selected highlight, and
// scaled-down window boxes positioned from Hyprland client geometry.
Rectangle {
    id: root

    required property var workspace
    required property var windows
    required property bool isCurrent
    required property bool isSelected
    required property real previewWidth
    required property real previewHeight

    signal activateWorkspace(int workspaceId)
    signal activateWindow(string address)

    readonly property var mon: root.workspace?.monitor ?? Hypr.focusedMonitor ?? Hypr.monitors[0] ?? null
    readonly property var monIpc: mon?.lastIpcObject ?? null
    readonly property real monScale: {
        const s = monIpc?.scale ?? mon?.scale ?? 1;
        return s > 0 ? s : 1;
    }
    readonly property real monX: monIpc?.x ?? mon?.x ?? 0
    readonly property real monY: monIpc?.y ?? mon?.y ?? 0
    readonly property real monW: {
        const w = monIpc?.width ?? mon?.width ?? 1920;
        const logical = w / monScale;
        return logical > 0 ? logical : 1920;
    }
    readonly property real monH: {
        const h = monIpc?.height ?? mon?.height ?? 1080;
        const logical = h / monScale;
        return logical > 0 ? logical : 1080;
    }

    readonly property int cardPadding: Tokens.padding.md
    readonly property int headerHeight: 20

    implicitWidth: root.previewWidth + root.cardPadding * 2
    implicitHeight: root.previewHeight + root.headerHeight + Tokens.spacing.sm + root.cardPadding * 2

    radius: Tokens.rounding.lg
    color: {
        const base = Theme.alpha(Theme.surface, 0.94);
        if (root.isSelected)
            return Theme.layer(base, Theme.primary, 0.12);
        if (cardHover.containsMouse)
            return Theme.layer(base, Theme.onSurface, 0.05);
        return base;
    }
    border.width: 1
    border.color: root.isSelected
        ? Theme.alpha(Theme.primary, 0.55)
        : (root.isCurrent ? Theme.alpha(Theme.outlineVariant, 0.6) : Theme.alpha(Theme.outlineVariant, 0.35))

    Behavior on color {
        ColorAnim {
            duration: Tokens.anim.duration.fast
        }
    }
    Behavior on border.color {
        ColorAnim {
            duration: Tokens.anim.duration.fast
        }
    }

    MouseArea {
        id: cardHover
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: root.activateWorkspace(root.workspace.id)
    }

    // Header: small workspace number at the top.
    Item {
        id: header
        anchors.top: parent.top
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.margins: root.cardPadding
        height: root.headerHeight

        Row {
            anchors.left: parent.left
            anchors.verticalCenter: parent.verticalCenter
            spacing: Tokens.spacing.sm

            StyledText {
                anchors.verticalCenter: parent.verticalCenter
                text: String(root.workspace?.id ?? "")
                font.pixelSize: Tokens.font.size.small
                font.weight: (root.isSelected || root.isCurrent) ? Tokens.font.weight.bold : Tokens.font.weight.medium
                color: root.isSelected ? Theme.primary : (root.isCurrent ? Theme.onSurface : Theme.onSurfaceVariant)
            }

            Rectangle {
                anchors.verticalCenter: parent.verticalCenter
                visible: root.isCurrent
                width: 5
                height: 5
                radius: Tokens.rounding.full
                color: Theme.primary
                opacity: root.isSelected ? 1.0 : 0.7
            }
        }
    }

    // Scaled-down workspace canvas keeping monitor aspect ratio.
    Rectangle {
        id: canvas
        anchors.top: header.bottom
        anchors.topMargin: Tokens.spacing.sm
        anchors.left: parent.left
        anchors.leftMargin: root.cardPadding
        width: root.previewWidth
        height: root.previewHeight
        radius: Tokens.rounding.md
        color: Theme.alpha(Theme.surfaceContainerLow, 0.7)
        border.width: 1
        border.color: Theme.alpha(Theme.outlineVariant, 0.2)
        clip: true

        Repeater {
            model: root.windows

            delegate: Rectangle {
                id: winBox
                required property var modelData

                readonly property var ipc: modelData?.lastIpcObject ?? ({})
                readonly property var at: ipc.at ?? [root.monX, root.monY]
                readonly property var sz: ipc.size ?? [root.monW * 0.5, root.monH * 0.5]
                readonly property string appClass: ipc.class ?? ""
                readonly property string addr: modelData?.address ?? ""
                readonly property bool isActiveWin: Hypr.activeWindow === modelData

                readonly property real scaleX: canvas.width / root.monW
                readonly property real scaleY: canvas.height / root.monH

                readonly property real rawX: ((at[0] ?? root.monX) - root.monX) * scaleX
                readonly property real rawY: ((at[1] ?? root.monY) - root.monY) * scaleY
                readonly property real rawW: (sz[0] ?? 200) * scaleX
                readonly property real rawH: (sz[1] ?? 200) * scaleY

                x: Math.max(2, Math.min(canvas.width - width - 2, Math.round(rawX) + 1))
                y: Math.max(2, Math.min(canvas.height - height - 2, Math.round(rawY) + 1))
                width: Math.max(20, Math.min(canvas.width - 4, Math.round(rawW) - 2))
                height: Math.max(20, Math.min(canvas.height - 4, Math.round(rawH) - 2))
                z: (ipc.floating ? 2 : 1) + (winHover.containsMouse ? 10 : 0)

                radius: Tokens.rounding.xs
                color: winHover.containsMouse
                    ? Theme.layer(Theme.surfaceContainerHighest, Theme.primary, 0.10)
                    : (isActiveWin ? Theme.surfaceContainerHighest : Theme.surfaceContainerHigh)
                border.width: 1
                border.color: winHover.containsMouse
                    ? Theme.alpha(Theme.primary, 0.5)
                    : Theme.alpha(Theme.outlineVariant, 0.35)

                OverviewAppIcon {
                    anchors.centerIn: parent
                    appClass: winBox.appClass
                    size: Math.max(14, Math.min(32, Math.round(Math.min(winBox.width, winBox.height) * 0.45)))
                }

                MouseArea {
                    id: winHover
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: mouse => {
                        mouse.accepted = true;
                        if (winBox.addr)
                            root.activateWindow(winBox.addr);
                        else
                            root.activateWorkspace(root.workspace.id);
                    }
                }
            }
        }
    }
}
