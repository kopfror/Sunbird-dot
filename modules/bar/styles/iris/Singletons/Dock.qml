pragma Singleton
import QtQuick
QtObject {
    id: root
    property string design: "shima"
    function designCfg(d, k, fb) { return fb; }
    function cfg(k, fb) { return fb; }
    function setCfg(k, v) {}
    function canonicalId(id) { return String(id || ""); }
    function pinnedOrStarter() { return []; }
    function sameApp(a, b) { return a === b; }
}
