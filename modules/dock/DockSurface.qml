pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Wayland
import qs.config
import qs.services
import "."

PanelWindow {
    id: dock

    required property ShellScreen targetScreen
    screen: dock.targetScreen
    readonly property string screenName: dock.targetScreen ? dock.targetScreen.name : ""

    // The dock lives at the bottom edge only (user decision).
    readonly property string position: "bottom"
    readonly property string edge: "bottom"
    readonly property bool horizontal: dock.edge === "top" || dock.edge === "bottom"

    readonly property bool autohide: Config.dock.autohide
    readonly property real configuredEdgeGap: Math.max(-24, Math.min(64, Number(Config.dock.edgeGap || 0)))
    readonly property real edgeGap: Math.max(0, 8 + dock.configuredEdgeGap)
    readonly property real peek: 3
    readonly property real depth: band.baseSize
    readonly property real headroom: (Config.dock.magnify ? 22 : 0) + (Config.dock.labels ? 30 : 0)

    color: "transparent"
    visible: true
    WlrLayershell.namespace: "sunbird-dock"
    WlrLayershell.layer: dock.autohide ? WlrLayer.Top : WlrLayer.Bottom
    exclusionMode: (!dock.autohide && dock.visible) ? ExclusionMode.Normal : ExclusionMode.Ignore
    exclusiveZone: (!dock.autohide && dock.visible) ? Math.max(0, dock.depth + dock.edgeGap) : 0

    anchors {
        left: dock.horizontal || dock.edge === "left"
        right: dock.horizontal || dock.edge === "right"
        top: !dock.horizontal || dock.edge === "top"
        bottom: !dock.horizontal || dock.edge === "bottom"
    }
    implicitHeight: dock.horizontal ? (dock.depth + dock.edgeGap + dock.headroom) : 0
    implicitWidth: dock.horizontal ? 0 : (dock.depth + dock.edgeGap + dock.headroom)

    // ── Reveal State Machine ──────────────────────────────────────────────────
    readonly property bool monFullscreen: (Hypr.toplevelsModel?.values ?? []).some(t =>
        t.lastIpcObject?.fullscreen && t.monitor?.name === dock.screenName)
    readonly property bool pointerInside: band.hovered || peekHover.hovered
    readonly property bool workspaceEmpty: {
        if (!Config.dock.revealOnEmpty) return false;
        const activeWs = Hypr.workspaces.find(ws => ws.monitor?.name === dock.screenName && ws.id === Hypr.focusedWorkspaceId);
        return activeWs !== undefined && (activeWs.toplevels?.values?.length ?? 0) === 0;
    }
    readonly property bool menuHere: DockService.menuOpen && DockService.menuScreen === dock.screenName
    readonly property bool anyFocused: Hypr.activeWindow !== null
    readonly property bool revealed: {
        if (dock.autohide && dock.monFullscreen)
            return dock.pointerInside;
        return !dock.autohide
            || dock.pointerInside
            || dock.workspaceEmpty
            || !dock.anyFocused
            || band.dragging
            || dock.menuHere;
    }

    readonly property real slideDist: dock.depth + dock.edgeGap - dock.peek
    readonly property real perpRest: (dock.edge === "bottom" || dock.edge === "right") ? dock.headroom : dock.edgeGap
    readonly property int perpSign: (dock.edge === "bottom" || dock.edge === "right") ? 1 : -1
    readonly property real perpPos: dock.perpRest + (dock.revealed ? 0 : dock.perpSign * dock.slideDist)

    Item {
        id: container
        anchors.fill: parent

        DockBand {
            id: band
            edge: dock.edge
            screenName: dock.screenName
            reservedDepth: dock.depth + dock.edgeGap

            x: dock.horizontal ? Math.round((parent.width - band.implicitWidth) / 2) : dock.perpPos
            y: dock.horizontal ? dock.perpPos : Math.round((parent.height - band.implicitHeight) / 2)
            Behavior on x { enabled: !Perf.reduceMotion; NumberAnimation { duration: Motion.menuSlide; easing.type: Motion.menuSlideCurve } }
            Behavior on y { enabled: !Perf.reduceMotion; NumberAnimation { duration: Motion.menuSlide; easing.type: Motion.menuSlideCurve } }
        }

        Item {
            id: peekStrip
            x: dock.horizontal ? band.x : (dock.edge === "left" ? 0 : parent.width - dock.edgeGap)
            y: dock.horizontal ? (dock.edge === "top" ? 0 : parent.height - dock.edgeGap) : band.y
            width: dock.horizontal ? band.width : dock.edgeGap
            height: dock.horizontal ? dock.edgeGap : band.height
            HoverHandler { id: peekHover }
        }
    }

    mask: Region {
        Region {
            x: Math.round(band.x)
            y: Math.round(band.y)
            width: Math.round(band.width)
            height: Math.round(band.height)
        }
        Region {
            x: Math.round(peekStrip.x)
            y: Math.round(peekStrip.y)
            width: Math.round(peekStrip.width)
            height: Math.round(peekStrip.height)
        }
    }
}
