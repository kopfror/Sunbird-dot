import QtQuick

Item {
    id: slot

    property string source: ""
    property var configure: null
    property bool fill: false
    property alias item: loader.item

    Loader {
        id: loader
        anchors.fill: slot.fill ? parent : undefined
        source: slot.source
        onLoaded: {
            if (slot.configure && typeof slot.configure === "function") {
                slot.configure(loader.item);
            }
        }
    }
}
