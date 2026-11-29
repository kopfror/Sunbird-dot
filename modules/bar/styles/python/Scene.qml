// Python: the serpantinum shell, ported from Serpantinum by ilyamiro
// (https://github.com/ilyamiro/serpantinum), GNU AGPL-3.0-or-later.
//
// A top or edge bar of pill widgets that open into one morphing stage:
// network, sound, calendar, media, a system panel, a floating quick-actions
// rail, a dock and a song pill, with the style's own settings guide. Ryoku
// loads a barstyle Scene once per monitor via Frame's Loader; like QS Bar and
// the frame family, this Scene hosts the whole-desktop system once on the
// primary output. The bar's own Variants still fan one band per screen; a
// screen whose bar is hidden in the Hub gets no band.
//
// Ryogami, ryoshot, qylock, the launcher selected in Ryoku Settings, the
// clipboard, Super+Escape sidebar, Hub, updates, idle and the shared dock and
// desktop-widget hosts stay Ryoku-owned. Python provides its own bar settings,
// policy prompt, banners and OSD while the style is active.
//
// Every surface below keeps Serpantinum's layout and motion; only the data
// plane (the window-manager seam, the daemon's settings store, the palette
// and the shell's live services) and the Ryoku-owned surfaces differ.
//
// This file is part of Python. Python is free software: you can redistribute
// it and/or modify it under the terms of the GNU Affero General Public
// License as published by the Free Software Foundation, either version 3 of
// the License, or (at your option) any later version.

pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import "."
import "Singletons" as ShellServices
import "guide" as PythonGuide
import "polkit" as PythonPolkit
import "screens.js" as Screens
import qs.config as Sb

Item {
    id: scene

    // The screen, set by Frame's per-monitor Loader.
    property var modelData: null

    width: 0
    height: 0

    // Host the single system on exactly one Scene: the primary output, the
    // first entry of the shared deduped screen list.
    // With Settings > Bars > "primary screen only" that is the laptop screen
    // (the one Sunbird gives this Scene), not simply the first in the list.
    readonly property bool isPrimary: {
        const list = Screens.uniqueByName(Quickshell.screens)
        if (!scene.modelData || list.length === 0) return false
        const host = Sb.Config.bar.monitors === "primary" ? Screens.primaryName(Quickshell.screens) : list[0].name
        return host === scene.modelData.name
    }

    property bool _extrasReady: false

    Timer {
        id: extrasDeferTimer
        interval: 150
        repeat: false
        running: scene.isPrimary
        onTriggered: scene._extrasReady = true
    }

    Component.onDestruction: extrasDeferTimer.stop()

    Loader {
        active: scene.isPrimary
        asynchronous: true
        sourceComponent: Component {
            Bar {}
        }
    }

    Loader {
        active: scene.isPrimary && scene._extrasReady
        asynchronous: true
        sourceComponent: Component {
            Item {
                Main {}
                PopoutManager {}

                PythonGuide.SettingsWindow { id: settingsHost }
                PythonPolkit.PythonPolkit {}

                Connections {
                    target: ShellServices.ShellState
                    function onSurfaceRequested(id, mon, ctx) {
                        if (id === "python-settings")
                            settingsHost.toggle();
                    }
                }

                Loader {
                    active: Config.getSetting("general", {}).quickactions !== false
                    asynchronous: true
                    sourceComponent: Floating {}
                }
            }
        }
    }
}
