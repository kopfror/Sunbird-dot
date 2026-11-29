pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import "Singletons"
import "panels"
import "controlcenter"
import "screens.js" as Screens
import "."

Scope {
    id: root

    required property ShellScreen screen

    readonly property bool isPrimary: {
        var list = Screens.uniqueByName(Quickshell.screens)
        return list.length > 0 && !!root.screen && list[0].name === root.screen.name
    }

    // Per-monitor Bar window
    BarSlot {
        id: barWindow
        screen: root.screen
        root: QsBarTheme

        BarWindowRecovery {
            targetWindow: barWindow
            targetScreen: root.screen
        }
    }

    // Window recovery for transient output drops
    component BarWindowRecovery: Scope {
        id: recovery

        required property var targetWindow
        required property var targetScreen

        property bool pending: false
        property int attempt: 0
        property string reason: ""
        property bool _destroying: false

        Component.onDestruction: {
            _destroying = true
            retryTimer.stop()
            verifyTimer.stop()
        }

        function screenReady() {
            return !_destroying
                && targetScreen !== null
                && targetScreen.name !== ""
                && targetScreen.width > 0
                && targetScreen.height > 0
        }

        function schedule(reason_) {
            if (_destroying || pending) return

            pending = true
            attempt = 0
            reason = reason_
            console.warn("[BarWindowRecovery] window lost: " + reason)
            retryTimer.restart()
        }

        Connections {
            target: recovery.targetWindow

            function onResourcesLost() { recovery.schedule("resourcesLost") }
            function onClosed() { recovery.schedule("closed") }
        }

        readonly property int retryDelay: Math.min(750 * Math.max(1, recovery.attempt), 15000)

        Timer {
            id: retryTimer
            interval: recovery.retryDelay
            repeat: false
            onTriggered: {
                if (!recovery.screenReady()) {
                    retryTimer.restart()
                    return
                }

                recovery.attempt++
                console.warn("[BarWindowRecovery] recreating bar window (attempt "
                             + recovery.attempt + ")")
                recovery.targetWindow.visible = true
                verifyTimer.restart()
            }
        }

        Timer {
            id: verifyTimer
            interval: 1200
            repeat: false
            onTriggered: {
                if (recovery.targetWindow.backingWindowVisible) {
                    console.log("[BarWindowRecovery] bar window recovered after "
                                + recovery.attempt + " attempt(s)")
                    recovery.pending = false
                    recovery.attempt = 0
                    return
                }
                retryTimer.restart()
            }
        }
    }

    // Per-monitor click-to-dismiss layer for popups
    PanelWindow {
        id: dismissLayer

        screen: root.screen
        color: Qt.rgba(0, 0, 0, 0.001)
        anchors { top: true; bottom: true; left: true; right: true }
        exclusionMode: ExclusionMode.Ignore
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.focusable: dismissLayer.visible
        WlrLayershell.keyboardFocus: dismissLayer.visible ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None
        WlrLayershell.namespace: "quickshell-popup-dismiss"
        mask: Region { item: hitArea }

        Rectangle {
            id: hitArea
            x: 0
            y: 0
            width: dismissLayer.width
            height: dismissLayer.height
            color: Qt.rgba(0, 0, 0, 0.001)

            MouseArea {
                anchors.fill: parent
                enabled: dismissLayer.visible
                acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton
                onClicked: QsBarTheme.closePopups()
            }
        }

        visible: QsBarTheme.anyPopupVisible
            && !QsBarTheme.keyboardPopupVisible
            && root.screen
            && root.screen.name !== ""
            && !QsBarTheme.isActivePopupScreenName(root.screen.name)
    }

    property bool _panelsReady: false

    Timer {
        id: panelsDeferTimer
        interval: 150
        repeat: false
        running: root.isPrimary
        onTriggered: root._panelsReady = true
    }

    Component.onDestruction: {
        panelsDeferTimer.stop()
        if (root.isPrimary)
            QsBarTheme.closePopups()
    }

    // Whole-desktop popup panels: instantiated once on the primary screen,
    // deferred and asynchronous so bar switches stay responsive.
    Loader {
        id: desktopPanelsLoader
        active: root.isPrimary && root._panelsReady
        asynchronous: true
        sourceComponent: Component {
            Item {
                id: desktopPanels

                Component.onCompleted: {
                    var barScreens = Screens.uniqueByName(Quickshell.screens)
                        .filter(s => Tokens.barEnabledFor(s.name))
                    if (!QsBarTheme.activePopupScreen && barScreens.length > 0) {
                        QsBarTheme.activatePopupScreen(barScreens[0])
                    }
                }

                TooltipOverlay { root: QsBarTheme }
                DashboardPopup { root: QsBarTheme }
                PowerProfilePanel { root: QsBarTheme }
                MemoryPanel { root: QsBarTheme }
                CpuPanel { root: QsBarTheme }
                GpuPanel { root: QsBarTheme }
                ThermalsPanel { root: QsBarTheme }
                StoragePanel { root: QsBarTheme }
                AiUsagePanel { root: QsBarTheme }
                VolumePanel { root: QsBarTheme }
                NetworkPanel { root: QsBarTheme }
                BluetoothPanel { root: QsBarTheme }
                BatteryPanel { root: QsBarTheme }
                PluginPanel { root: QsBarTheme }
                BrightnessPanel { root: QsBarTheme }
                MprisPanel { root: QsBarTheme }
                WorkspacePanel { root: QsBarTheme }
                ControlCenter { id: controlCenter; root: QsBarTheme }
                TrayMenu { root: QsBarTheme }

                LazyLoader { active: QsBarTheme.pickerStyle === "tanzaku" || QsBarTheme.pickerStyle === "";  ImageCarouselPanel       { root: QsBarTheme } }
                LazyLoader { active: QsBarTheme.pickerStyle === "hearthstone";                           ImageCarouselHearthstone { root: QsBarTheme } }
                LazyLoader { active: QsBarTheme.pickerStyle === "carousel";                              ImageCarouselCarousel    { root: QsBarTheme } }
                LazyLoader { active: QsBarTheme.mediaBrowserVisible && (QsBarTheme.pickerStyle === "tanzaku" || QsBarTheme.pickerStyle === "");  MediaBrowserPanel        { root: QsBarTheme } }
                LazyLoader { active: QsBarTheme.mediaBrowserVisible && QsBarTheme.pickerStyle === "hearthstone";                             MediaBrowserHearthstone  { root: QsBarTheme } }
                LazyLoader { active: QsBarTheme.mediaBrowserVisible && QsBarTheme.pickerStyle === "carousel";                                MediaBrowserCarousel     { root: QsBarTheme } }

                IpcHandler {
                    target: "qsbar"
                    function settings(route: string): void {
                        if (route === "close") controlCenter.close()
                        else controlCenter.open(route)
                    }
                    function layout(): string { return JSON.stringify(QsBarTheme.barLayout) }
                }

                Connections {
                    target: QsBarTheme
                    function onBarSettingsOpenRequested(route) { controlCenter.open(route) }
                }
            }
        }
    }
}
