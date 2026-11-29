pragma ComponentBehavior: Bound

import QtQuick
import qs.theme
import qs.services
import "../barkit" as Pill
import ".." as Kairos

// Kairos: the system tray, folded into the island's own hover face instead of
// a separate window. A caret rides in the sliver already left under the date
// wheel; a click grows the pill by exactly the row beneath it.
Item {
    id: flyout

    property color ink: "white"
    property color accent: "white"
    property bool hostActive: false
    onHostActiveChanged: if (!flyout.hostActive) flyout.open = false

    function dim(a) { return Qt.rgba(flyout.ink.r, flyout.ink.g, flyout.ink.b, a); }

    readonly property int itemCount: Tray.count
    property bool open: false

    onItemCountChanged: if (flyout.itemCount === 0) flyout.open = false

    function displayName(item) {
        if (!item) return Kairos.I18n.tr("Tray App");
        var title = String(item.title || "").trim();
        if (title !== "") return title;
        var tip = String(item.tooltipTitle || "").trim();
        if (tip !== "") return tip;
        var fallback = String(item.id || "").trim();
        var slash = fallback.lastIndexOf("/");
        if (slash >= 0 && slash < fallback.length - 1) fallback = fallback.substring(slash + 1);
        fallback = fallback.replace(/^org\.(kde|ayatana|freedesktop)\./i, "").replace(/[_-]+/g, " ");
        return fallback !== "" ? fallback : Kairos.I18n.tr("Tray App");
    }

    readonly property real caretBand: 14
    readonly property real rowH: 26
    readonly property real topPad: 6
    readonly property real bottomPad: 8
    readonly property real listExtra: flyout.itemCount > 0
        ? flyout.topPad + flyout.rowH + flyout.bottomPad : 0

    readonly property real extraHeight: flyout.open ? flyout.listExtra : 0
    readonly property real maxExtra: flyout.topPad + flyout.rowH + flyout.bottomPad

    implicitHeight: flyout.caretBand + flyout.extraHeight

    // ── the caret ────────────────────────────────────────────────────────────
    Item {
        id: caret
        anchors.horizontalCenter: parent.horizontalCenter
        y: 0
        width: 32
        height: flyout.caretBand
        visible: flyout.itemCount > 0

        Pill.MaterialIcon {
            anchors.centerIn: parent
            text: "expand_more"
            color: "white"
            opacity: caretHover.hovered ? 1 : 0.8
            font.pixelSize: 14
            rotation: flyout.open ? 180 : 0
            Behavior on rotation {
                enabled: !Kairos.Motion.reduce
                NumberAnimation { duration: Kairos.Motion.fast; easing.type: Kairos.Motion.easeStandard }
            }
        }

        HoverHandler { id: caretHover }
        MouseArea {
            anchors.fill: parent
            anchors.margins: -4
            cursorShape: Qt.PointingHandCursor
            onClicked: flyout.open = !flyout.open
        }
    }

    // ── the icon row ─────────────────────────────────────────────────────────
    Flickable {
        id: iconStrip
        anchors.horizontalCenter: parent.horizontalCenter
        y: flyout.caretBand + flyout.topPad
        width: Math.max(0, flyout.width - 24)
        height: flyout.rowH
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        visible: flyout.open
        opacity: visible ? 1 : 0
        Behavior on opacity { NumberAnimation { duration: Kairos.Motion.fast } }

        contentWidth: Math.max(width, iconRow.implicitWidth)
        contentHeight: height

        Row {
            id: iconRow
            x: Math.max(0, (iconStrip.width - implicitWidth) / 2)
            height: flyout.rowH
            spacing: 12

            Repeater {
                model: Tray.list

                delegate: Item {
                    id: trayIcon
                    required property var modelData
                    width: 22
                    height: 22
                    anchors.verticalCenter: parent.verticalCenter

                    Image {
                        anchors.centerIn: parent
                        source: trayIcon.modelData.icon || ""
                        sourceSize.width: 16
                        sourceSize.height: 16
                        width: 16
                        height: 16
                        fillMode: Image.PreserveAspectFit
                        smooth: true
                    }

                    Rectangle {
                        visible: trayIcon.modelData.status === "NeedsAttention"
                        width: 6; height: 6; radius: 3
                        color: flyout.accent
                        anchors { right: parent.right; top: parent.top; margins: -1 }
                    }

                    HoverHandler { id: iconHover }
                    Rectangle {
                        anchors.centerIn: parent
                        width: 28; height: 28; radius: 8
                        visible: iconHover.hovered
                        color: flyout.dim(0.10)
                    }

                    MouseArea {
                        anchors.fill: parent
                        anchors.margins: -4
                        cursorShape: Qt.PointingHandCursor
                        acceptedButtons: Qt.LeftButton | Qt.RightButton
                        onClicked: (e) => {
                            if (e.button === Qt.RightButton) {
                                if (trayIcon.modelData.hasMenu)
                                    trayIcon.modelData.secondaryActivate();
                                else
                                    trayIcon.modelData.activate();
                            } else {
                                trayIcon.modelData.activate();
                            }
                        }
                    }
                }
            }
        }
    }
}
