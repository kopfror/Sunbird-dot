import QtQuick

Item {
    id: frameLayer

    property bool interactive: false
    property string screenName: ""
    property string edge: "top"
    property real restThickness: 1440
    property real screenWidth: 1920
    property real screenHeight: 1440
    property real originX: 0
    property real originY: 0

    readonly property real extent: restThickness
    readonly property bool framed: false
    readonly property Item rest: frameLayer

    function maskRect(x, y, w, h) {
        return Qt.rect(x, y, w, h);
    }
}
