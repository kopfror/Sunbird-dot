import QtQuick
import "../Singletons"

Row {
    id: step

    property int value: 0
    property alias min: step.from
    property alias max: step.to
    property alias step: step.stepBy
    property int from: 0
    property int to: 100
    property int stepBy: 1
    signal act()
    signal modified(int val)

    spacing: 6

    Rectangle {
        width: 24; height: 24; radius: Tokens.radius; color: Tokens.tint10; border.width: 1; border.color: Tokens.lineSoft
        Text { anchors.centerIn: parent; text: "-"; color: Tokens.ink; font.pixelSize: 14 }
        MouseArea {
            anchors.fill: parent; cursorShape: Qt.PointingHandCursor
            onClicked: {
                step.value = Math.max(step.from, step.value - step.stepBy);
                step.modified(step.value);
                step.act();
            }
        }
    }
    Text {
        anchors.verticalCenter: parent.verticalCenter
        text: String(step.value)
        color: Tokens.ink
        font.family: Tokens.mono
        font.pixelSize: Tokens.fSmall
    }
    Rectangle {
        width: 24; height: 24; radius: Tokens.radius; color: Tokens.tint10; border.width: 1; border.color: Tokens.lineSoft
        Text { anchors.centerIn: parent; text: "+"; color: Tokens.ink; font.pixelSize: 14 }
        MouseArea {
            anchors.fill: parent; cursorShape: Qt.PointingHandCursor
            onClicked: {
                step.value = Math.min(step.to, step.value + step.stepBy);
                step.modified(step.value);
                step.act();
            }
        }
    }
}
