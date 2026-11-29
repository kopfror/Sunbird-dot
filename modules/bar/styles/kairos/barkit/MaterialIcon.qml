import QtQuick
import qs.theme

// Material Symbols icon component supporting ligature text, icon alias, and variable axes.
Text {
    id: root

    property alias icon: root.text
    property alias size: root.font.pixelSize
    property real fill: 0
    property int grade: Theme.isDark ? -25 : 0
    property int weight: 400

    color: Theme.onSurface
    font.family: Tokens.font.family.icon
    font.pixelSize: Tokens.font.size.icon
    font.variableAxes: ({
        "FILL": root.fill,
        "GRAD": root.grade,
        "wght": root.weight
    })
    elide: Text.ElideNone
    horizontalAlignment: Text.AlignHCenter
    verticalAlignment: Text.AlignVCenter
}
