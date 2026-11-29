import QtQuick 2.15
import QtQuick.Layouts

Rectangle {
    id: root
    property var options: []
    property int currentIndex: 0
    property string text: options && options.length > currentIndex && currentIndex >= 0 ? options[currentIndex] : ""
    property bool isOpen: false
    signal selected(int index, string option)

    implicitWidth: row.implicitWidth + 24
    implicitHeight: 32
    color: isOpen || mouseArea.containsMouse ? Palette.cardHover : Palette.page
    border.width: 1
    border.color: isOpen ? Palette.accent : (mouseArea.containsMouse ? Palette.dim : Palette.border)
    radius: 12

    Behavior on color {
        ColorAnimation { duration: 150 }
    }
    Behavior on border.color {
        ColorAnimation { duration: 150 }
    }

    RowLayout {
        id: row
        anchors.centerIn: parent
        spacing: 8

        Text {
            text: root.text
            font.family: "JetBrainsMono Nerd Font"
            font.pixelSize: 12
            color: Palette.text
        }

        Icon {
            name: root.isOpen ? "expand_less" : "expand_more"
            size: 16
            color: Palette.muted
        }
    }

    MouseArea {
        id: mouseArea
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: {
            if (root.isOpen) {
                root.close()
            } else {
                root.open()
            }
        }
    }

    function open() {
        if (!options || options.length === 0) {
            if (root.text !== "") {
                root.options = [root.text]
            } else {
                return
            }
        }

        var win = root.Window.window
        if (win && win.contentItem) {
            popupBackdrop.parent = win.contentItem
            var pos = root.mapToItem(win.contentItem, 0, root.height + 4)
            popupMenu.x = Math.max(8, Math.min(pos.x, win.contentItem.width - popupMenu.width - 8))
            popupMenu.y = Math.min(pos.y, win.contentItem.height - popupMenu.height - 8)
            popupBackdrop.visible = true
            popupBackdrop.focus = true
            root.isOpen = true
        }
    }

    function close() {
        popupBackdrop.visible = false
        root.isOpen = false
    }

    Item {
        id: popupBackdrop
        anchors.fill: parent
        visible: false
        z: 99999

        MouseArea {
            anchors.fill: parent
            onClicked: {
                root.close()
            }
        }

        Keys.onEscapePressed: function(event) {
            root.close()
            event.accepted = true
        }

        Rectangle {
            id: popupMenu
            width: Math.max(root.width, 180)
            implicitHeight: optionsCol.implicitHeight + 8
            radius: 12
            color: Palette.sidebar
            border.width: 1
            border.color: Palette.borderStrong
            clip: true

            ColumnLayout {
                id: optionsCol
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.top: parent.top
                anchors.margins: 4
                spacing: 2

                Repeater {
                    model: root.options

                    Rectangle {
                        id: optItem
                        required property var modelData
                        required property int index
                        Layout.fillWidth: true
                        Layout.preferredHeight: 32
                        radius: 8
                        color: optMouse.containsMouse ? Palette.cardHover : (root.currentIndex === optItem.index ? Palette.card : Palette.transparent)

                        Behavior on color {
                            ColorAnimation { duration: 150 }
                        }

                        RowLayout {
                            anchors.fill: parent
                            anchors.leftMargin: 10
                            anchors.rightMargin: 10
                            spacing: 8

                            Text {
                                text: optItem.modelData
                                font.family: "JetBrainsMono Nerd Font"
                                font.pixelSize: 12
                                color: root.currentIndex === optItem.index ? Palette.accent : (optMouse.containsMouse ? Palette.accent : Palette.muted)
                                Layout.fillWidth: true
                                elide: Text.ElideRight
                            }

                            Icon {
                                name: "check"
                                size: 14
                                color: Palette.accent
                                visible: root.currentIndex === optItem.index
                            }
                        }

                        MouseArea {
                            id: optMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                root.selected(optItem.index, optItem.modelData)
                                root.close()
                            }
                        }
                    }
                }
            }
        }
    }
}
