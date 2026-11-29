pragma Singleton
import QtQuick
import qs.config as SunbirdConfig

QtObject {
    id: root
    readonly property bool is24h: SunbirdConfig.Config.general?.clock24h ?? true
    function is24HourPattern(pat) { return !String(pat || "").toLowerCase().includes("a"); }
    function pattern() { return root.is24h ? "HH:mm" : "hh:mm"; }
    function format(date) { return Qt.formatDateTime(date, root.pattern()); }
}
