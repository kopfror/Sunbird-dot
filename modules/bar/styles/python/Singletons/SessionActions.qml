pragma Singleton

import QtQuick
import Quickshell

Singleton {
    id: root

    function run(action) {
        const home = Quickshell.env("HOME") || "";
        switch (action) {
        case "lock":
            Quickshell.execDetached([home + "/.config/quickshell/sunbird/scripts/lock.sh"]);
            break;
        case "suspend":
            Quickshell.execDetached(["systemctl", "suspend"]);
            break;
        case "reboot":
            Quickshell.execDetached(["systemctl", "reboot"]);
            break;
        case "shutdown":
        case "poweroff":
            Quickshell.execDetached(["systemctl", "poweroff"]);
            break;
        case "logout":
            Quickshell.execDetached(["hyprctl", "dispatch", "exit"]);
            break;
        case "restart_shell":
            Quickshell.execDetached(["qs", "-c", "sunbird"]);
            break;
        default:
            console.warn("orpheus: unknown session action " + action);
            break;
        }
    }
}
