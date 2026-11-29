import QtQuick
import Quickshell
import Quickshell.Widgets
import qs.theme
import qs.services
import qs.components

// Small media player for the top bar (only while a player exists):
// app icon, previous / play-pause / next, and a thin progress line.
// In a capsule like the clock (user). Hover shows the track as a tooltip.
Item {
    id: root

    readonly property bool shown: Media.hasPlayer
    readonly property real progress: Media.length > 0 ? Math.max(0, Math.min(1, Media.position / Media.length)) : 0
    readonly property string appIcon: {
        // Re-evaluate once the desktop entries have loaded.
        void DesktopEntries.applications.values.length;
        const names = [Media.desktopEntry, Media.identity, (Media.identity || "").toLowerCase(),
                       (Media.identity || "").toLowerCase() + "-browser", (Media.identity || "").toLowerCase() + "-desktop"];
        for (const n of names) {
            if (!n)
                continue;
            const e = DesktopEntries.byId(n) ?? DesktopEntries.heuristicLookup(n);
            if (e?.icon)
                return Quickshell.iconPath(e.icon, true);
        }
        return "";
    }

    visible: shown
    implicitHeight: Tokens.bar.height
    implicitWidth: shown ? row.implicitWidth + 20 : 0

    // MPRIS position only updates when asked; tick while playing and shown.
    Timer {
        running: root.shown && Media.isPlaying
        interval: 1000
        repeat: true
        onTriggered: Media.player?.positionChanged()
    }

    // Capsule like the clock (user).
    Rectangle {
        anchors.verticalCenter: parent.verticalCenter
        width: root.implicitWidth
        height: Tokens.bar.height - 9
        radius: height / 2
        color: Theme.alpha(Theme.primary, 0.09)
        border.width: 1
        border.color: Theme.alpha(Theme.primary, 0.22)
    }

    Row {
        id: row

        anchors.verticalCenter: parent.verticalCenter
        x: 10
        spacing: 6

        // App icon (falls back to a music note).
        Item {
            anchors.verticalCenter: parent.verticalCenter
            width: 18
            height: 18

            IconImage {
                anchors.fill: parent
                visible: root.appIcon !== ""
                source: root.appIcon
                asynchronous: true
            }

            MaterialIcon {
                anchors.centerIn: parent
                visible: root.appIcon === ""
                icon: "graphic_eq"
                size: Tokens.font.size.large
                color: Theme.primary
            }

            MouseArea {
                id: iconMouse

                anchors.fill: parent
                hoverEnabled: true
            }

            StyledText {
                visible: iconMouse.containsMouse || barMouse.containsMouse
                y: parent.height + 8
                x: 0
                text: Media.title + (Media.artist ? " · " + Media.artist : "")
                color: Theme.onSurface
                font.pixelSize: Tokens.font.size.small
                elide: Text.ElideNone
            }
        }

        Ctl { icon: "skip_previous"; enabled: Media.canPrevious; onClick: Media.previous() }
        Ctl { icon: Media.isPlaying ? "pause" : "play_arrow"; big: true; enabled: Media.canTogglePlaying; onClick: Media.togglePlaying() }
        Ctl { icon: "skip_next"; enabled: Media.canNext; onClick: Media.next() }

        // Thin progress line; click to seek when the player allows it.
        Item {
            anchors.verticalCenter: parent.verticalCenter
            width: 72
            height: 12

            Rectangle {
                anchors.verticalCenter: parent.verticalCenter
                width: parent.width
                height: 3
                radius: 1.5
                color: Theme.alpha(Theme.onSurface, 0.15)

                Rectangle {
                    width: parent.width * root.progress
                    height: parent.height
                    radius: parent.radius
                    color: Theme.primary

                    Behavior on width { NumberAnimation { duration: 900; easing.type: Easing.Linear } }
                }
            }

            MouseArea {
                id: barMouse

                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Media.canSeek ? Qt.PointingHandCursor : Qt.ArrowCursor
                onClicked: m => {
                    if (Media.canSeek && Media.length > 0)
                        Media.setPosition(m.x / width * Media.length);
                }
            }
        }
    }

    component Ctl: Item {
        id: c

        property string icon: ""
        property bool big: false
        signal click()

        anchors.verticalCenter: parent ? parent.verticalCenter : undefined
        width: big ? 22 : 18
        height: width
        opacity: enabled ? 1 : 0.35

        MaterialIcon {
            anchors.centerIn: parent
            icon: c.icon
            fill: 1
            size: c.big ? Tokens.font.size.large + 2 : Tokens.font.size.large
            color: cm.containsMouse ? Theme.primary : Theme.onSurface

            Behavior on color { ColorAnimation { duration: 140 } }
        }

        MouseArea {
            id: cm

            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: c.click()
        }
    }
}
