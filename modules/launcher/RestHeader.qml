import QtQuick
import qs.config
import qs.theme
import qs.services
import qs.components

// Resting view header (empty query): clock, greeting and date on a recessed
// panel. Uses the Time service only, no network.
Rectangle {
    id: root

    readonly property string greeting: {
        const h = Time.hours;
        return h < 5 ? "Good night" : h < 12 ? "Good morning" : h < 18 ? "Good afternoon" : "Good evening";
    }

    implicitHeight: 72
    height: implicitHeight
    radius: Tokens.rounding.md
    color: Theme.alpha(Theme.surfaceContainerLowest, 0.45)
    border.width: 1
    border.color: Theme.alpha(Theme.outlineVariant, 0.35)

    StyledText {
        id: clock
        visible: Config.launcher.showClock
        width: visible ? implicitWidth : 0
        anchors.left: parent.left
        anchors.leftMargin: 18
        anchors.verticalCenter: parent.verticalCenter
        text: Time.timeString
        color: Theme.onSurface
        font.pixelSize: Tokens.font.size.headline + 4
        font.weight: Tokens.font.weight.medium
        font.features: ({
                "tnum": 1
            })
    }

    Rectangle {
        id: rule
        visible: Config.launcher.showClock
        anchors.left: clock.right
        anchors.leftMargin: 16
        anchors.verticalCenter: parent.verticalCenter
        width: 1
        height: 32
        color: Theme.alpha(Theme.outlineVariant, 0.6)
    }

    Column {
        anchors.left: Config.launcher.showClock ? rule.right : parent.left
        anchors.leftMargin: Config.launcher.showClock ? 16 : 18
        anchors.right: assistantHint.visible ? assistantHint.left : parent.right
        anchors.rightMargin: assistantHint.visible ? 12 : 18
        anchors.verticalCenter: parent.verticalCenter
        spacing: 2

        StyledText {
            width: parent.width
            visible: Config.launcher.showGreeting
            text: root.greeting
            color: Theme.primary
            font.pixelSize: Tokens.font.size.large
            font.weight: Tokens.font.weight.medium
        }
        StyledText {
            width: parent.width
            text: Time.longDateString
            color: Theme.alpha(Theme.onSurfaceVariant, 0.8)
            font.pixelSize: Tokens.font.size.small
        }
    }

    StyledText {
        id: assistantHint
        visible: Config.assistant.enabled && (!Config.launcher.showClock || root.width >= 480)
        anchors.right: parent.right
        anchors.rightMargin: 16
        anchors.verticalCenter: parent.verticalCenter
        text: "Type ? to ask Blue Line"
        color: Theme.alpha(Theme.onSurfaceVariant, 0.65)
        font.pixelSize: Tokens.font.size.tiny
    }
}
