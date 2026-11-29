import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Widgets
import qs.theme
import qs.services
import qs.components

// Dashboard "Notifications" tab: notification centre with Do Not Disturb
// toggle, Clear all, and scrollable history list.
ColumnLayout {
    id: root

    spacing: Tokens.spacing.lg

    function timeAgo(ms: real, nowMs: real): string {
        const sec = Math.max(0, Math.floor((nowMs - ms) / 1000));
        if (sec < 60) return "Just now";
        const min = Math.floor(sec / 60);
        if (min < 60) return min + "m ago";
        const hr = Math.floor(min / 60);
        if (hr < 24) return hr + "h ago";
        return Math.floor(hr / 24) + "d ago";
    }

    function openNotification(entry, index): void {
        if (entry && entry.notifId !== undefined) {
            const live = Notifications.byId(entry.notifId);
            if (live && live.actions && live.actions.length > 0)
                live.actions[0].invoke();
            else if (live)
                live.dismiss();
        }
        if (index !== undefined && index >= 0)
            Notifications.removeHistory(index);
    }

    function dismissOne(entry, index): void {
        if (entry && entry.notifId !== undefined)
            Notifications.dismiss(entry.notifId);
        if (index !== undefined && index >= 0)
            Notifications.removeHistory(index);
    }

    // ── Header row ──
    RowLayout {
        Layout.fillWidth: true
        Layout.leftMargin: Tokens.padding.xs
        Layout.rightMargin: Tokens.padding.xs
        spacing: Tokens.spacing.md

        StyledText {
            text: Notifications.historyCount > 0
                  ? "Notifications · " + Notifications.historyCount
                  : "Notifications"
            color: Theme.onSurface
            font.pixelSize: Tokens.font.size.large
            font.weight: Tokens.font.weight.bold
        }

        Item { Layout.fillWidth: true }

        // Do not disturb toggle
        Rectangle {
            implicitWidth: dndRow.implicitWidth + Tokens.padding.lg * 2
            implicitHeight: 32
            radius: Tokens.rounding.full
            color: Notifications.doNotDisturb
                   ? Theme.primaryContainer
                   : (dndMa.containsMouse ? Theme.surfaceContainerHigh : Theme.surfaceContainer)
            Behavior on color { ColorAnim {} }

            Row {
                id: dndRow
                anchors.centerIn: parent
                spacing: Tokens.spacing.sm
                MaterialIcon {
                    anchors.verticalCenter: parent.verticalCenter
                    icon: Notifications.doNotDisturb ? "notifications_off" : "notifications_active"
                    size: 16
                    color: Notifications.doNotDisturb ? Theme.onPrimaryContainer : Theme.onSurfaceVariant
                }
                StyledText {
                    anchors.verticalCenter: parent.verticalCenter
                    text: "Do not disturb"
                    font.pixelSize: Tokens.font.size.small
                    font.weight: Notifications.doNotDisturb ? Tokens.font.weight.bold : Tokens.font.weight.medium
                    color: Notifications.doNotDisturb ? Theme.onPrimaryContainer : Theme.onSurfaceVariant
                }
            }

            MouseArea {
                id: dndMa
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: Notifications.setDoNotDisturb(!Notifications.doNotDisturb)
            }
        }

        // Clear all
        Rectangle {
            visible: Notifications.historyCount > 0
            implicitWidth: clearRow.implicitWidth + Tokens.padding.lg * 2
            implicitHeight: 32
            radius: Tokens.rounding.full
            color: clearMa.containsMouse ? Theme.surfaceContainerHigh : Theme.surfaceContainer
            Behavior on color { ColorAnim {} }

            Row {
                id: clearRow
                anchors.centerIn: parent
                spacing: Tokens.spacing.sm
                MaterialIcon {
                    anchors.verticalCenter: parent.verticalCenter
                    icon: "clear_all"
                    size: 16
                    color: Theme.onSurfaceVariant
                }
                StyledText {
                    anchors.verticalCenter: parent.verticalCenter
                    text: "Clear all"
                    font.pixelSize: Tokens.font.size.small
                    font.weight: Tokens.font.weight.medium
                    color: Theme.onSurfaceVariant
                }
            }

            MouseArea {
                id: clearMa
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: {
                    Notifications.dismissAll();
                    Notifications.clearHistory();
                }
            }
        }
    }

    // ── Empty state ──
    Item {
        visible: Notifications.historyCount === 0
        Layout.fillWidth: true
        Layout.preferredHeight: 160

        ColumnLayout {
            anchors.centerIn: parent
            spacing: Tokens.spacing.md

            MaterialIcon {
                Layout.alignment: Qt.AlignHCenter
                icon: "notifications_none"
                size: 40
                color: Theme.onSurfaceVariant
                opacity: 0.6
            }
            StyledText {
                Layout.alignment: Qt.AlignHCenter
                text: "No notifications"
                font.pixelSize: Tokens.font.size.body
                color: Theme.onSurfaceVariant
            }
        }
    }

    // ── Scrollable notification list ──
    Flickable {
        visible: Notifications.historyCount > 0
        Layout.fillWidth: true
        Layout.preferredHeight: Math.min(360, listCol.implicitHeight)
        contentHeight: listCol.implicitHeight
        clip: true
        interactive: listCol.implicitHeight > height
        boundsBehavior: Flickable.StopAtBounds
        flickableDirection: Flickable.VerticalFlick

        Column {
            id: listCol
            width: parent.width
            spacing: Tokens.spacing.md

            Repeater {
                model: Notifications.history

                delegate: Rectangle {
                    id: card
                    required property var model
                    required property int index

                    width: listCol.width
                    height: cardRow.implicitHeight + Tokens.padding.md * 2
                    radius: Tokens.rounding.lg
                    color: itemMa.containsMouse ? Theme.surfaceContainerHigh : Theme.surfaceContainer
                    border.width: 1
                    border.color: model.urgency === "Critical"
                                  ? Theme.alpha(Theme.error, 0.5)
                                  : Theme.alpha(Theme.outlineVariant, 0.3)
                    Behavior on color { ColorAnim {} }

                    MouseArea {
                        id: itemMa
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.openNotification(card.model, card.index)
                    }

                    RowLayout {
                        id: cardRow
                        anchors {
                            left: parent.left
                            right: parent.right
                            top: parent.top
                            margins: Tokens.padding.md
                        }
                        spacing: Tokens.spacing.md

                        // App icon / fallback
                        Item {
                            Layout.preferredWidth: 36
                            Layout.preferredHeight: 36
                            Layout.alignment: Qt.AlignTop

                            IconImage {
                                id: appIcon
                                anchors.centerIn: parent
                                implicitSize: 32
                                visible: status === Image.Ready
                                source: card.model.appIcon ? Quickshell.iconPath(card.model.appIcon, true) : ""
                            }

                            Rectangle {
                                anchors.fill: parent
                                radius: Tokens.rounding.full
                                visible: !appIcon.visible
                                color: card.model.urgency === "Critical"
                                       ? Theme.alpha(Theme.error, 0.16)
                                       : Theme.alpha(Theme.primary, 0.16)
                                MaterialIcon {
                                    anchors.centerIn: parent
                                    icon: card.model.urgency === "Critical" ? "priority_high" : "notifications"
                                    size: 18
                                    color: card.model.urgency === "Critical" ? Theme.error : Theme.primary
                                }
                            }
                        }

                        // Content
                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: Tokens.spacing.xs

                            RowLayout {
                                Layout.fillWidth: true
                                spacing: Tokens.spacing.sm
                                StyledText {
                                    Layout.fillWidth: true
                                    text: card.model.appName || "App"
                                    color: Theme.onSurfaceVariant
                                    font.pixelSize: Tokens.font.size.small
                                    font.weight: Tokens.font.weight.medium
                                    elide: Text.ElideRight
                                }
                                StyledText {
                                    text: root.timeAgo(card.model.time, Time.date.getTime())
                                    color: Theme.onSurfaceVariant
                                    font.pixelSize: Tokens.font.size.tiny
                                }
                            }

                            StyledText {
                                Layout.fillWidth: true
                                text: card.model.summary || ""
                                color: Theme.onSurface
                                font.pixelSize: Tokens.font.size.body
                                font.weight: Tokens.font.weight.bold
                                elide: Text.ElideRight
                                visible: text !== ""
                            }

                            StyledText {
                                Layout.fillWidth: true
                                text: card.model.body || ""
                                color: Theme.onSurfaceVariant
                                font.pixelSize: Tokens.font.size.small
                                wrapMode: Text.WordWrap
                                maximumLineCount: 3
                                elide: Text.ElideRight
                                visible: text !== ""
                            }
                        }

                        // Dismiss (x) button
                        Rectangle {
                            Layout.preferredWidth: 26
                            Layout.preferredHeight: 26
                            Layout.alignment: Qt.AlignTop
                            radius: Tokens.rounding.full
                            color: xMa.containsMouse ? Theme.alpha(Theme.onSurface, 0.1) : "transparent"

                            MaterialIcon {
                                anchors.centerIn: parent
                                icon: "close"
                                size: 16
                                color: xMa.containsMouse ? Theme.onSurface : Theme.onSurfaceVariant
                            }

                            MouseArea {
                                id: xMa
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: root.dismissOne(card.model, card.index)
                            }
                        }
                    }
                }
            }
        }
    }
}
