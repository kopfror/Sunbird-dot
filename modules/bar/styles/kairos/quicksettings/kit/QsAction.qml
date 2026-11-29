import QtQuick
import qs.theme
import "../.." as Kairos

// A compact pill action (Connect, Disconnect, Cancel).
Rectangle {
    id: action

    property string text: ""
    property bool destructive: false
    signal clicked()

    readonly property color fill: Theme.shadow
    readonly property color ink: Theme.isDark ? "#ffffff" : Theme.onSurface
    function dim(a) { return Qt.rgba(action.ink.r, action.ink.g, action.ink.b, a) }

    implicitWidth: label.implicitWidth + 26
    implicitHeight: 30
    radius: 15
    opacity: action.enabled ? 1 : 0.45
    color: action.destructive ? "transparent"
        : hover.hovered ? action.dim(0.20) : action.dim(0.13)
    border.width: action.destructive ? 1 : 0
    border.color: action.dim(hover.hovered ? 0.30 : 0.18)
    Behavior on color {
        enabled: !Kairos.Motion.reduce
        ColorAnimation { duration: Kairos.Motion.fast; easing.type: Kairos.Motion.easeStandard }
    }

    Text {
        id: label
        anchors.centerIn: parent
        text: action.text
        color: action.ink
        font.family: Tokens.font.family.sans
        font.pixelSize: 12
        font.weight: Font.DemiBold
    }

    HoverHandler { id: hover }
    MouseArea {
        anchors.fill: parent
        cursorShape: Qt.PointingHandCursor
        onClicked: action.clicked()
    }
}
