pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Wayland
import qs.config
import qs.theme
import qs.components

// The welcome page: a card over a dimmed desktop. Escape, the X or a click outside closes it.
PanelWindow {
    id: win

    required property var panel
    readonly property bool shown: panel.open && _ready
    property bool _ready: false
    Component.onCompleted: Qt.callLater(() => win._ready = true)

    anchors {
        top: true
        bottom: true
        left: true
        right: true
    }
    color: "transparent"
    exclusionMode: ExclusionMode.Normal
    WlrLayershell.namespace: "sunbird-welcome"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.Exclusive

    // a shell command through Sunbird's own IPC (opens Settings, the launcher...), the page closes first
    function run(step: var): void {
        win.panel.hide();
        Quickshell.execDetached(step.cmd ? step.cmd : ["qs", "-c", "sunbird", "ipc", "call"].concat(step.call));
    }

    readonly property var steps: [
        { icon: "wallpaper", title: "Pick a wallpaper", text: "Colours follow it", keys: "Super W", cmd: [Quickshell.shellDir + "/scripts/wallpaper.sh", "ui"] },
        { icon: "tune", title: "Make it yours", text: "Look, bar, dock, sounds", keys: "Super I", call: ["settings", "toggle"] },
        { icon: "apps", title: "Open an app", text: "Search apps and more", keys: "Super Space", call: ["launcher", "toggle"] },
        { icon: "dashboard", title: "Dashboard", text: "Calendar, weather, media", keys: "Super D", call: ["dashboard", "toggle"] }
    ]

    readonly property var groups: [
        { name: "Everyday", items: [
            ["Super Space", "App launcher"], ["Super D", "Dashboard"], ["Super I", "Settings"],
            ["Super W", "Wallpaper picker"], ["Super Escape", "Power menu"], ["Super L", "Lock the screen"],
            ["Super R", "Restart the shell"], ["Super /", "This page"] ] },
        { name: "Windows", items: [
            ["Super Q", "Terminal"], ["Super E", "Files"], ["Super C", "Close a window"],
            ["Super V", "Float / tile"], ["Super 1-9", "Go to a workspace"], ["Super Shift 1-9", "Move a window there"],
            ["Alt Tab", "Switch windows"], ["Super Tab", "Overview"], ["Super G", "Group windows"] ] },
        { name: "Tools", items: [
            ["Super Shift S", "Screenshot"], ["Super Alt S", "Screenshot a region"],
            ["Super Shift W", "Random wallpaper"] ] }
    ]

    Rectangle {
        anchors.fill: parent
        color: Qt.rgba(0, 0, 0, 0.5)
        opacity: win.shown ? 1 : 0
        Behavior on opacity { Anim {} }
        MouseArea {
            anchors.fill: parent
            onClicked: win.panel.hide()
        }
    }

    Rectangle {
        id: card
        width: Math.min(980, parent.width - 48)
        height: Math.min(content.implicitHeight + 2 * Tokens.padding.xl, parent.height - 48)
        anchors.centerIn: parent
        radius: Tokens.rounding.xl
        color: Theme.surfaceContainer      // solid: the text behind showed through
        border.width: 1
        border.color: Theme.alpha(Theme.outlineVariant, 0.5)
        clip: true
        opacity: win.shown ? 1 : 0
        scale: win.shown ? 1 : 0.96
        Behavior on opacity { Anim {} }
        Behavior on scale { Anim {} }

        focus: true
        Keys.onEscapePressed: win.panel.hide()
        MouseArea { anchors.fill: parent }     // clicks on the card stay on it

        Flickable {
            anchors.fill: parent
            anchors.margins: Tokens.padding.xl
            contentHeight: content.implicitHeight
            clip: true
            boundsBehavior: Flickable.StopAtBounds

            ColumnLayout {
                id: content
                width: parent.width
                spacing: Tokens.spacing.xl

                // ---- header
                RowLayout {
                    Layout.fillWidth: true
                    spacing: Tokens.spacing.lg

                    Rectangle {
                        Layout.preferredWidth: 64
                        Layout.preferredHeight: 64
                        radius: 20
                        color: Theme.alpha(Theme.primary, 0.14)
                        SunbirdLogo {
                            anchors.centerIn: parent
                            size: 38
                            color: Theme.primary
                        }
                    }

                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 2
                        StyledText {
                            text: "Welcome to Sunbird"
                            font.pixelSize: Tokens.font.size.title + 8
                            font.weight: Font.DemiBold
                            color: Theme.onSurface
                        }
                        StyledText {
                            text: "Your desktop is ready. Here are the first steps and the keys worth knowing."
                            font.pixelSize: Tokens.font.size.body
                            color: Theme.onSurfaceVariant
                            Layout.fillWidth: true
                            wrapMode: Text.WordWrap
                        }
                    }

                    Rectangle {
                        Layout.alignment: Qt.AlignTop
                        Layout.preferredWidth: 34
                        Layout.preferredHeight: 34
                        radius: 17
                        color: closeArea.containsMouse ? Theme.alpha(Theme.onSurface, 0.1) : "transparent"
                        MaterialIcon {
                            anchors.centerIn: parent
                            icon: "close"
                            color: Theme.onSurfaceVariant
                        }
                        MouseArea {
                            id: closeArea
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: win.panel.hide()
                        }
                    }
                }

                // ---- first steps
                GridLayout {
                    Layout.fillWidth: true
                    columns: card.width > 760 ? 4 : 2
                    columnSpacing: Tokens.spacing.md
                    rowSpacing: Tokens.spacing.md

                    Repeater {
                        model: win.steps

                        Rectangle {
                            id: step
                            required property var modelData
                            Layout.fillWidth: true
                            Layout.preferredHeight: 128
                            radius: Tokens.rounding.lg
                            color: stepArea.containsMouse ? Theme.alpha(Theme.primary, 0.14) : Theme.alpha(Theme.onSurface, 0.05)
                            border.width: 1
                            border.color: stepArea.containsMouse ? Theme.alpha(Theme.primary, 0.45) : Theme.alpha(Theme.outlineVariant, 0.35)
                            Behavior on color { ColorAnim {} }

                            ColumnLayout {
                                anchors.fill: parent
                                anchors.margins: Tokens.padding.lg
                                spacing: 4
                                MaterialIcon {
                                    icon: step.modelData.icon
                                    size: 26
                                    fill: 1
                                    color: Theme.primary
                                }
                                Item { Layout.fillHeight: true }
                                StyledText {
                                    text: step.modelData.title
                                    font.pixelSize: Tokens.font.size.large
                                    font.weight: Font.DemiBold
                                    color: Theme.onSurface
                                }
                                StyledText {
                                    Layout.fillWidth: true
                                    text: step.modelData.text
                                    font.pixelSize: Tokens.font.size.small
                                    color: Theme.onSurfaceVariant
                                    elide: Text.ElideRight
                                }
                            }
                            KeyChips {
                                anchors.top: parent.top
                                anchors.right: parent.right
                                anchors.margins: Tokens.padding.md
                                keys: step.modelData.keys
                            }
                            MouseArea {
                                id: stepArea
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: win.run(step.modelData)
                            }
                        }
                    }
                }

                // ---- shortcuts
                StyledText {
                    text: "Shortcuts"
                    font.pixelSize: Tokens.font.size.title
                    font.weight: Font.DemiBold
                    color: Theme.onSurface
                }

                GridLayout {
                    Layout.fillWidth: true
                    columns: card.width > 760 ? 3 : 1
                    columnSpacing: Tokens.spacing.lg
                    rowSpacing: Tokens.spacing.lg

                    Repeater {
                        model: win.groups

                        Rectangle {
                            id: group
                            required property var modelData
                            Layout.fillWidth: true
                            Layout.alignment: Qt.AlignTop
                            implicitHeight: groupCol.implicitHeight + 2 * Tokens.padding.lg
                            radius: Tokens.rounding.lg
                            color: Theme.alpha(Theme.onSurface, 0.04)
                            border.width: 1
                            border.color: Theme.alpha(Theme.outlineVariant, 0.3)

                            ColumnLayout {
                                id: groupCol
                                anchors.left: parent.left
                                anchors.right: parent.right
                                anchors.top: parent.top
                                anchors.margins: Tokens.padding.lg
                                spacing: Tokens.spacing.sm

                                StyledText {
                                    text: group.modelData.name
                                    font.pixelSize: Tokens.font.size.small
                                    font.weight: Font.DemiBold
                                    font.letterSpacing: 1
                                    color: Theme.primary
                                }
                                Repeater {
                                    model: group.modelData.items
                                    RowLayout {
                                        id: line
                                        required property var modelData
                                        Layout.fillWidth: true
                                        spacing: Tokens.spacing.md
                                        StyledText {
                                            Layout.fillWidth: true
                                            text: line.modelData[1]
                                            font.pixelSize: Tokens.font.size.small
                                            color: Theme.onSurface
                                            elide: Text.ElideRight
                                        }
                                        KeyChips {
                                            keys: line.modelData[0]
                                        }
                                    }
                                }
                            }
                        }
                    }
                }

                // ---- footer
                RowLayout {
                    Layout.fillWidth: true
                    spacing: Tokens.spacing.md

                    StyledText {
                        Layout.fillWidth: true
                        text: "Open this page again any time with Super + / or from the launcher (search “Welcome”)."
                        font.pixelSize: Tokens.font.size.small
                        color: Theme.onSurfaceVariant
                        wrapMode: Text.WordWrap
                    }

                    // "Don't show again": it stops opening by itself when the computer starts, and closes now
                    Rectangle {
                        implicitWidth: dsText.implicitWidth + 24
                        implicitHeight: 30
                        radius: 15
                        color: dsArea.containsMouse ? Theme.alpha(Theme.onSurface, 0.12) : Theme.alpha(Theme.onSurface, 0.06)
                        border.width: 1
                        border.color: Theme.alpha(Theme.outlineVariant, 0.5)
                        StyledText {
                            id: dsText
                            anchors.centerIn: parent
                            text: "Don't show again"
                            font.pixelSize: Tokens.font.size.small
                            color: Theme.onSurface
                        }
                        MouseArea {
                            id: dsArea
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                win.panel.setAtLogin(false);
                                win.panel.hide();
                            }
                        }
                    }

                    StyledText {
                        text: "Show at login"
                        font.pixelSize: Tokens.font.size.small
                        color: Theme.onSurface
                    }
                    Rectangle {
                        id: sw
                        readonly property bool on: win.panel.atLogin
                        Layout.preferredWidth: 42
                        Layout.preferredHeight: 24
                        radius: 12
                        color: on ? Theme.primary : Theme.alpha(Theme.onSurface, 0.18)
                        Behavior on color { ColorAnim {} }
                        Rectangle {
                            width: 18
                            height: 18
                            radius: 9
                            y: 3
                            x: sw.on ? sw.width - width - 3 : 3
                            color: sw.on ? Theme.onPrimary : Theme.onSurface
                            Behavior on x { Anim {} }
                        }
                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: win.panel.setAtLogin(!sw.on)
                        }
                    }
                }
            }
        }
    }

    // keys drawn as small rounded chips: "Super Shift S" -> [Super] [Shift] [S]
    component KeyChips: Row {
        id: chips
        property string keys: ""
        spacing: 4
        visible: keys !== ""
        Repeater {
            model: chips.keys ? chips.keys.split(" ") : []
            Rectangle {
                id: chip
                required property string modelData
                implicitWidth: chipText.implicitWidth + 14
                implicitHeight: 22
                radius: 6
                color: Theme.alpha(Theme.onSurface, 0.08)
                border.width: 1
                border.color: Theme.alpha(Theme.outlineVariant, 0.5)
                StyledText {
                    id: chipText
                    anchors.centerIn: parent
                    text: chip.modelData
                    font.pixelSize: 11
                    font.family: Config.appearance.fontMono || "JetBrainsMono Nerd Font"
                    color: Theme.onSurface
                }
            }
        }
    }
}
