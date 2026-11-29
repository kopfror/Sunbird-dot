import QtQuick
import qs.theme

// Text with the theme's sans font, body size and onSurface colour.
// Colour changes (e.g. on theme reload) animate.
Text {
    color: Theme.onSurface
    font.family: Tokens.font.family.sans
    font.pixelSize: Tokens.font.size.body
    renderType: Text.NativeRendering
    verticalAlignment: Text.AlignVCenter
    elide: Text.ElideRight

    Behavior on color {
        ColorAnim {}
    }
}
