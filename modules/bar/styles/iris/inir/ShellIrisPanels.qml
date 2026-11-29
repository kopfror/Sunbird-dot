import QtQuick
import Quickshell
import "."

Item {
    LazyLoader {
        loading: GlobalStates.deferredPanelsReady
        activeAsync: GlobalStates.deferredPanelsReady
        source: "modules/iris/ShellIrisPanelsImpl.qml"
    }
}
