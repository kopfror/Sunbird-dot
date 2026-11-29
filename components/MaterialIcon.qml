import QtQuick
import qs.theme

// Material Symbols glyph by ligature name: MaterialIcon { icon: "wifi" }.
// `fill` (0..1), `grade` and `weight` map to the variable font axes; set
// `size` rather than font.pixelSize so the optical-size axis follows.
StyledText {
    id: root

    property string icon: ""
    property real fill: 0
    property int grade: Theme.isDark ? -25 : 0
    property int weight: 400
    property int size: Tokens.font.size.icon

    text: icon
    font.family: Tokens.font.family.icon
    font.pixelSize: size
    font.variableAxes: ({
            "FILL": root.fill,
            "GRAD": root.grade,
            "opsz": root.size,
            "wght": root.weight
        })
    elide: Text.ElideNone
    horizontalAlignment: Text.AlignHCenter
}
