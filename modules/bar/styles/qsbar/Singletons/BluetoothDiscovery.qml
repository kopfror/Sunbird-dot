pragma Singleton

import QtQuick
import Quickshell

// Sunbird stand-in for Ryoku's shared Bluetooth scan owner: turns adapter
// discovery on or off for whoever asks (the Bluetooth panel).
Singleton {
    function setDiscovering(owner, adapter, on) {
        if (adapter)
            adapter.discovering = !!on;
    }
}
