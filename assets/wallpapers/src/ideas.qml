import QtQuick
import QtQuick.Window
import QtQuick.Shapes
import Qt5Compat.GraphicalEffects

// Four first ideas for Sunbird's own wallpaper (stills, to choose from).
// qml6 ideas.qml -- OUT_DIR
Window {
    width: 1920; height: 1080; visible: true; color: "black"
    readonly property string outDir: Qt.application.arguments[Qt.application.arguments.length - 1]
    readonly property url birdSrc: Qt.resolvedUrl("../../logo/sunbird-bird-256.png")
    property int idx: 0
    readonly property var scenes: [night, glow, keff, grove]
    Timer { interval: 1500; running: true; onTriggered: shoot() }
    function shoot() {
        scenes[idx].grabToImage(function(r) {
            r.saveToFile(outDir + "/idea-" + (idx + 1) + ".png");
            idx++;
            if (idx >= scenes.length) Qt.quit(); else shoot();
        });
    }

    // ------------------------------------------------ 1. night constellation
    Item {
        id: night; width: 1920; height: 1080
        Rectangle { anchors.fill: parent
            gradient: Gradient { GradientStop { position: 0; color: "#050816" } GradientStop { position: 0.6; color: "#0c1533" } GradientStop { position: 1; color: "#1b2350" } } }
        Repeater { model: 260
            Rectangle { required property int index
                x: (index * 7919 % 1920); y: (index * 104729 % 1080)
                width: 1 + index % 3; height: width; radius: width / 2; color: "white"
                opacity: 0.15 + (index * 37 % 60) / 100 } }
        Image { id: nb; source: birdSrc; x: 960 - 330; y: 540 - 330; width: 660; height: 660; visible: false; sourceSize.width: 660; sourceSize.height: 660; smooth: true }
        ColorOverlay { anchors.fill: nb; source: nb; color: "#3550c8"; opacity: 0.10 }
        Canvas {
            id: cons; x: nb.x; y: nb.y; width: 660; height: 660
            onPaint: {
                const ctx = getContext("2d");
                ctx.clearRect(0, 0, width, height);
                // hand-placed stars along the sunbird (fractions of the box)
                const P = { beak: [0.07, 0.42], head: [0.36, 0.40], crown: [0.42, 0.33], chest: [0.44, 0.55],
                            wb: [0.56, 0.36], w1: [0.72, 0.05], w2: [0.80, 0.20], w3: [0.77, 0.33],
                            back: [0.66, 0.45], belly: [0.56, 0.68], tb: [0.55, 0.80], t1: [0.58, 0.96], t2: [0.70, 0.92] };
                const lines = [["beak","head"],["head","crown"],["crown","wb"],["wb","w1"],["w1","w2"],["w2","w3"],["w3","back"],
                               ["back","belly"],["head","chest"],["chest","belly"],["belly","tb"],["tb","t1"],["tb","t2"]];
                const pt = k => [P[k][0] * width, P[k][1] * height];
                ctx.strokeStyle = "rgba(170,195,255,0.45)"; ctx.lineWidth = 1.6;
                for (const l of lines) { const a = pt(l[0]), b = pt(l[1]); ctx.beginPath(); ctx.moveTo(a[0], a[1]); ctx.lineTo(b[0], b[1]); ctx.stroke(); }
                for (const k in P) { const p = pt(k);
                    ctx.fillStyle = "rgba(200,215,255,0.22)"; ctx.beginPath(); ctx.arc(p[0], p[1], 11, 0, 6.3); ctx.fill();
                    ctx.fillStyle = "#eef2ff"; ctx.beginPath(); ctx.arc(p[0], p[1], 3.4, 0, 6.3); ctx.fill(); }
            }
            Component.onCompleted: requestPaint()
        }
    }

    // ------------------------------------------------ 2. minimal glow
    Item {
        id: glow; width: 1920; height: 1080
        Rectangle { anchors.fill: parent
            gradient: Gradient { orientation: Gradient.Horizontal
                GradientStop { position: 0; color: "#0b0d18" } GradientStop { position: 1; color: "#16192e" } } }
        RadialGradient { anchors.fill: parent; horizontalOffset: 380; verticalOffset: -60
            gradient: Gradient { GradientStop { position: 0; color: "#332f6bd8" } GradientStop { position: 0.5; color: "#00000000" } } }
        Shape { anchors.fill: parent; preferredRendererType: Shape.CurveRenderer
            Repeater { model: 5
                ShapePath { required property int index
                    strokeColor: Qt.rgba(0.6, 0.7, 1, 0.08 + index * 0.025); strokeWidth: 1.5; fillColor: "transparent"
                    startX: -50; startY: 620 + index * 46
                    PathCubic { x: 1970; y: 520 + index * 40; control1X: 600; control1Y: 470 + index * 50; control2X: 1300; control2Y: 760 + index * 30 } } } }
        Image { id: gb; source: birdSrc; x: 1080; y: 200; width: 560; height: 560; visible: false; sourceSize.width: 560 }
        ColorOverlay { id: gbc; anchors.fill: gb; source: gb; color: "#6f8dff"; visible: false }
        Glow { anchors.fill: gb; source: gbc; radius: 40; samples: 81; color: "#5b7cff"; spread: 0.1; opacity: 0.55 }
        ColorOverlay { anchors.fill: gb; source: gb; color: "#9db2ff"; opacity: 0.85 }
    }

    // ------------------------------------------------ 3. keffiyeh pattern
    Item {
        id: keff; width: 1920; height: 1080
        Rectangle { anchors.fill: parent
            gradient: Gradient { orientation: Gradient.Horizontal
                GradientStop { position: 0; color: "#12203f" } GradientStop { position: 0.55; color: "#1d3a5f" } GradientStop { position: 1; color: "#2f6f73" } } }
        Canvas { anchors.fill: parent; opacity: 0.16
            onPaint: { const c = getContext("2d"); c.strokeStyle = "#f3ead8"; c.fillStyle = "#f3ead8";
                const s = 64;
                c.lineWidth = 2;
                for (let x = -1080; x < 1920 + 1080; x += s) {
                    c.beginPath(); c.moveTo(x, 0); c.lineTo(x + 1080, 1080); c.stroke();
                    c.beginPath(); c.moveTo(x + 1080, 0); c.lineTo(x, 1080); c.stroke(); }
                for (let band of [300, 760]) {
                    c.fillRect(0, band - 70, 1920, 6); c.fillRect(0, band + 64, 1920, 6);
                    for (let x = 0; x < 1920; x += 120) {
                        c.save(); c.translate(x, band); c.rotate(0.6); c.beginPath(); c.ellipse(-30, -10, 60, 22); c.fill(); c.restore();
                        c.save(); c.translate(x + 60, band); c.rotate(-0.6); c.beginPath(); c.ellipse(-30, -10, 60, 22); c.fill(); c.restore(); } } }
            Component.onCompleted: requestPaint() }
        RadialGradient { anchors.fill: parent
            gradient: Gradient { GradientStop { position: 0.2; color: "#00000000" } GradientStop { position: 0.75; color: "#aa0a1226" } } }
        Image { id: kb; source: birdSrc; x: 1700; y: 900; width: 140; height: 140; visible: false; sourceSize.width: 140 }
        ColorOverlay { anchors.fill: kb; source: kb; color: "#f5b46e"; opacity: 0.9 }
    }

    // ------------------------------------------------ 4. olive grove, paper cut
    Item {
        id: grove; width: 1920; height: 1080
        Rectangle { anchors.fill: parent
            gradient: Gradient { GradientStop { position: 0; color: "#f6c58a" } GradientStop { position: 0.55; color: "#f08a5d" } GradientStop { position: 1; color: "#b4546b" } } }
        Rectangle { x: 1240; y: 330; width: 220; height: 220; radius: 110; color: "#fff1c9"; opacity: 0.9 }
        Repeater { model: [ { y: 0.58, c: "#c86a6e", a: 70 }, { y: 0.68, c: "#9a4f66", a: 60 }, { y: 0.79, c: "#6c3a5a", a: 50 }, { y: 0.9, c: "#3d2442", a: 40 } ]
            Item { required property var modelData; required property int index; anchors.fill: parent
                Shape { id: hill; anchors.fill: parent; preferredRendererType: Shape.CurveRenderer; visible: false
                    ShapePath { strokeWidth: -1; fillColor: modelData.c; startX: 0; startY: 1080 * modelData.y
                        PathCubic { x: 1920; y: 1080 * modelData.y - 20 * index; control1X: 500; control1Y: 1080 * modelData.y - modelData.a * 2; control2X: 1300; control2Y: 1080 * modelData.y + modelData.a }
                        PathLine { x: 1920; y: 1080 } PathLine { x: 0; y: 1080 } } }
                DropShadow { anchors.fill: hill; source: hill; verticalOffset: -6; radius: 24; samples: 49; color: "#55000000" }
                Repeater { model: 5 - index
                    Item { required property int index
                        readonly property real tx: 180 + index * 380 + parent.index * 140
                        x: tx; y: 1080 * modelData.y - 150 + (parent.index * 10)
                        Rectangle { x: 26; y: 70; width: 12; height: 90; color: modelData.c; }
                        Repeater { model: 5
                            Rectangle { required property int index
                                x: [0, 30, -14, 44, 16][index]; y: [30, 20, 52, 50, 0][index]; width: 46; height: 34; radius: 17; color: Qt.darker(modelData.c, 1.15) } } } } } }
        Repeater { model: [[520, 230, 54], [640, 190, 40], [760, 260, 30]]
            Item { required property var modelData
                Image { id: gbird; source: birdSrc; x: modelData[0]; y: modelData[1]; width: modelData[2]; height: modelData[2]; visible: false; sourceSize.width: 80 }
                ColorOverlay { anchors.fill: gbird; source: gbird; color: "#3d2442" } } }
    }
}
