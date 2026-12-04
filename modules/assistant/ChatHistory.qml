pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import qs.theme
import qs.services
import qs.components
import "markdown.js" as Md

// Saved chats drawer overlay opened from the ChatView header ("history" icon).
Item {
    id: root

    property bool open: false
    property string confirmingId: ""
    property int timeTick: 0

    signal closeRequested()
    signal chatOpened(string chatId)

    visible: open
    focus: open

    onOpenChanged: {
        if (open) {
            confirmingId = "";
            timeTick += 1;
            Assistant.refreshChats();
            Qt.callLater(() => searchInput.forceActiveFocus());
        } else {
            confirmingId = "";
            searchInput.text = "";
        }
    }

    function normalizeSearch(s: string): string {
        return String(s || "")
            .toLowerCase()
            .replace(/[\u0640\u064B-\u065F\u0670]/g, "")
            .replace(/[أإآٱ]/g, "ا")
            .replace(/ة/g, "ه")
            .replace(/ى/g, "ي");
    }

    function relativeTime(isoStr: string, _tick: int): string {
        if (!isoStr)
            return "";
        const ts = Date.parse(isoStr);
        if (isNaN(ts))
            return "";
        const diffSec = Math.max(0, Math.floor((Date.now() - ts) / 1000));
        if (diffSec < 45)
            return "Just now";
        const mins = Math.floor(diffSec / 60);
        if (mins < 60)
            return mins + "m ago";
        const hrs = Math.floor(mins / 60);
        if (hrs < 24)
            return hrs + "h ago";
        const days = Math.floor(hrs / 24);
        if (days === 1)
            return "Yesterday";
        if (days < 7)
            return days + "d ago";
        const d = new Date(ts);
        const months = ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"];
        return months[d.getMonth()] + " " + d.getDate();
    }

    readonly property var filteredChats: {
        const list = Assistant.chats || [];
        const q = root.normalizeSearch(searchInput.text.trim());
        if (!q)
            return list;
        return list.filter(c => c && root.normalizeSearch(c.title || "").indexOf(q) >= 0);
    }

    Keys.onEscapePressed: event => {
        if (root.confirmingId !== "")
            root.confirmingId = "";
        else
            root.closeRequested();
        event.accepted = true;
    }

    // Click-outside scrim
    MouseArea {
        anchors.fill: parent
        onClicked: root.closeRequested()
    }

    Rectangle {
        id: drawer
        anchors.top: parent.top
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        anchors.topMargin: 48
        anchors.rightMargin: 12
        anchors.bottomMargin: 12
        width: Math.min(340, Math.max(240, parent.width - 24))
        radius: Tokens.rounding.md
        color: Theme.surfaceContainerHighest
        border.width: 1
        border.color: Theme.alpha(Theme.outlineVariant, 0.65)
        clip: true

        // Swallow clicks inside the drawer
        MouseArea {
            anchors.fill: parent
            onClicked: root.confirmingId = ""
        }

        ColumnLayout {
            anchors.fill: parent
            anchors.margins: 10
            spacing: 8

            // Header
            RowLayout {
                Layout.fillWidth: true
                spacing: 6

                MaterialIcon {
                    icon: "history"
                    size: 17
                    color: Theme.primary
                }

                StyledText {
                    Layout.fillWidth: true
                    text: "Saved chats"
                    font.pixelSize: Tokens.font.size.body
                    font.weight: Tokens.font.weight.bold
                    color: Theme.onSurface
                }

                StyledText {
                    visible: (Assistant.chats || []).length > 0
                    text: String((Assistant.chats || []).length)
                    font.family: Tokens.font.family.mono
                    font.pixelSize: Tokens.font.size.tiny + 1
                    color: Theme.onSurfaceVariant
                }

                Rectangle {
                    implicitWidth: 26
                    implicitHeight: 26
                    radius: 13
                    color: closeBtnArea.containsMouse ? Theme.alpha(Theme.onSurface, 0.1) : "transparent"

                    MaterialIcon {
                        anchors.centerIn: parent
                        icon: "close"
                        size: 16
                        color: Theme.onSurfaceVariant
                    }

                    MouseArea {
                        id: closeBtnArea
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.closeRequested()
                    }
                }
            }

            // Search box
            Rectangle {
                Layout.fillWidth: true
                implicitHeight: 34
                radius: Tokens.rounding.sm
                color: Theme.surfaceContainerHigh
                border.width: 1
                border.color: searchInput.activeFocus
                    ? Theme.alpha(Theme.primary, 0.75)
                    : Theme.alpha(Theme.outlineVariant, 0.55)

                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 8
                    anchors.rightMargin: 6
                    spacing: 6

                    MaterialIcon {
                        icon: "search"
                        size: 16
                        color: Theme.onSurfaceVariant
                    }

                    Item {
                        Layout.fillWidth: true
                        Layout.fillHeight: true

                        Text {
                            anchors.left: parent.left
                            anchors.right: parent.right
                            anchors.verticalCenter: parent.verticalCenter
                            visible: searchInput.text.length === 0
                            text: "Search chats…"
                            font.family: Tokens.font.family.sans
                            font.pixelSize: Tokens.font.size.small
                            color: Theme.alpha(Theme.onSurface, 0.45)
                        }

                        TextInput {
                            id: searchInput
                            anchors.fill: parent
                            verticalAlignment: TextInput.AlignVCenter
                            horizontalAlignment: text.length > 0 && Md.isRtl(text)
                                ? TextInput.AlignRight : TextInput.AlignLeft
                            font.family: Tokens.font.family.sans
                            font.pixelSize: Tokens.font.size.small
                            color: Theme.onSurface
                            selectionColor: Theme.alpha(Theme.primary, 0.35)
                            selectedTextColor: Theme.onSurface
                            selectByMouse: true
                            clip: true

                            Keys.onEscapePressed: event => {
                                if (searchInput.text.length > 0)
                                    searchInput.text = "";
                                else
                                    root.closeRequested();
                                event.accepted = true;
                            }
                        }
                    }

                    Rectangle {
                        visible: searchInput.text.length > 0
                        implicitWidth: 20
                        implicitHeight: 20
                        radius: 10
                        color: clearSearchArea.containsMouse ? Theme.alpha(Theme.onSurface, 0.12) : "transparent"

                        MaterialIcon {
                            anchors.centerIn: parent
                            icon: "close"
                            size: 13
                            color: Theme.onSurfaceVariant
                        }

                        MouseArea {
                            id: clearSearchArea
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: searchInput.text = ""
                        }
                    }
                }
            }

            // Notice when saving is turned off
            StyledText {
                visible: !Assistant.saveChats
                Layout.fillWidth: true
                wrapMode: Text.Wrap
                elide: Text.ElideNone
                text: "Saving new chats is turned off in Settings."
                font.pixelSize: Tokens.font.size.tiny + 1
                color: Theme.onSurfaceVariant
            }

            // Empty state
            Item {
                Layout.fillWidth: true
                Layout.fillHeight: true
                visible: root.filteredChats.length === 0

                ColumnLayout {
                    anchors.centerIn: parent
                    width: parent.width - 24
                    spacing: 6

                    MaterialIcon {
                        Layout.alignment: Qt.AlignHCenter
                        icon: searchInput.text.trim().length > 0 ? "search_off" : "forum"
                        size: 26
                        color: Theme.alpha(Theme.onSurfaceVariant, 0.65)
                    }

                    StyledText {
                        Layout.fillWidth: true
                        horizontalAlignment: Text.AlignHCenter
                        wrapMode: Text.Wrap
                        elide: Text.ElideNone
                        text: searchInput.text.trim().length > 0
                            ? "No matching chats"
                            : "No saved chats yet"
                        font.pixelSize: Tokens.font.size.small
                        color: Theme.onSurfaceVariant
                    }
                }
            }

            // Chat list
            Flickable {
                id: listFlick
                Layout.fillWidth: true
                Layout.fillHeight: true
                visible: root.filteredChats.length > 0
                clip: true
                contentWidth: width
                contentHeight: listCol.implicitHeight
                boundsBehavior: Flickable.StopAtBounds

                WheelHandler {
                    acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
                    onWheel: event => {
                        const maxY = Math.max(0, listFlick.contentHeight - listFlick.height);
                        const step = event.pixelDelta.y !== 0
                            ? event.pixelDelta.y * 1.4
                            : event.angleDelta.y / 120 * 120;
                        listFlick.contentY = Math.max(0, Math.min(maxY, listFlick.contentY - step));
                    }
                }

                ColumnLayout {
                    id: listCol
                    width: listFlick.width
                    spacing: 4

                    Repeater {
                        model: root.filteredChats

                        Rectangle {
                            id: chatRow
                            required property var modelData
                            readonly property string cid: String(modelData.id || "")
                            readonly property string chatTitle: String(modelData.title || "Untitled chat")
                            readonly property bool isCurrent: cid !== "" && cid === Assistant.currentChatId
                            readonly property bool isConfirming: cid !== "" && cid === root.confirmingId
                            readonly property bool isRtl: Md.isRtl(chatTitle)

                            Layout.fillWidth: true
                            implicitHeight: rowLayout.implicitHeight + 14
                            radius: Tokens.rounding.sm
                            color: isCurrent
                                ? Theme.alpha(Theme.primary, 0.16)
                                : (rowArea.containsMouse ? Theme.alpha(Theme.onSurface, 0.08) : "transparent")
                            border.width: isCurrent ? 1 : 0
                            border.color: Theme.alpha(Theme.primary, 0.4)

                            MouseArea {
                                id: rowArea
                                anchors.fill: parent
                                hoverEnabled: true
                                enabled: !chatRow.isConfirming
                                cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    root.confirmingId = "";
                                    Assistant.openChat(chatRow.cid);
                                    root.chatOpened(chatRow.cid);
                                    root.closeRequested();
                                }
                            }

                            RowLayout {
                                id: rowLayout
                                anchors.left: parent.left
                                anchors.right: parent.right
                                anchors.verticalCenter: parent.verticalCenter
                                anchors.leftMargin: 10
                                anchors.rightMargin: 6
                                spacing: 6

                                ColumnLayout {
                                    Layout.fillWidth: true
                                    Layout.minimumWidth: 0
                                    spacing: 2

                                    Text {
                                        Layout.fillWidth: true
                                        text: chatRow.chatTitle
                                        textFormat: Text.PlainText
                                        elide: Text.ElideRight
                                        horizontalAlignment: chatRow.isRtl ? Text.AlignRight : Text.AlignLeft
                                        font.family: Tokens.font.family.sans
                                        font.pixelSize: Tokens.font.size.small
                                        font.weight: chatRow.isCurrent
                                            ? Tokens.font.weight.bold
                                            : Tokens.font.weight.medium
                                        color: chatRow.isCurrent ? Theme.primary : Theme.onSurface
                                    }

                                    StyledText {
                                        Layout.fillWidth: true
                                        text: root.relativeTime(String(chatRow.modelData.updated || ""), root.timeTick)
                                        horizontalAlignment: chatRow.isRtl ? Text.AlignRight : Text.AlignLeft
                                        font.pixelSize: Tokens.font.size.tiny
                                        color: Theme.onSurfaceVariant
                                    }
                                }

                                // Delete button (idle state)
                                Rectangle {
                                    visible: !chatRow.isConfirming
                                    implicitWidth: 26
                                    implicitHeight: 26
                                    radius: 13
                                    opacity: (rowArea.containsMouse || delBtnArea.containsMouse) ? 1.0 : 0.45
                                    color: delBtnArea.containsMouse
                                        ? Theme.alpha(Theme.error, 0.18)
                                        : "transparent"

                                    MaterialIcon {
                                        anchors.centerIn: parent
                                        icon: "delete_outline"
                                        size: 16
                                        color: delBtnArea.containsMouse ? Theme.error : Theme.onSurfaceVariant
                                    }

                                    MouseArea {
                                        id: delBtnArea
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: root.confirmingId = chatRow.cid
                                    }
                                }

                                // Inline confirm controls (Delete / Cancel)
                                RowLayout {
                                    visible: chatRow.isConfirming
                                    spacing: 4

                                    Rectangle {
                                        implicitWidth: confirmDelText.implicitWidth + 14
                                        implicitHeight: 24
                                        radius: 12
                                        color: confirmDelArea.containsMouse
                                            ? Theme.error
                                            : Theme.alpha(Theme.error, 0.85)

                                        StyledText {
                                            id: confirmDelText
                                            anchors.centerIn: parent
                                            text: "Delete"
                                            font.pixelSize: Tokens.font.size.tiny + 1
                                            font.weight: Tokens.font.weight.bold
                                            color: Theme.onError
                                        }

                                        MouseArea {
                                            id: confirmDelArea
                                            anchors.fill: parent
                                            hoverEnabled: true
                                            cursorShape: Qt.PointingHandCursor
                                            onClicked: {
                                                const idToDel = chatRow.cid;
                                                root.confirmingId = "";
                                                Assistant.deleteChat(idToDel);
                                            }
                                        }
                                    }

                                    Rectangle {
                                        implicitWidth: cancelDelText.implicitWidth + 12
                                        implicitHeight: 24
                                        radius: 12
                                        color: cancelDelArea.containsMouse
                                            ? Theme.alpha(Theme.onSurface, 0.14)
                                            : Theme.alpha(Theme.onSurface, 0.08)

                                        StyledText {
                                            id: cancelDelText
                                            anchors.centerIn: parent
                                            text: "Cancel"
                                            font.pixelSize: Tokens.font.size.tiny + 1
                                            color: Theme.onSurface
                                        }

                                        MouseArea {
                                            id: cancelDelArea
                                            anchors.fill: parent
                                            hoverEnabled: true
                                            cursorShape: Qt.PointingHandCursor
                                            onClicked: root.confirmingId = ""
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
