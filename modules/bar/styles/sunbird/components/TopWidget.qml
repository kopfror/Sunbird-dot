import QtQuick
import Quickshell
import qs.config
import qs.theme
import qs.services
import qs.components
import "." as Local

// One top-bar widget, chosen by name (Config.bar.leftWidgets / centreWidgets):
//   "windowTitle" - active window title (elided to maxWidth)
//   "clock"       - time, with the date when Config.bar.showDate is on
//   "media"       - play/pause + current track (only while a player exists)
//   "layout"      - keyboard layout chip (EN / AR); click switches
Item {
    id: root

    property string name: ""
    property real maxWidth: 360

    readonly property bool hasContent: name === "windowTitle" ? Hypr.activeWindowTitle !== ""
                                     : name === "clock" ? true
                                     : name === "media" ? Media.hasPlayer
                                     : name === "layout" ? Hypr.keyboardLayout !== ""
                                     : false

    implicitHeight: Tokens.bar.height
    implicitWidth: !hasContent ? 0
                 : name === "windowTitle" ? title.width
                 : name === "clock" ? clock.implicitWidth
                 : name === "media" ? mediaMini.implicitWidth
                 : name === "layout" ? layoutChip.width
                 : 0

    StyledText {
        id: title

        visible: root.name === "windowTitle"
        anchors.verticalCenter: parent.verticalCenter
        width: Math.max(0, Math.min(implicitWidth, root.maxWidth))
        text: Hypr.activeWindowTitle
        color: Theme.onSurfaceVariant
        font.pixelSize: Tokens.font.size.small
        font.weight: Tokens.font.weight.medium
        elide: Text.ElideRight
    }

    // Clock: see ModernClock.qml.
    Local.ModernClock {
        id: clock

        visible: root.name === "clock"
        anchors.verticalCenter: parent.verticalCenter
    }

    // Keyboard layout: keyboard icon + EN / AR, no capsule (only the clock
    // has one, so it stands out). Click = next layout.
    Item {
        id: layoutChip

        readonly property string code: {
            const l = Hypr.keyboardLayout.toLowerCase();
            if (l.startsWith("arabic")) return "AR";
            if (l.startsWith("english")) return "EN";
            return Hypr.keyboardLayout.slice(0, 2).toUpperCase();
        }
        readonly property color tint: layoutMouse.containsMouse ? Theme.primary : Theme.onSurfaceVariant

        visible: root.name === "layout" && root.hasContent
        anchors.verticalCenter: parent.verticalCenter
        height: Tokens.bar.height - 9
        width: layoutRow.implicitWidth + 8

        Row {
            id: layoutRow

            anchors.centerIn: parent
            spacing: 5

            MaterialIcon {
                anchors.verticalCenter: parent.verticalCenter
                icon: "keyboard"
                size: Tokens.font.size.large
                color: layoutChip.tint

                Behavior on color { ColorAnimation { duration: 160 } }
            }

            StyledText {
                anchors.verticalCenter: parent.verticalCenter
                text: layoutChip.code
                color: layoutMouse.containsMouse ? Theme.primary : Theme.onSurface
                font.pixelSize: Tokens.font.size.small
                font.weight: Font.DemiBold
                font.letterSpacing: 0.8
                elide: Text.ElideNone

                Behavior on color { ColorAnimation { duration: 160 } }
            }
        }

        MouseArea {
            id: layoutMouse

            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: Quickshell.execDetached(["hyprctl", "switchxkblayout", "all", "next"])
        }
    }

    // Small media player: app icon, prev / play-pause / next, progress line.
    Local.MediaMini {
        id: mediaMini

        visible: root.name === "media" && Media.hasPlayer
        anchors.verticalCenter: parent.verticalCenter
    }
}
