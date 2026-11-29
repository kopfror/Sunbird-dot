import QtQuick

Item {
    id: root

    property bool interactive: false
    property string screenName: ""
    property string edge: "top"
    property real restThickness: 0
    property real screenWidth: 0
    property real screenHeight: 0
    property bool framed: false
    property real originX: 0
    property real originY: 0

    readonly property real extent: restThickness
    readonly property Item rest: root

    anchors.fill: parent

    function maskRect(x, y, w, h) {
        return Qt.rect(x, y, w, h);
    }
}
