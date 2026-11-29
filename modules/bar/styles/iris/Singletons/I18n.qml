pragma Singleton
import QtQuick

QtObject {
    id: root
    property string lang: "en"
    property var langs: [{ code: "en", locale: "en_US" }]
    function tr(text) { return text; }
}
