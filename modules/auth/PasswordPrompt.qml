import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Services.Polkit
import qs.config
import qs.theme
import qs.services
import qs.components

// Sunbird's own password window (the polkit agent): whenever something asks to change the system (Settings,
// pkexec, hostnamectl, timedatectl...), this small card asks for the password, in Sunbird's look, over a dimmed
// screen. The password goes straight to polkit; Sunbird never keeps it.
//   Enter: allow    Esc / Cancel: cancel    the eye: show what was typed
// scripts/as-admin.sh can say first, in plain words, what the change is (a "reason" it leaves for this window).
Scope {
    id: root

    PolkitAgent {
        id: agent
    }

    readonly property AuthFlow flow: agent.flow
    readonly property bool open: agent.isActive && flow !== null

    // the plain words for this request: { title, detail } from scripts/as-admin.sh, if it was the one asking
    property var reason: null
    readonly property string reasonFile: (Quickshell.env("XDG_RUNTIME_DIR") || "/tmp") + "/sunbird-auth-reason.json"

    Connections {
        target: agent
        function onAuthenticationRequestStarted() {
            root.reason = null;
            reasonRead.running = true;
        }
    }

    // read once and removed: only the request it was left for uses it (and only if it is fresh)
    Process {
        id: reasonRead
        command: ["sh", "-c", "f=\"$1\"; [ -f \"$f\" ] || exit 0; cat \"$f\"; rm -f \"$f\"", "sh", root.reasonFile]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const r = JSON.parse(text);
                    if (r && r.title && Math.abs(Date.now() / 1000 - (r.time || 0)) < 30)
                        root.reason = r;
                } catch (e) {}
            }
        }
    }

    // what to say when nothing gave plain words: the polkit message, tidied
    function titleText(): string {
        if (root.reason)
            return root.reason.title;
        const id = root.flow?.actionId ?? "";
        if (id.indexOf("hostname") >= 0)
            return "Rename this computer";
        if (id.indexOf("timedate") >= 0)
            return "Change the date and time";
        if (id.indexOf("locale") >= 0)
            return "Change the system language";
        if (id.indexOf("NetworkManager") >= 0)
            return "Change the network settings";
        if (id.indexOf("login1") >= 0)
            return "Change how the computer powers off";
        return "Allow a change to the system";
    }
    function detailText(): string {
        if (root.reason && root.reason.detail)
            return root.reason.detail;
        return root.flow?.message ?? "";
    }

    LazyLoader {
        active: root.open

        PanelWindow {
            id: win

            screen: Quickshell.screens.find(s => s.name === (Hypr.focusedMonitor?.name ?? "")) ?? Quickshell.screens[0]
            anchors { top: true; bottom: true; left: true; right: true }
            color: "transparent"
            exclusionMode: ExclusionMode.Ignore
            WlrLayershell.namespace: "sunbird-password"
            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.keyboardFocus: WlrKeyboardFocus.Exclusive

            readonly property AuthFlow flow: root.flow
            // checking the password (sent, no answer yet)
            property bool checking: false
            // the request went through: a tick, then the window goes
            property bool done: false

            property real reveal: 0
            Component.onCompleted: reveal = 1
            Behavior on reveal { NumberAnimation { duration: 240; easing.type: Easing.OutCubic } }

            function submit(): void {
                if (!win.flow || win.checking || field.text.length === 0)
                    return;
                win.checking = true;
                win.flow.submit(field.text);
                field.text = "";
            }
            function cancel(): void {
                win.flow?.cancelAuthenticationRequest();
            }

            Connections {
                target: win.flow
                function onAuthenticationFailed() {
                    win.checking = false;
                    shake.restart();
                    field.forceActiveFocus();
                }
                function onAuthenticationSucceeded() {
                    win.checking = false;
                    win.done = true;
                }
                function onIsResponseRequiredChanged() {
                    if (win.flow.isResponseRequired) {
                        win.checking = false;
                        field.forceActiveFocus();
                    }
                }
            }

            // dimmed screen; a click outside does not cancel (a stray click must not undo the request)
            Rectangle {
                anchors.fill: parent
                color: Qt.rgba(0, 0, 0, 0.5)
                opacity: win.reveal
            }

            Rectangle {
                id: card
                anchors.centerIn: parent
                width: 408
                height: body.implicitHeight + 56
                radius: 28
                color: Theme.alpha(Theme.surfaceContainer, 0.97)
                border.width: 1
                border.color: Theme.alpha(Theme.outlineVariant, 0.5)
                opacity: win.reveal
                scale: 0.94 + 0.06 * win.reveal
                transform: Translate { id: shakeT; y: 18 * (1 - win.reveal) }

                // a wrong password: the card shakes its head
                SequentialAnimation {
                    id: shake
                    NumberAnimation { target: shakeT; property: "x"; to: -12; duration: 50 }
                    NumberAnimation { target: shakeT; property: "x"; to: 10; duration: 60 }
                    NumberAnimation { target: shakeT; property: "x"; to: -7; duration: 60 }
                    NumberAnimation { target: shakeT; property: "x"; to: 4; duration: 60 }
                    NumberAnimation { target: shakeT; property: "x"; to: 0; duration: 50 }
                }

                Column {
                    id: body
                    anchors.top: parent.top
                    anchors.topMargin: 28
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.leftMargin: 28
                    anchors.rightMargin: 28
                    spacing: 0

                    // the badge: a lock that breathes while it waits, a tick when it is done
                    Item {
                        width: 64
                        height: 64
                        anchors.horizontalCenter: parent.horizontalCenter

                        Rectangle {
                            id: halo
                            anchors.centerIn: parent
                            width: 64
                            height: 64
                            radius: 32
                            color: "transparent"
                            border.width: 2
                            border.color: win.done ? Theme.success : (win.flow?.failed ? Theme.error : Theme.primary)
                            opacity: 0
                            SequentialAnimation on scale {
                                running: !win.done
                                loops: Animation.Infinite
                                NumberAnimation { from: 0.8; to: 1.25; duration: 1600; easing.type: Easing.OutCubic }
                            }
                            SequentialAnimation on opacity {
                                running: !win.done
                                loops: Animation.Infinite
                                NumberAnimation { from: 0.55; to: 0; duration: 1600; easing.type: Easing.OutCubic }
                            }
                        }
                        Rectangle {
                            anchors.centerIn: parent
                            width: 56
                            height: 56
                            radius: 28
                            color: win.done ? Theme.alpha(Theme.success, 0.18)
                                 : Theme.alpha(win.flow?.failed ? Theme.error : Theme.primary, 0.16)
                            Behavior on color { ColorAnimation { duration: 200 } }
                            MaterialIcon {
                                anchors.centerIn: parent
                                icon: win.done ? "check" : "lock"
                                fill: 1
                                size: 26
                                color: win.done ? Theme.success : (win.flow?.failed ? Theme.error : Theme.primary)
                            }
                        }
                    }

                    Item { width: 1; height: 16 }

                    StyledText {
                        width: parent.width
                        horizontalAlignment: Text.AlignHCenter
                        text: win.done ? "Done" : root.titleText()
                        font.pixelSize: 18
                        font.weight: Font.DemiBold
                        color: Theme.onSurface
                        wrapMode: Text.Wrap
                    }

                    Item { width: 1; height: 6 }

                    StyledText {
                        width: parent.width
                        horizontalAlignment: Text.AlignHCenter
                        text: root.detailText()
                        font.pixelSize: 13
                        color: Theme.onSurfaceVariant
                        wrapMode: Text.Wrap
                        maximumLineCount: 4
                        elide: Text.ElideRight
                        visible: text !== ""
                    }

                    Item { width: 1; height: 14 }

                    // who is asked: the user (or the admin account polkit picked)
                    Rectangle {
                        anchors.horizontalCenter: parent.horizontalCenter
                        width: who.implicitWidth + 24
                        height: 26
                        radius: 13
                        color: Theme.alpha(Theme.onSurface, 0.06)
                        Row {
                            id: who
                            anchors.centerIn: parent
                            spacing: 6
                            MaterialIcon {
                                anchors.verticalCenter: parent.verticalCenter
                                icon: "person"
                                size: 15
                                color: Theme.onSurfaceVariant
                            }
                            StyledText {
                                anchors.verticalCenter: parent.verticalCenter
                                text: win.flow?.selectedIdentity?.displayName || win.flow?.selectedIdentity?.string || "Administrator"
                                font.pixelSize: 12
                                color: Theme.onSurfaceVariant
                            }
                        }
                    }

                    Item { width: 1; height: 18 }

                    // the password
                    Rectangle {
                        id: box
                        width: parent.width
                        height: 48
                        radius: 16
                        color: Theme.alpha(Theme.onSurface, 0.05)
                        border.width: field.activeFocus || win.flow?.failed ? 2 : 1
                        border.color: win.flow?.failed && field.text === "" ? Theme.error
                                    : field.activeFocus ? Theme.primary : Theme.alpha(Theme.outlineVariant, 0.7)
                        opacity: win.done ? 0.4 : 1
                        Behavior on border.color { ColorAnimation { duration: 150 } }

                        MaterialIcon {
                            id: keyIcon
                            anchors.left: parent.left
                            anchors.leftMargin: 14
                            anchors.verticalCenter: parent.verticalCenter
                            icon: "key"
                            size: 18
                            color: Theme.onSurfaceVariant
                        }

                        TextInput {
                            id: field
                            anchors.left: keyIcon.right
                            anchors.leftMargin: 10
                            anchors.right: eye.left
                            anchors.rightMargin: 6
                            anchors.verticalCenter: parent.verticalCenter
                            echoMode: eye.shown || (win.flow?.responseVisible ?? false) ? TextInput.Normal : TextInput.Password
                            passwordCharacter: "•"
                            font.family: Tokens.font.family.sans
                            font.pixelSize: 15
                            color: Theme.onSurface
                            selectionColor: Theme.alpha(Theme.primary, 0.4)
                            enabled: !win.checking && !win.done
                            focus: true
                            clip: true
                            Component.onCompleted: forceActiveFocus()
                            Keys.onReturnPressed: win.submit()
                            Keys.onEnterPressed: win.submit()
                            Keys.onEscapePressed: win.cancel()

                            StyledText {
                                anchors.verticalCenter: parent.verticalCenter
                                visible: field.text === ""
                                text: win.checking ? "Checking…" : "Password"
                                font.pixelSize: 15
                                color: Theme.alpha(Theme.onSurfaceVariant, 0.7)
                            }
                        }

                        Rectangle {
                            id: eye
                            property bool shown: false
                            anchors.right: parent.right
                            anchors.rightMargin: 8
                            anchors.verticalCenter: parent.verticalCenter
                            width: 32
                            height: 32
                            radius: 16
                            color: eyeArea.containsMouse ? Theme.alpha(Theme.onSurface, 0.08) : "transparent"
                            MaterialIcon {
                                anchors.centerIn: parent
                                icon: eye.shown ? "visibility_off" : "visibility"
                                size: 18
                                color: Theme.onSurfaceVariant
                            }
                            MouseArea {
                                id: eyeArea
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    eye.shown = !eye.shown;
                                    field.forceActiveFocus();
                                }
                            }
                        }
                    }

                    // wrong password, or what polkit has to say
                    StyledText {
                        width: parent.width
                        topPadding: 8
                        horizontalAlignment: Text.AlignHCenter
                        visible: text !== ""
                        text: win.done ? ""
                            : (win.flow?.failed && field.text === "" && !win.checking) ? "Wrong password. Try again."
                            : (win.flow?.supplementaryMessage ?? "")
                        font.pixelSize: 12
                        color: (win.flow?.failed || win.flow?.supplementaryIsError) ? Theme.error : Theme.onSurfaceVariant
                        wrapMode: Text.Wrap
                    }

                    Item { width: 1; height: 20 }

                    Row {
                        anchors.right: parent.right
                        spacing: 10

                        PromptButton {
                            label: "Cancel"
                            onClicked: win.cancel()
                        }
                        PromptButton {
                            label: win.checking ? "Checking…" : "Allow"
                            filled: true
                            enabled: field.text.length > 0 && !win.checking && !win.done
                            onClicked: win.submit()
                        }
                    }
                }
            }
        }
    }

    component PromptButton: Rectangle {
        id: pbtn
        property string label: ""
        property bool filled: false
        signal clicked()
        width: Math.max(96, txt.implicitWidth + 36)
        height: 40
        radius: 20
        opacity: enabled ? 1 : 0.45
        color: filled ? (area.containsMouse && enabled ? Theme.layer(Theme.primary, Theme.onPrimary, 0.1) : Theme.primary)
                      : (area.containsMouse ? Theme.alpha(Theme.onSurface, 0.08) : "transparent")
        border.width: filled ? 0 : 1
        border.color: Theme.alpha(Theme.outlineVariant, 0.8)
        Behavior on color { ColorAnimation { duration: 120 } }

        StyledText {
            id: txt
            anchors.centerIn: parent
            text: pbtn.label
            font.pixelSize: 13
            font.weight: Font.DemiBold
            color: pbtn.filled ? Theme.onPrimary : Theme.onSurface
        }
        MouseArea {
            id: area
            anchors.fill: parent
            hoverEnabled: true
            enabled: pbtn.enabled
            cursorShape: Qt.PointingHandCursor
            onClicked: pbtn.clicked()
        }
    }
}
