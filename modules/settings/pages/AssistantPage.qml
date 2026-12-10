import QtQuick 2.15
import QtQuick.Layouts
import Quickshell
import "../components"

// Settings > Blue Line: Sunbird's AI agent is on its way. Nothing to set yet, only what it is and that it is coming.
ColumnLayout {
    id: root
    spacing: 16
    Layout.fillWidth: true

    property var settings: null

    Text {
        text: "Blue Line"
        font.family: "Inter"
        font.pixelSize: 16
        font.weight: Font.DemiBold
        color: Palette.text
        Layout.bottomMargin: 4
    }

    Card {
        Item {
            Layout.fillWidth: true
            implicitHeight: inner.implicitHeight + 80

        ColumnLayout {
            id: inner
            anchors.centerIn: parent
            spacing: 0

            // the mark: a soft glow that breathes behind the icon
            Item {
                Layout.alignment: Qt.AlignHCenter
                implicitWidth: 96
                implicitHeight: 96

                Rectangle {
                    anchors.centerIn: parent
                    width: 96
                    height: 96
                    radius: 48
                    color: "#338ced"
                    opacity: 0.10
                    SequentialAnimation on scale {
                        loops: Animation.Infinite
                        NumberAnimation { from: 0.85; to: 1.05; duration: 1800; easing.type: Easing.InOutSine }
                        NumberAnimation { from: 1.05; to: 0.85; duration: 1800; easing.type: Easing.InOutSine }
                    }
                }
                Rectangle {
                    anchors.centerIn: parent
                    width: 64
                    height: 64
                    radius: 32
                    color: Qt.rgba(0.2, 0.55, 0.93, 0.18)
                    Icon {
                        anchors.centerIn: parent
                        name: "auto_awesome"
                        size: 30
                        color: "#5ca2f2"
                    }
                }
            }

            Item { implicitHeight: 18 }

            Text {
                Layout.alignment: Qt.AlignHCenter
                text: "Blue Line"
                font.family: "Inter"
                font.pixelSize: 22
                font.weight: Font.DemiBold
                color: Palette.text
            }

            Item { implicitHeight: 6 }

            Text {
                Layout.alignment: Qt.AlignHCenter
                text: "Sunbird's AI agent"
                font.family: "Inter"
                font.pixelSize: 14
                color: Palette.muted
            }

            Item { implicitHeight: 20 }

            Rectangle {
                Layout.alignment: Qt.AlignHCenter
                implicitWidth: soon.implicitWidth + 28
                implicitHeight: 30
                radius: 15
                color: "transparent"
                border.width: 1
                border.color: "#338ced"
                Text {
                    id: soon
                    anchors.centerIn: parent
                    text: "Coming soon"
                    font.family: "Inter"
                    font.pixelSize: 13
                    font.weight: Font.Medium
                    color: "#5ca2f2"
                }
            }
        }
        }
    }
}
