import QtQuick
import qs.theme

// Rectangle defaulting to Theme.surfaceContainer; colour changes animate.
Rectangle {
    color: Theme.surfaceContainer
    radius: Tokens.rounding.none

    Behavior on color {
        ColorAnim {}
    }
}
