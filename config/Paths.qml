pragma Singleton

import QtQuick
import Quickshell

// Well-known filesystem locations, resolved from the XDG environment.
Singleton {
    id: root

    readonly property string home: Quickshell.env("HOME") ?? ""

    // ~/.config/sunbird (user-edited settings)
    readonly property string configDir: (Quickshell.env("XDG_CONFIG_HOME") || `${home}/.config`) + "/sunbird"
    // ~/.local/state/sunbird (generated / runtime state: colours, app usage, ...)
    readonly property string stateDir: (Quickshell.env("XDG_STATE_HOME") || `${home}/.local/state`) + "/sunbird"
    // ~/.cache/sunbird
    readonly property string cacheDir: (Quickshell.env("XDG_CACHE_HOME") || `${home}/.cache`) + "/sunbird"

    readonly property string configFile: `${configDir}/config.json`
    readonly property string colorsFile: `${stateDir}/colors.json`
    readonly property string appUsageFile: `${stateDir}/app-usage.json`

    // Root of this shell checkout (directory containing shell.qml).
    readonly property string shellDir: Quickshell.shellDir
    readonly property string scriptsDir: `${shellDir}/scripts`

    // Strips a file:// prefix so paths can be handed to CLI tools.
    function toLocal(url: string): string {
        return url.startsWith("file://") ? decodeURIComponent(url.slice(7)) : url;
    }
}
