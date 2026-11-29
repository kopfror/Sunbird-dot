import QtQuick
import Quickshell
import qs.config
import qs.services

// Warns once when the battery drops to Settings > Power > Low-battery warning
// while unplugged; warns again only after charging back above it.
Scope {
    id: root

    readonly property int limit: Config.power.lowBattery
    property bool warned: false

    readonly property bool low: Battery.present && Battery.onBattery && !Battery.charging
                                && limit > 0 && Battery.percent <= limit

    onLowChanged: {
        if (low && !warned) {
            warned = true;
            Quickshell.execDetached(["notify-send", "-a", "Sunbird", "-u", "critical", "-i", "battery-caution",
                "Battery low", "Battery at " + Math.round(Battery.percent) + "%. Plug in the charger."]);
        }
    }

    Connections {
        target: Battery
        function onPercentChanged() {
            if (Battery.percent > root.limit + 2 || Battery.charging)
                root.warned = false;
        }
    }
}
