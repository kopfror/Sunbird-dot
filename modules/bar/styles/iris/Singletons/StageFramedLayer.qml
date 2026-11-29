import QtQuick
Item {
    id: root
    anchors.fill: parent
    property bool interactive: true
    property string screenName: ""
    property string edge: "top"
    property real restThickness: 0
    property real screenWidth: 1920
    property real screenHeight: 1080
    readonly property bool framed: false
    function maskRect(x, y, w, h) { return Qt.rect(x, y, w, h); }
}
