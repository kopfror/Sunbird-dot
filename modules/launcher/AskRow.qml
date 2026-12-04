import QtQuick
import qs.theme
import qs.components

// Assistant prompt row: "Ask Blue Line" with the user's question (LTR or RTL),
// the auto_awesome glyph, and an "Ask" hint when selected.
Item {
    id: root

    property string question: ""
    property bool rtl: false
    property bool selected: true
    property int padRow: 10

    signal clicked()

    Rectangle {
        anchors.fill: parent
        radius: 9
        visible: root.selected || area.containsMouse
        color: root.selected ? Theme.alpha(Theme.primary, 0.14) : Theme.alpha(Theme.onSurface, 0.05)
        border.width: root.selected ? 1 : 0
        border.color: Theme.alpha(Theme.primary, 0.32)
    }

    MouseArea {
        id: area
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: root.clicked()
    }

    Rectangle {
        id: iconBadge
        anchors.left: parent.left
        anchors.leftMargin: root.padRow
        anchors.verticalCenter: parent.verticalCenter
        width: 24
        height: 24
        radius: 12
        color: Theme.alpha(Theme.primary, 0.18)

        MaterialIcon {
            anchors.centerIn: parent
            icon: "auto_awesome"
            size: 15
            weight: 500
            color: Theme.primary
        }
    }

    Column {
        anchors.left: iconBadge.right
        anchors.leftMargin: 12
        anchors.right: hint.visible ? hint.left : parent.right
        anchors.rightMargin: root.padRow
        anchors.verticalCenter: parent.verticalCenter
        spacing: 1

        StyledText {
            width: parent.width
            text: "Ask Blue Line"
            color: root.selected ? Theme.onSurface : Theme.alpha(Theme.onSurface, 0.88)
            font.weight: root.selected ? Tokens.font.weight.medium : Tokens.font.weight.regular
        }
        StyledText {
            width: parent.width
            textFormat: Text.PlainText
            text: root.question.length > 0 ? root.question : "Type a question…"
            horizontalAlignment: root.rtl ? Text.AlignRight : Text.AlignLeft
            color: Theme.alpha(Theme.onSurfaceVariant, root.selected ? 0.9 : 0.7)
            font.pixelSize: Tokens.font.size.small - 1
        }
    }

    StyledText {
        id: hint
        anchors.right: parent.right
        anchors.rightMargin: root.padRow + 2
        anchors.verticalCenter: parent.verticalCenter
        visible: root.selected
        text: "Ask"
        color: Theme.primary
        font.pixelSize: Tokens.font.size.small - 1
    }
}
