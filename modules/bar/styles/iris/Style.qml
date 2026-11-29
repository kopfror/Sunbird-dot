pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import "inir"
import "inir/modules/common"
import "inir/modules/iris"
import "inir/modules/iris/critical"
import "inir/services"
import "screens.js" as Screens

Scope {
    id: root

    required property ShellScreen screen

    readonly property bool isPrimary: {
        const screens = Screens.uniqueByName(Quickshell.screens);
        if (screens.length === 0) return true;
        const primary = Quickshell.screens.find(s => s.name.startsWith("eDP")) ?? screens[0];
        return !root.screen || (primary && primary.name === root.screen.name) || (screens[0].name === root.screen.name);
    }

    Loader {
        active: root.isPrimary
        asynchronous: true
        sourceComponent: Component {
            Item {
                // The critical tier: the bar/island, the reservations surface.
                ShellIrisCriticalPanels {}

                // The deferred tier: side panels, popups, studio, settings,
                // OSD, session, Spotlight, cheatsheet and floating tools.
                Loader {
                    active: Config.ready && GlobalStates.deferredPanelsReady
                    asynchronous: true
                    sourceComponent: Component { ShellIrisPanelsImpl {} }
                }

                Component.onCompleted: {
                    GlobalStates.shellEntryReady = false
                    GlobalStates.deferredPanelsReady = false
                    if (Config.ready)
                        entryTimer.restart()
                }

                Component.onDestruction: {
                    entryTimer.stop()
                    deferredTimer.stop()
                    warmServicesTimer.stop()
                    GlobalStates.shellEntryReady = false
                    GlobalStates.deferredPanelsReady = false
                }

                Timer {
                    id: entryTimer
                    interval: Appearance.animationsEnabled ? 200 : 0
                    onTriggered: {
                        GlobalStates.shellEntryReady = true
                        deferredTimer.start()
                    }
                }

                Timer {
                    id: deferredTimer
                    interval: 500
                    onTriggered: {
                        GlobalStates.deferredPanelsReady = true
                        warmServicesTimer.start()
                    }
                }

                // Warm action/keybind singletons after deferred panels settle so
                // their transitive service imports never stall the bar switch.
                Timer {
                    id: warmServicesTimer
                    interval: 600
                    onTriggered: {
                        void GlobalActions.allActions
                        void KeybindCatalogue.categories
                    }
                }

                Connections {
                    target: Config
                    function onReadyChanged() {
                        if (Config.ready && !GlobalStates.shellEntryReady)
                            entryTimer.restart()
                    }
                }
            }
        }
    }
}
