import QtQuick
import QtQuick.Window
import Qt5Compat.GraphicalEffects

// The Sunbird mark: a disc with a Palestinian sunbird cut out of it, drawn in
// one colour (`color`, e.g. the theme accent), like the Telegram mark.
//   SunbirdLogo { size: 20; color: Theme.primary }
Item {
    id: root

    property int size: 20
    property color color: "white"

    implicitWidth: root.size
    implicitHeight: root.size

    Image {
        id: mark
        anchors.fill: parent
        // Small sizes use a clean solid silhouette (the keffiyeh pattern
        // turns to blur below ~48 px); big sizes keep the pattern.
        source: root.size < 48
            ? Qt.resolvedUrl("../assets/logo/sunbird-mono-small-512.png")
            : Qt.resolvedUrl("../assets/logo/sunbird-mono-512.png")
        // Decode at the exact screen pixels it is shown at, so it stays sharp.
        sourceSize.width: Math.ceil(root.size * Screen.devicePixelRatio)
        sourceSize.height: Math.ceil(root.size * Screen.devicePixelRatio)
        fillMode: Image.PreserveAspectFit
        smooth: true
        visible: false
    }
    ColorOverlay {
        anchors.fill: mark
        source: mark
        color: root.color
    }
}
