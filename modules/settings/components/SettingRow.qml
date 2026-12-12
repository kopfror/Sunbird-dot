import QtQuick 2.15
import QtQuick.Layouts
import Quickshell
import Quickshell.Widgets

Rectangle {
    id: root
    property string icon: ""
    // an app's own icon instead (an icon theme name or a file path), drawn in its colours
    property string image: ""
    property string title: ""
    property string description: ""
    property bool showDivider: false
    property bool connected: true
    property string hint: "not connected yet"
    default property alias control: controlLayout.data

    // The first visible row of a card never draws its top divider: the line
    // would cut across the card's rounded top corners.
    readonly property bool firstInCard: {
        const p = root.parent;
        if (!p) return false;
        for (let i = 0; i < p.children.length; i++) {
            const c = p.children[i];
            if (c.visible) return c === root;
        }
        return false;
    }

    Layout.fillWidth: true
    implicitHeight: Math.max(52, rowLayout.implicitHeight + 24)
    color: "transparent"

    Rectangle {
        id: divider
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        height: 1
        color: Palette.border
        visible: root.showDivider && !root.firstInCard
    }

    RowLayout {
        id: rowLayout
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.verticalCenter: parent.verticalCenter
        anchors.leftMargin: 16
        anchors.rightMargin: 16
        spacing: 12

        Icon {
            name: root.icon
            size: 18
            color: Palette.muted
            visible: root.icon !== "" && root.image === ""
            Layout.alignment: Qt.AlignVCenter
        }

        IconImage {
            visible: root.image !== ""
            implicitSize: 24
            Layout.leftMargin: -3                  // a touch wider than the 18 px glyphs: same left edge
            Layout.rightMargin: -3
            Layout.alignment: Qt.AlignVCenter
            source: root.image === "" ? ""
                  : root.image.startsWith("/") ? "file://" + root.image
                  : Quickshell.iconPath(root.image, "application-x-executable")
        }

        ColumnLayout {
            id: textColumn
            spacing: 2
            Layout.fillWidth: true
            Layout.minimumWidth: 0
            Layout.alignment: Qt.AlignVCenter

            Text {
                text: root.title
                font.family: "Inter"
                font.pixelSize: 14
                font.weight: Font.Medium
                color: Palette.text
                wrapMode: Text.Wrap
                elide: Text.ElideRight
                Layout.fillWidth: true
                Layout.minimumWidth: 0
            }

            Text {
                text: root.description
                font.family: "Inter"
                font.pixelSize: 12
                color: Palette.muted
                wrapMode: Text.Wrap
                elide: Text.ElideRight
                visible: root.description !== ""
                Layout.fillWidth: true
                Layout.minimumWidth: 0
            }
        }

        RowLayout {
            spacing: 8
            Layout.alignment: Qt.AlignRight | Qt.AlignVCenter

            Rectangle {
                id: notConnectedBadge
                visible: !root.connected
                radius: 4
                color: Palette.badgeBg
                border.width: 1
                border.color: Palette.borderStrong
                implicitHeight: 20
                implicitWidth: hintText.implicitWidth + 10
                Layout.alignment: Qt.AlignVCenter

                Text {
                    id: hintText
                    anchors.centerIn: parent
                    text: root.hint
                    font.family: "JetBrainsMono Nerd Font"
                    font.pixelSize: 9
                    color: Palette.muted
                }
            }

            RowLayout {
                id: controlLayout
                spacing: 8
                Layout.alignment: Qt.AlignRight | Qt.AlignVCenter
                opacity: root.connected ? 1.0 : 0.4
                enabled: root.connected
            }
        }
    }
}
