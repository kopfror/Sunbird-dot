import QtQuick
import Quickshell
import qs.theme
import qs.components

// Small label popup next to a bar item: to the right of rail items, or below
// top-bar items (`below: true`). Shown while `shown` is true.
PopupWindow {
    id: root

    required property Item target
    property string text: ""
    property bool shown: false
    property bool below: false

    readonly property int gap: Tokens.spacing.md

    anchor.item: target
    anchor.rect.x: 0
    anchor.rect.y: 0
    anchor.rect.width: below ? target.width : target.width + gap
    anchor.rect.height: below ? target.height + gap : target.height
    anchor.edges: below ? Edges.Bottom : Edges.Right
    anchor.gravity: below ? Edges.Bottom : Edges.Right

    visible: shown && text !== ""
    color: "transparent"
    implicitWidth: label.implicitWidth + 2 * Tokens.padding.md
    implicitHeight: label.implicitHeight + 2 * Tokens.padding.xs

    Rectangle {
        anchors.fill: parent
        radius: Tokens.rounding.sm
        color: Theme.surfaceContainerHigh
        border.width: 1
        border.color: Theme.alpha(Theme.outlineVariant, 0.6)
    }

    StyledText {
        id: label

        anchors.centerIn: parent
        text: root.text
        color: Theme.onSurface
        font.pixelSize: Tokens.font.size.small
        elide: Text.ElideNone
    }
}
