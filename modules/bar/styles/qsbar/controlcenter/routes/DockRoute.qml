import QtQuick
import "../kit"
import "../../modules"
import "../../ui"
import "../../Singletons"

Item {
    id: page
    property var root
    property var cc
    readonly property var tk: page.cc ? page.cc.tokens : null
    readonly property real colW: Math.min(page.width, page.tk ? page.tk.contentW : 640)
    implicitHeight: col.implicitHeight

    function openStageEditor() {
        if (page.cc)
            page.cc.close()
        Spawn.run(["qs", "-c", "sunbird", "ipc", "call", "settings", "openPage", "Dock"])
    }

    Flickable {
        anchors.fill: parent
        contentWidth: width
        contentHeight: col.implicitHeight
        clip: true
        boundsBehavior: Flickable.StopAtBounds

        Column {
            id: col
            width: page.colW
            spacing: page.tk ? page.tk.sectionGap : 16

            Entrance {
                width: page.colW
                index: 0
                SettingCard {
                    width: page.colW
                    title: I18n.tr("DOCK")
                    kana: "\u53f0"

                    SettingRow {
                        anchors.left: parent.left
                        anchors.right: parent.right
                        block: true
                        label: I18n.tr("The dock has its own page in Sunbird Settings")
                        desc: I18n.tr("Style, size, auto-hide and pinned apps.")
                        source: I18n.tr("Settings")
                        Btn {
                            anchors.left: parent.left
                            anchors.verticalCenter: parent.verticalCenter
                            text: I18n.tr("OPEN DOCK SETTINGS")
                            primary: true
                            onAct: page.openStageEditor()
                        }
                    }
                }
            }
        }
    }
}
