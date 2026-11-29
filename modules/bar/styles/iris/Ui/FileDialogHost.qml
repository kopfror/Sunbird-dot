import QtQuick
Item {
    id: root
    property string currentFolder: ""
    property string title: ""
    property var nameFilters: []
    property string selectedFile: ""
    signal accepted()
    signal rejected()
    function open() {}
    function close() {}
}
