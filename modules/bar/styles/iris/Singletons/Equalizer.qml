pragma Singleton
import QtQuick
QtObject {
    id: root
    property bool on: false
    property bool running: false
    property string preset: "Flat"
    property real range: 12
    property int bandCount: 10
    property var bandLabels: ["31", "62", "125", "250", "500", "1k", "2k", "4k", "8k", "16k"]
    function presetLabel(p) { return String(p || ""); }
}
