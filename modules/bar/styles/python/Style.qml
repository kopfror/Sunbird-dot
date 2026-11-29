pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import "." as Python

Scope {
    id: root

    required property ShellScreen screen

    Python.Scene {
        id: scene
        modelData: root.screen
    }
}
