pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Effects
import Quickshell
import qs.theme
import qs.components
import "."

Item {
    id: item

    required property var band
    required property real alongCenter
    required property int pinIndex
    required property string className
    required property int ordinal
    readonly property bool pinned: item.pinIndex >= 0

    readonly property bool horizontal: item.band.horizontal
    readonly property string edge: item.band.edge
    readonly property real iconSize: item.band.iconSize

    readonly property int count: DockService.countFor(item.className)
    readonly property bool isActive: DockService.activeClass === item.className
    readonly property color indColor: item.isActive ? Theme.inverseOnSurface : Theme.onSurface

    readonly property real mag: {
        if (!item.band.magnify || !item.band.hovered)
            return 1;
        const t = Math.max(0, 1 - Math.abs(item.alongCenter - item.band.cursorAlong) / item.band.reach);
        return 1 + (item.band.maxScale - 1) * t * t;
    }
    property real bounce: 1

    DockItemChrome {
        anchors.fill: parent
        item: item
        band: item.band
        visible: item.band.style !== "islands"
    }

    Item {
        id: content
        anchors.fill: parent

        property bool shown: false
        Component.onCompleted: content.shown = true
        opacity: content.shown ? 1 : 0
        Behavior on opacity {
            enabled: item.band.animate
            NumberAnimation { duration: Motion.rowFade; easing.type: Motion.rowRevealCurve }
        }

        scale: content.shown ? 1 : 0.3
        transformOrigin: item.horizontal
            ? (item.edge === "bottom" ? Item.Bottom : Item.Top)
            : (item.edge === "right" ? Item.Right : Item.Left)
        Behavior on scale { enabled: item.band.animate; NumberAnimation { duration: Motion.standard; easing.type: Easing.OutBack } }

        transform: [
            Scale {
                origin.x: item.horizontal ? content.width / 2 : (item.edge === "right" ? content.width : 0)
                origin.y: item.horizontal ? (item.edge === "bottom" ? content.height : 0) : content.height / 2
                xScale: item.mag
                yScale: item.mag
                Behavior on xScale { enabled: item.band.magnify && item.band.animate; NumberAnimation { duration: Motion.hover; easing.type: Motion.easeStandard } }
                Behavior on yScale { enabled: item.band.magnify && item.band.animate; NumberAnimation { duration: Motion.hover; easing.type: Motion.easeStandard } }
            },
            Scale {
                origin.x: item.horizontal ? content.width / 2 : (item.edge === "right" ? content.width : 0)
                origin.y: item.horizontal ? (item.edge === "bottom" ? content.height : 0) : content.height / 2
                xScale: item.bounce
                yScale: item.bounce
            }
        ]

        Rectangle {
            id: pill
            visible: item.band.style === "islands"
            anchors.fill: parent
            radius: item.band.radius
            readonly property real frostA: item.band.frost ? 0.6 : 0.94
            color: item.isActive
                ? Qt.rgba(Theme.inverseSurface.r, Theme.inverseSurface.g, Theme.inverseSurface.b, pill.frostA)
                : Qt.rgba(Theme.surfaceContainer.r, Theme.surfaceContainer.g, Theme.surfaceContainer.b, pill.frostA)
            border.width: 1
            border.color: Qt.rgba(Theme.onSurface.r, Theme.onSurface.g, Theme.onSurface.b, 0.12)

            RectangularShadow {
                anchors.fill: parent
                radius: parent.radius
                blur: 12
                spread: 0
                offset: item.horizontal
                    ? Qt.vector2d(0, item.edge === "bottom" ? -2 : 2)
                    : Qt.vector2d(item.edge === "right" ? -2 : 2, 0)
                color: Qt.rgba(Theme.shadow.r, Theme.shadow.g, Theme.shadow.b, 0.5)
                visible: item.band.shadow && !Perf.shadowsDisabled
                z: -1
            }
        }

        Image {
            id: dockIcon
            anchors.centerIn: parent
            width: item.iconSize
            height: item.iconSize
            visible: source !== "" && status === Image.Ready
            source: DockService.iconFor(item.className)
            sourceSize.width: Math.round(item.iconSize * item.band.maxScale)
            sourceSize.height: Math.round(item.iconSize * item.band.maxScale)
            smooth: true
            mipmap: true
            asynchronous: true
            layer.enabled: item.band.style === "seal" && item.count === 0
            layer.effect: MultiEffect {
                saturation: -1
                colorization: 1
                colorizationColor: item.band.bone
            }
        }

        MaterialIcon {
            anchors.centerIn: parent
            visible: !dockIcon.visible
            icon: "apps"
            size: item.iconSize
            color: item.indColor
        }

        // Running indicator dots
        Row {
            spacing: 3
            visible: item.band.style === "islands" && item.count >= 1 && item.count <= 3
            anchors.horizontalCenter: item.horizontal ? parent.horizontalCenter : undefined
            anchors.verticalCenter: item.horizontal ? undefined : parent.verticalCenter
            anchors.bottom: (item.horizontal && item.edge === "bottom") ? parent.bottom : undefined
            anchors.top: (item.horizontal && item.edge === "top") ? parent.top : undefined
            anchors.left: (!item.horizontal && item.edge === "left") ? parent.left : undefined
            anchors.right: (!item.horizontal && item.edge === "right") ? parent.right : undefined
            anchors.margins: 3
            Repeater {
                model: item.count
                delegate: Rectangle { width: 4; height: 4; radius: 2; color: item.indColor }
            }
        }
        Rectangle {
            visible: item.band.style === "islands" && item.count >= 4
            width: item.horizontal ? 14 : 4
            height: item.horizontal ? 4 : 14
            radius: 2
            color: item.indColor
            anchors.horizontalCenter: item.horizontal ? parent.horizontalCenter : undefined
            anchors.verticalCenter: item.horizontal ? undefined : parent.verticalCenter
            anchors.bottom: (item.horizontal && item.edge === "bottom") ? parent.bottom : undefined
            anchors.top: (item.horizontal && item.edge === "top") ? parent.top : undefined
            anchors.left: (!item.horizontal && item.edge === "left") ? parent.left : undefined
            anchors.right: (!item.horizontal && item.edge === "right") ? parent.right : undefined
            anchors.margins: 3
        }
    }

    function launchBounce() {
        if (Perf.reduceMotion)
            return;
        bounceAnim.restart();
    }
    SequentialAnimation {
        id: bounceAnim
        NumberAnimation { target: item; property: "bounce"; to: 1.18; duration: Motion.hover; easing.type: Easing.OutBack }
        NumberAnimation { target: item; property: "bounce"; to: 1; duration: Motion.fast; easing.type: Easing.OutBack }
    }

    HoverHandler {
        cursorShape: Qt.PointingHandCursor
    }

    TapHandler {
        acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton
        onSingleTapped: (eventPoint, button) => {
            if (button === Qt.RightButton) {
                const g = item.mapToGlobal(item.width / 2, item.height / 2);
                DockService.openMenu(item.className, item.pinned, item.count, g.x, g.y, item.band.screenName, item.band.edge, item.band.reservedDepth);
                return;
            }
            if (button === Qt.MiddleButton) {
                DockService.launch(item.className);
                item.launchBounce();
                return;
            }
            if (item.count === 0)
                item.launchBounce();
            DockService.activate(item.className);
        }
    }

    DragHandler {
        id: drag
        enabled: item.pinned
        acceptedButtons: Qt.LeftButton
        target: null
        grabPermissions: PointerHandler.CanTakeOverFromAnything
        onActiveChanged: {
            if (drag.active)
                item.band.beginDrag(item.pinIndex, item.className);
            else
                item.band.endDrag();
        }
        onCentroidChanged: if (drag.active) item.band.dragMove(drag.centroid.scenePosition);
    }
}
