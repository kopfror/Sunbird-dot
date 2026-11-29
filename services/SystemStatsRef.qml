import QtQuick

// Holds a SystemStats sampling reference while `active` and alive.
//   SystemStatsRef { active: popup.visible }
QtObject {
    id: root

    property bool active: true
    property bool _held: false

    function _sync(): void {
        if (active && !_held) {
            SystemStats.acquire();
            _held = true;
        } else if (!active && _held) {
            SystemStats.release();
            _held = false;
        }
    }

    onActiveChanged: _sync()
    Component.onCompleted: _sync()
    Component.onDestruction: if (_held)
        SystemStats.release()
}
