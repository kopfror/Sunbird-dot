pragma Singleton
import QtQuick
QtObject {
    id: root
    property bool active: false
    property bool busy: false
    property string error: ""
    property string info: ""
    property string message: ""
}
