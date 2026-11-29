pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import "../../common"
import "../bar"
import "../frame"
import "../../closeConfirm"
import "../../regionSelector"

Item {
    id: root

    component CriticalPanelLoader: LazyLoader {
        required property string identifier
        property bool extraCondition: true
        activeAsync: Config.ready
            && (Config.options?.enabledPanels ?? []).includes(identifier)
            && extraCondition
    }

    LazyLoader {
        activeAsync: Config.ready
        component: IrisReservations {}
    }

    CriticalPanelLoader {
        identifier: "irisBar"
        component: IrisBar {}
    }

    // Always-on IPC hosts: the close-window confirmation and the region-capture
    // router (its `region` IPC target is what the compositor keybinds reach).
    LazyLoader {
        activeAsync: Config.ready
        component: CloseConfirm {}
    }

    LazyLoader {
        activeAsync: Config.ready
        component: RegionSelectorRouter {}
    }
}
