import QtQuick
import QtQuick.Window
import QtQuick.Shapes
import Qt5Compat.GraphicalEffects

// Sunbird boot menu (rEFInd) background, its own design: the curve of the
// earth seen from high up, the first light of the sun breaking on its edge,
// the SUNBIRD name above, a faint keffiyeh band along the bottom.
// qml6 background.qml -- OUT.png
Window {
    width: 1920; height: 1080; visible: true; color: "black"
    readonly property string out: Qt.application.arguments[Qt.application.arguments.length - 1]
    Timer { interval: 1200; running: true; onTriggered: scene.grabToImage(r => { r.saveToFile(out); Qt.quit(); }) }
    FontLoader { id: rubik; source: "file:///usr/share/fonts/TTF/Rubik[wght].ttf" }

    Item {
        id: scene; width: 1920; height: 1080
        Rectangle { anchors.fill: parent
            gradient: Gradient {
                GradientStop { position: 0; color: "#04050b" }
                GradientStop { position: 0.6; color: "#0a1024" }
                GradientStop { position: 1; color: "#111a3a" } } }
        // a few quiet stars
        Repeater { model: 160
            Rectangle { required property int index
                x: (index * 7919) % 1920; y: (index * 104729) % 700
                width: index % 9 === 0 ? 2.2 : 1.2; height: width; radius: width / 2; color: "white"
                opacity: 0.12 + ((index * 37) % 50) / 100 } }
        // the earth's edge (a huge circle) with thin blue atmosphere layers, drawn as smooth curves
        Repeater { model: [ { g: 46, c: "#1a3a5bd9" }, { g: 24, c: "#383a5bd9" }, { g: 10, c: "#733a5bd9" }, { g: 0, c: "#ff06080f" } ]
            Shape { required property var modelData
                anchors.fill: parent; preferredRendererType: Shape.CurveRenderer
                ShapePath { strokeWidth: -1; fillColor: modelData.c
                    PathAngleArc { centerX: 960; centerY: 830 + 2600; radiusX: 2600 + modelData.g; radiusY: 2600 + modelData.g
                        startAngle: 0; sweepAngle: 360 } } } }
        // the first light: a bright point and its wash, right on the horizon
        RadialGradient { x: 960 - 700; y: 830 - 330; width: 1400; height: 660
            gradient: Gradient {
                GradientStop { position: 0; color: "#ccfff1c9" } GradientStop { position: 0.12; color: "#88ffc27a" }
                GradientStop { position: 0.35; color: "#334b6fe0" } GradientStop { position: 0.5; color: "#004b6fe0" } GradientStop { position: 1.0; color: "#004b6fe0" } } }
        Rectangle { x: 960 - 6; y: 830 - 6; width: 12; height: 12; radius: 6; color: "#fff6dc" }
        Rectangle { anchors.horizontalCenter: parent.horizontalCenter; y: 829; width: 900; height: 2
            gradient: Gradient { orientation: Gradient.Horizontal
                GradientStop { position: 0; color: "#00fff1c9" } GradientStop { position: 0.5; color: "#fff1c9" }
                GradientStop { position: 1; color: "#00fff1c9" } } }
        // name
        Text { anchors.horizontalCenter: parent.horizontalCenter; y: 96
            text: "S U N B I R D"; color: "#dfe7ff"; opacity: 0.9
            font.family: rubik.name; font.pixelSize: 40; font.weight: Font.Light }
        Text { anchors.horizontalCenter: parent.horizontalCenter; y: 150
            text: "choose a system"; color: "#8d9bc9"; opacity: 0.8
            font.family: rubik.name; font.pixelSize: 18 }
        // keffiyeh band along the bottom, very faint (beads on a dashed net + bold lines)
        Canvas { x: 0; y: 1010; width: 1920; height: 70; opacity: 0.14
            onPaint: { const c = getContext("2d"); c.fillStyle = "#c9d6ff"; c.strokeStyle = "#c9d6ff";
                c.fillRect(0, 0, 1920, 3); c.fillRect(0, 8, 1920, 1.5);
                c.lineWidth = 1.5; const gx = 34, gy = 17;
                for (let row = 0; row < 3; row++) { const y = 22 + row * gy, off = row % 2 ? gx / 2 : 0;
                    for (let x = off; x < 1920; x += gx) {
                        c.save(); c.translate(x, y); c.rotate(-0.7); c.beginPath(); c.ellipse(-5, -3.5, 10, 7); c.fill(); c.restore();
                        if (row < 2) for (const d of [-1, 1]) for (let k = 0; k < 3; k++) { const t1 = (k + 0.2) / 3, t2 = (k + 0.75) / 3;
                            c.beginPath(); c.moveTo(x + d * gx / 2 * t1, y + gy * t1); c.lineTo(x + d * gx / 2 * t2, y + gy * t2); c.stroke(); } } } }
            Component.onCompleted: requestPaint() }
    }
}
