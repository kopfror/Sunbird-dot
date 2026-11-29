import QtQuick
import Quickshell.Io

FileView {
    id: view

    property bool blockLoading: false
    property string readLabel: ""

    signal textReady(string text)

    onLoaded: textReady(text())
}
