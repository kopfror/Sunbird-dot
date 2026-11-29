import QtQuick 2.15
import QtQuick.Layouts

RowLayout {
    id: root
    property real value: 0.7
    property real minimumValue: 0
    property real maximumValue: 100
    property string unit: "%"
    property string valueText: ""
    readonly property bool pressed: sliderMouseArea.pressed
    signal moved(real value)

    readonly property string formattedText: {
        if (root.valueText !== "") return root.valueText
        if (root.unit === "%") return Math.round(root.value * 100) + " %"
        var actualVal = Math.round(root.minimumValue + root.value * (root.maximumValue - root.minimumValue))
        return actualVal + (root.unit !== "" ? (" " + root.unit) : "")
    }

    implicitWidth: 200
    implicitHeight: 24
    spacing: 12

    Rectangle {
        id: track
        Layout.fillWidth: true
        Layout.minimumWidth: 120
        height: 6
        radius: 3
        color: sliderMouseArea.containsMouse ? Palette.sliderTrackHover : Palette.sliderTrack
        clip: true

        Behavior on color {
            ColorAnimation { duration: 150 }
        }

        Rectangle {
            anchors.left: parent.left
            anchors.top: parent.top
            anchors.bottom: parent.bottom
            width: Math.max(0, Math.min(track.width, track.width * root.value))
            radius: 3
            color: Palette.accent
        }

        MouseArea {
            id: sliderMouseArea
            anchors.fill: parent
            anchors.topMargin: -8
            anchors.bottomMargin: -8
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            preventStealing: true

            function setFromX(mx) {
                root.value = Math.max(0.0, Math.min(1.0, mx / track.width))
                root.moved(root.value)
            }

            onPressed: function(mouse) {
                setFromX(mouse.x)
            }

            onPositionChanged: function(mouse) {
                if (pressed) {
                    setFromX(mouse.x)
                }
            }

            // The wheel scrolls the page, never the slider (user: values changed
            // by accident while scrolling). Drag or click to change a value.
            onWheel: function(wheel) {
                wheel.accepted = false
            }
        }
    }

    Text {
        text: root.formattedText
        font.family: "JetBrainsMono Nerd Font"
        font.pixelSize: 12
        color: Palette.text
        Layout.preferredWidth: 42
        horizontalAlignment: Text.AlignRight
    }
}
