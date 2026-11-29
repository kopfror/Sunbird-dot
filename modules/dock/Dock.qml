pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import qs.config
import "."

Scope {
    id: root

    property ShellScreen screen: null
    property bool enabled: Config.dock.enabled

    Variants {
        model: root.screen ? [root.screen] : Quickshell.screens

        Scope {
            id: perScreen
            required property ShellScreen modelData

            Loader {
                active: root.enabled
                sourceComponent: Component {
                    DockSurface {
                        targetScreen: perScreen.modelData
                    }
                }
            }

            Loader {
                active: DockService.menuOpen && DockService.menuScreen === perScreen.modelData.name
                sourceComponent: Component {
                    DockMenuOverlay {
                        screen: perScreen.modelData
                    }
                }
            }
        }
    }
}
