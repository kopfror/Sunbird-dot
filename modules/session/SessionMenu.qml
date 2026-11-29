import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import qs.config
import qs.theme
import qs.services
import qs.components

// Session menu: Lock, Log out, Restart, Shut down.
// A light frosted row of four round buttons over a dimmed screen.
//   ← → / Tab   move      Enter / Space   choose      Esc / click outside   close
//   L, O, R, S  shortcuts for the four actions
// IPC: qs -c sunbird ipc call session toggle
Scope {
    id: root

    property bool open: false
    property int selected: 0

    readonly property var actions: [
        { id: "lock",     label: "Lock",      icon: "lock",                  key: Qt.Key_L },
        { id: "logout",   label: "Log out",   icon: "logout",                key: Qt.Key_O },
        { id: "reboot",   label: "Restart",   icon: "restart_alt",           key: Qt.Key_R },
        { id: "poweroff", label: "Shut down", icon: "power_settings_new",    key: Qt.Key_S }
    ]

    function toggle(): void { root.open ? root.hide() : root.show() }
    function show(): void { root.selected = 0; root.open = true }
    function hide(): void { root.open = false }

    function run(id: string): void {
        root.hide();
        const lock = Quickshell.shellDir + "/scripts/lock.sh";
        if (id === "lock")
            Quickshell.execDetached([lock]);
        else if (id === "logout")
            Quickshell.execDetached(["sh", "-c", "command -v hyprshutdown >/dev/null 2>&1 && exec hyprshutdown || exec hyprctl dispatch 'hl.dsp.exit()'"]);
        else if (id === "reboot")
            Quickshell.execDetached(["systemctl", "reboot"]);
        else if (id === "poweroff")
            Quickshell.execDetached(["systemctl", "poweroff"]);
    }

    IpcHandler {
        target: "session"
        function toggle(): void { root.toggle() }
        function open(): void { root.show() }
        function close(): void { root.hide() }
    }

    LazyLoader {
        active: root.open

        PanelWindow {
            id: win

            screen: Quickshell.screens.find(s => s.name === (Hypr.focusedMonitor?.name ?? "")) ?? Quickshell.screens[0]
            anchors { top: true; bottom: true; left: true; right: true }
            color: "transparent"
            exclusionMode: ExclusionMode.Ignore
            WlrLayershell.namespace: "sunbird-session"
            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.keyboardFocus: WlrKeyboardFocus.Exclusive

            // Fades and scales in on open.
            property real reveal: 0
            Component.onCompleted: reveal = 1
            Behavior on reveal { NumberAnimation { duration: 260; easing.type: Easing.OutCubic } }

            Rectangle {
                anchors.fill: parent
                // Above the blur threshold, so the whole screen behind is frosted.
                color: Qt.rgba(0, 0, 0, 0.45)
                opacity: win.reveal
                MouseArea { anchors.fill: parent; onClicked: root.hide() }
            }

            Item {
                id: keys
                anchors.fill: parent
                focus: true
                Keys.onPressed: event => {
                    const n = root.actions.length;
                    if (event.key === Qt.Key_Escape) root.hide();
                    else if (event.key === Qt.Key_Right || event.key === Qt.Key_Tab || event.key === Qt.Key_Down)
                        root.selected = (root.selected + 1) % n;
                    else if (event.key === Qt.Key_Left || event.key === Qt.Key_Backtab || event.key === Qt.Key_Up)
                        root.selected = (root.selected + n - 1) % n;
                    else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter || event.key === Qt.Key_Space)
                        root.run(root.actions[root.selected].id);
                    else {
                        const a = root.actions.find(x => x.key === event.key);
                        if (a) root.run(a.id);
                        else return;
                    }
                    event.accepted = true;
                }
            }

            // The frosted pill holding the buttons.
            Rectangle {
                id: pill
                anchors.centerIn: parent
                width: row.implicitWidth + 28
                height: row.implicitHeight + 28
                radius: 30
                color: Theme.alpha(Theme.surfaceContainer, 0.95)
                border.width: 1
                border.color: Theme.alpha(Theme.outlineVariant, 0.5)
                // Rises a little and grows into place.
                opacity: win.reveal
                scale: 0.9 + 0.1 * win.reveal
                transform: Translate { y: 24 * (1 - win.reveal) }

                MouseArea { anchors.fill: parent }   // clicks here do not close

                Row {
                    id: row
                    anchors.centerIn: parent
                    spacing: 14

                    Repeater {
                        model: root.actions

                        delegate: Item {
                            id: btn
                            required property var modelData
                            required property int index
                            readonly property bool active: root.selected === index
                            readonly property bool danger: modelData.id === "poweroff"

                            width: 92

                            // Buttons pop in one after another.
                            property real pop: 0
                            opacity: pop
                            transform: Translate { y: 14 * (1 - btn.pop) }
                            SequentialAnimation on pop {
                                running: true
                                PauseAnimation { duration: 90 + btn.index * 55 }
                                NumberAnimation { to: 1; duration: 260; easing.type: Easing.OutBack; easing.overshoot: 2.2 }
                            }
                            height: 104

                            Rectangle {
                                id: disc
                                width: 64
                                height: 64
                                radius: 32
                                anchors.horizontalCenter: parent.horizontalCenter
                                anchors.top: parent.top
                                anchors.topMargin: 4
                                color: btn.active
                                    ? (btn.danger ? Theme.error : Theme.primary)
                                    : Theme.alpha(Theme.onSurface, 0.08)
                                scale: btn.active ? 1.06 : 1.0
                                Behavior on color { ColorAnimation { duration: 140 } }
                                Behavior on scale { NumberAnimation { duration: 140; easing.type: Easing.OutCubic } }

                                MaterialIcon {
                                    anchors.centerIn: parent
                                    icon: btn.modelData.icon
                                    size: 28
                                    color: btn.active
                                        ? (btn.danger ? Theme.onError : Theme.onPrimary)
                                        : Theme.onSurface
                                }
                            }
                            StyledText {
                                anchors.horizontalCenter: parent.horizontalCenter
                                anchors.top: disc.bottom
                                anchors.topMargin: 10
                                text: btn.modelData.label
                                color: btn.active ? Theme.onSurface : Theme.onSurfaceVariant
                                font.pixelSize: 13
                                font.weight: btn.active ? Font.DemiBold : Font.Normal
                            }

                            MouseArea {
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onEntered: root.selected = btn.index
                                onClicked: root.run(btn.modelData.id)
                            }
                        }
                    }
                }
            }
        }
    }
}
