pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Wayland
import qs.config
import qs.theme
import qs.components

// "Circle to search": the screen frozen as a picture; the user draws around
// what they mean (any shape), and the controller crops that part, draws the
// circle on it for the model and reads its text. Esc or a right click cancels.
PanelWindow {
    id: win

    required property var panel        // QuickActions
    required property string shot      // full-screen screenshot (device pixels)

    property var points: []            // [{x, y}] in window (logical) coordinates
    property bool drawing: false

    anchors {
        top: true
        bottom: true
        left: true
        right: true
    }
    color: "black"
    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.namespace: "sunbird-pick"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.Exclusive

    Image {
        id: frozen
        anchors.fill: parent
        source: win.shot ? "file://" + win.shot : ""
        fillMode: Image.Stretch
        cache: false
        asynchronous: false
        smooth: true
    }

    // Slightly darker, so the drawn line and the hint stand out.
    Rectangle {
        anchors.fill: parent
        color: Qt.rgba(0, 0, 0, 0.28)
    }

    Canvas {
        id: ink
        anchors.fill: parent
        onPaint: {
            const ctx = getContext("2d");
            ctx.reset();
            const p = win.points;
            if (p.length < 2)
                return;
            ctx.lineJoin = "round";
            ctx.lineCap = "round";
            // soft glow, then the line itself
            ctx.strokeStyle = "rgba(242, 184, 102, 0.35)";
            ctx.lineWidth = 12;
            ctx.beginPath();
            ctx.moveTo(p[0].x, p[0].y);
            for (let i = 1; i < p.length; i++)
                ctx.lineTo(p[i].x, p[i].y);
            ctx.stroke();
            ctx.strokeStyle = "#f2b866";
            ctx.lineWidth = 4;
            ctx.stroke();
        }
    }

    // Hint at the top.
    Rectangle {
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.top: parent.top
        anchors.topMargin: 48
        visible: !win.drawing
        radius: height / 2
        color: Qt.rgba(0, 0, 0, 0.72)
        implicitWidth: hintRow.implicitWidth + 32
        implicitHeight: 40

        Row {
            id: hintRow
            anchors.centerIn: parent
            spacing: 10

            MaterialIcon {
                anchors.verticalCenter: parent.verticalCenter
                icon: "gesture"
                size: 20
                color: "#f2b866"
            }
            StyledText {
                anchors.verticalCenter: parent.verticalCenter
                text: "Circle what you want  ·  Esc to cancel"
                font.pixelSize: Tokens.font.size.body
                color: "white"
            }
        }
    }

    MouseArea {
        anchors.fill: parent
        acceptedButtons: Qt.LeftButton | Qt.RightButton
        cursorShape: Qt.CrossCursor
        onPressed: mouse => {
            if (mouse.button === Qt.RightButton) {
                win.panel.cancelPick();
                return;
            }
            win.drawing = true;
            win.points = [{ x: mouse.x, y: mouse.y }];
            ink.requestPaint();
        }
        onPositionChanged: mouse => {
            if (!win.drawing)
                return;
            const last = win.points[win.points.length - 1];
            if (Math.abs(mouse.x - last.x) + Math.abs(mouse.y - last.y) < 3)
                return;                              // skip tiny moves
            const p = win.points.slice();
            p.push({ x: mouse.x, y: mouse.y });
            win.points = p;
            ink.requestPaint();
        }
        onReleased: mouse => {
            if (!win.drawing)
                return;
            win.drawing = false;
            if (win.points.length < 3) {          // a click, not a circle: try again
                win.points = [];
                ink.requestPaint();
                return;
            }
            win.panel.finishPick(win.points, win.width, win.height,
                                 frozen.sourceSize.width, frozen.sourceSize.height);
        }
    }

    Item {
        focus: true
        Keys.onEscapePressed: win.panel.cancelPick()
    }
}
