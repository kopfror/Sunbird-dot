pragma ComponentBehavior: Bound

import QtQuick
import "../../../../services"
import "../../../iris/stage"
import ".."

StyledOverlayWidget {
    id: root
    title: Translation.tr("Notifications")
    minimumWidth: 420
    minimumHeight: 500
    contentItem: OverlayBackground {
        radius: root.contentRadius
        IrisCardContent {
            anchors.fill: parent
            kind: "notifications"
            contentActive: root.visible
        }
    }
}
