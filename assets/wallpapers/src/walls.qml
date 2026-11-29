import QtQuick
import QtQuick.Window
import QtQuick.Shapes
import Qt5Compat.GraphicalEffects

// Sunbird's own wallpapers (original art, drawn in QML):
//   night  - the sunbird as a constellation        (still + animated)
//   glow   - one glowing sunbird, minimal          (still)
//   keffiyeh - keffiyeh motifs, modern             (still)
//   grove  - olive grove at sunset, paper cut      (still + animated)
// Every motion repeats every T seconds, so the videos loop without a jump.
// Render with assets/wallpapers/render.sh:
//   qml6 walls.qml -- SCENE OUT_DIR FRAMES
Window {
    id: win
    width: 1920; height: 1080; visible: true; color: "black"

    readonly property var args: Qt.application.arguments
    readonly property string sceneName: args[args.length - 3]
    readonly property string outDir: args[args.length - 2]
    readonly property int frames: Number(args[args.length - 1]) || 1
    readonly property real fps: 30
    readonly property real loopSec: 20
    readonly property real w: 2 * Math.PI / loopSec          // one turn per loop
    property real t: 0
    property int frame: 0
    readonly property url birdSrc: Qt.resolvedUrl("../../logo/sunbird-bird-256.png")

    // loop-safe helpers: n = whole turns per loop
    function osc(n, phase) { return Math.sin(t * w * n + (phase || 0)); }
    function cyc(n, offset) { const v = (t / loopSec * n + (offset || 0)) % 1; return v < 0 ? v + 1 : v; }

    readonly property Item target: sceneName === "night" ? night : sceneName === "glow" ? glow
                                 : sceneName === "keffiyeh" ? keff : grove
    Timer { interval: 1500; running: true; onTriggered: win.shoot() }
    function shoot() {
        t = frame / fps;
        target.grabToImage(function(r) {
            r.saveToFile(outDir + "/" + String(frame).padStart(4, "0") + ".png");
            frame++;
            if (frame >= frames) Qt.quit(); else win.shoot();
        });
    }

    // ================================================= 1. night constellation
    Item {
        id: night; width: 1920; height: 1080; visible: win.sceneName === "night"
        Rectangle { anchors.fill: parent
            gradient: Gradient {
                GradientStop { position: 0; color: "#03040c" }
                GradientStop { position: 0.55; color: "#0a1230" }
                GradientStop { position: 1; color: "#18204a" } } }
        // milky way: a soft diagonal band of light and colour
        Item { anchors.fill: parent; opacity: 0.55 + 0.08 * win.osc(1)
            Repeater { model: 9
                RadialGradient { required property int index
                    x: -200 + index * 260; y: 640 - index * 95; width: 760; height: 520
                    gradient: Gradient {
                        GradientStop { position: 0; color: index % 3 === 0 ? "#2a5d6bd8" : index % 3 === 1 ? "#228a5fc0" : "#1ec17fae" }
                        GradientStop { position: 0.5; color: "#00000000" } } } } }
        // far stars, twinkling; the whole field drifts slowly round
        Item { anchors.fill: parent
            x: 14 * win.osc(1); y: 8 * win.osc(1, 1.57)
        Repeater { model: 420
            Rectangle { required property int index
                readonly property real seed: (index * 9301 + 49297) % 233280 / 233280
                x: (index * 7919) % 1920; y: (index * 104729) % 1080
                width: index % 17 === 0 ? 3 : index % 5 === 0 ? 2 : 1.2; height: width; radius: width / 2
                color: index % 11 === 0 ? "#ffe3b8" : index % 7 === 0 ? "#bcd0ff" : "white"
                opacity: (0.25 + 0.6 * seed) * (0.45 + 0.55 * Math.abs(win.osc(1 + index % 5, seed * 6.28))) } } }
        // the faint body of the bird
        Image { id: nb; source: win.birdSrc; x: 960 - 360; y: 540 - 380; width: 720; height: 720; visible: false
            sourceSize.width: 720; sourceSize.height: 720; smooth: true }
        ColorOverlay { anchors.fill: nb; source: nb; color: "#4a64d8"; opacity: 0.08 + 0.06 * win.osc(2) }
        // the constellation: lines light up one after another, then rest
        Item {
            id: cons; x: nb.x; y: nb.y; width: 720; height: 720
            readonly property var pts: ({ beak: [0.07, 0.42], head: [0.36, 0.40], crown: [0.42, 0.33], chest: [0.44, 0.55],
                wb: [0.56, 0.36], w1: [0.72, 0.05], w2: [0.80, 0.20], w3: [0.77, 0.33], back: [0.66, 0.45],
                belly: [0.56, 0.68], tb: [0.55, 0.80], t1: [0.58, 0.96], t2: [0.70, 0.92] })
            readonly property var links: [["beak","head"],["head","crown"],["crown","wb"],["wb","w1"],["w1","w2"],["w2","w3"],
                ["w3","back"],["back","belly"],["head","chest"],["chest","belly"],["belly","tb"],["tb","t1"],["tb","t2"]]
            // 0..1 over the loop: lines draw in during the first half, glow, fade a little, then draw again
            readonly property real drawP: Math.min(1, win.cyc(1) / 0.45)
            readonly property real glowP: win.cyc(1) < 0.45 ? 0 : Math.sin(Math.PI * (win.cyc(1) - 0.45) / 0.55)
            // lines fade out at the very end so the loop restarts without a jump
            readonly property real fadeP: win.cyc(1) > 0.88 ? (1 - win.cyc(1)) / 0.12 : 1
            Repeater { model: cons.links.length
                Shape { required property int index
                    anchors.fill: parent; preferredRendererType: Shape.CurveRenderer
                    readonly property var a: cons.pts[cons.links[index][0]]
                    readonly property var b: cons.pts[cons.links[index][1]]
                    readonly property real k: Math.max(0, Math.min(1, cons.drawP * cons.links.length - index))
                    opacity: (0.30 + 0.35 * cons.glowP) * cons.fadeP
                    ShapePath { strokeColor: "#b9ccff"; strokeWidth: 1.8; fillColor: "transparent"; capStyle: ShapePath.RoundCap
                        startX: a[0] * 720; startY: a[1] * 720
                        PathLine { x: (a[0] + (b[0] - a[0]) * k) * 720; y: (a[1] + (b[1] - a[1]) * k) * 720 } } } }
            Repeater { model: Object.keys(cons.pts)
                Item { required property string modelData; required property int index
                    readonly property var p: cons.pts[modelData]
                    x: p[0] * 720; y: p[1] * 720
                    readonly property real tw: 0.6 + 0.4 * Math.abs(win.osc(2 + index % 3, index))
                    Rectangle { anchors.centerIn: parent; width: 34; height: 34; radius: 17; color: "#4d7cff"
                        opacity: (0.10 + 0.18 * cons.glowP) * tw }
                    Rectangle { anchors.centerIn: parent; width: 14; height: 14; radius: 7; color: "#cfdcff"; opacity: 0.35 * tw }
                    Rectangle { anchors.centerIn: parent; width: 6; height: 6; radius: 3; color: "white"; opacity: tw } } }
        }
        // shooting stars, three per loop, in different places
        Repeater { model: [ { o: 0.70, x: 1500, y: 120 }, { o: 0.20, x: 700, y: 90 }, { o: 0.45, x: 1780, y: 420 } ]
            Item { required property var modelData
                readonly property real p: win.cyc(1, modelData.o)
                visible: p < 0.07
                x: modelData.x - p / 0.07 * 760; y: modelData.y + p / 0.07 * 280; rotation: 159
                Rectangle { width: 260; height: 2.5; radius: 1; opacity: Math.sin(Math.PI * parent.p / 0.07)
                    gradient: Gradient { orientation: Gradient.Horizontal
                        GradientStop { position: 0; color: "white" } GradientStop { position: 1; color: "#00ffffff" } } } } }
        // horizon glow
        Rectangle { anchors.left: parent.left; anchors.right: parent.right; anchors.bottom: parent.bottom; height: 260
            gradient: Gradient { GradientStop { position: 0; color: "#00000000" } GradientStop { position: 1; color: "#332a3c8a" } } }
    }

    // ================================================= 2. minimal glow
    Item {
        id: glow; width: 1920; height: 1080; visible: win.sceneName === "glow"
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
        Image { id: gb; source: win.birdSrc; x: 1080; y: 200; width: 560; height: 560; visible: false
            sourceSize.width: 560; sourceSize.height: 560; smooth: true }
        ColorOverlay { id: gbc; anchors.fill: gb; source: gb; color: "#6f8dff"; visible: false }
        Glow { anchors.fill: gb; source: gbc; radius: 40; samples: 81; color: "#5b7cff"; spread: 0.1; opacity: 0.55 }
        ColorOverlay { anchors.fill: gb; source: gb; color: "#9db2ff"; opacity: 0.85 }
    }

    // ================================================= 3. keffiyeh
    // A whole Palestinian keffiyeh seen flat, after the real scarf and the
    // Wikimedia Commons "Keffiyeh-frieze.png" (CC0): the fishnet in the middle
    // (beads on a dashed diamond net), framed on all four sides by woven grey
    // and black lines and bands of olive-leaf sprigs, crossing at the corners.
    Item {
        id: keff; width: 1920; height: 1080; visible: win.sceneName === "keffiyeh"
        Rectangle { anchors.fill: parent; color: "#efe9dd" }
        Canvas { anchors.fill: parent
            onPaint: {
                const c = getContext("2d"), W = width, H = height, ink = "#17181b", grey = "#8d8f93";
                const B = 190;                                   // border depth on each side
                // ---- fishnet field
                const gx = 46, gy = 23;
                c.strokeStyle = ink; c.fillStyle = ink; c.lineWidth = 3;
                const dash = (x1, y1, x2, y2) => { for (let k = 0; k < 4; k++) { const t1 = (k + 0.2) / 4, t2 = (k + 0.75) / 4;
                    c.beginPath(); c.moveTo(x1 + (x2 - x1) * t1, y1 + (y2 - y1) * t1); c.lineTo(x1 + (x2 - x1) * t2, y1 + (y2 - y1) * t2); c.stroke(); } };
                c.save(); c.beginPath(); c.rect(B + 10, B + 10, W - 2 * B - 20, H - 2 * B - 20); c.clip();
                for (let row = -1; row * gy < H; row++) {
                    const y = row * gy, off = (row % 2 ? gx / 2 : 0);
                    for (let x = -gx + off; x < W + gx; x += gx) { dash(x, y, x - gx / 2, y + gy); dash(x, y, x + gx / 2, y + gy); }
                }
                for (let row = -1; row * gy < H + gy; row++) {
                    const y = row * gy, off = (row % 2 ? gx / 2 : 0);
                    for (let x = -gx + off; x < W + gx; x += gx) {
                        c.save(); c.translate(x, y); c.rotate(-0.7); c.beginPath(); c.ellipse(-9, -6.5, 18, 13); c.fill(); c.restore(); }
                }
                c.restore();
                // ---- one side of the border, drawn along x (length L), depth going down from y = 0
                const leaf = (x, y, dir, u) => { c.beginPath(); c.moveTo(x, y);
                    c.bezierCurveTo(x - 0.12 * u, y + dir * 0.32 * u, x + 0.06 * u, y + dir * 0.68 * u, x + 0.42 * u, y + dir * 0.72 * u);
                    c.bezierCurveTo(x + 0.36 * u, y + dir * 0.42 * u, x + 0.24 * u, y + dir * 0.12 * u, x, y); c.fill(); };
                const side = (L) => {
                    c.fillStyle = grey; c.fillRect(0, 14, L, 10); c.fillRect(0, 30, L, 4);
                    c.fillStyle = ink;  c.fillRect(0, 40, L, 3);
                    // olive-leaf band
                    const u = 34;
                    for (const y of [74, 128]) for (let x = B + 8; x < L - B - 10; x += 0.95 * u) { leaf(x, y, -1, u); leaf(x, y, 1, u); }   // not in the corners
                    c.fillStyle = ink;  c.fillRect(0, 158, L, 3);
                    c.fillStyle = grey; c.fillRect(0, 166, L, 4); c.fillRect(0, 176, L, 10);
                    c.fillStyle = ink;
                };
                c.save(); side(W); c.restore();                                          // top
                c.save(); c.translate(W, H); c.rotate(Math.PI); side(W); c.restore();      // bottom
                c.save(); c.translate(0, H); c.rotate(-Math.PI / 2); side(H); c.restore(); // left
                c.save(); c.translate(W, 0); c.rotate(Math.PI / 2); side(H); c.restore();  // right
            }
            Component.onCompleted: requestPaint() }
        // the sunbird in the middle of the net, on a plain round patch
        Rectangle { anchors.centerIn: parent; width: 330; height: 330; radius: 165; color: "#efe9dd"
            border.width: 4; border.color: "#17181b"
            Rectangle { anchors.centerIn: parent; width: 300; height: 300; radius: 150; color: "transparent"
                border.width: 3; border.color: "#8d8f93" } }
        Image { id: kb; source: win.birdSrc; anchors.centerIn: parent; anchors.horizontalCenterOffset: 6
            width: 210; height: 210; visible: false; sourceSize.width: 210; sourceSize.height: 210; smooth: true }
        ColorOverlay { anchors.fill: kb; source: kb; color: "#17181b" }
        // soft light: a little darker at the edges, like cloth in a room
        RadialGradient { anchors.fill: parent
            gradient: Gradient { GradientStop { position: 0.35; color: "#00000000" } GradientStop { position: 0.9; color: "#40000000" } } }
    }

    // ================================================= 4. olive grove, paper cut
    Item {
        id: grove; width: 1920; height: 1080; visible: win.sceneName === "grove"
        Rectangle { anchors.fill: parent
            gradient: Gradient { GradientStop { position: 0; color: "#f8cf98" } GradientStop { position: 0.55; color: "#f08a5d" } GradientStop { position: 1; color: "#b4546b" } } }
        // sun with a slow breathing glow
        RadialGradient { x: 1350 - 400; y: 440 - 400; width: 800; height: 800
            opacity: 0.55 + 0.15 * win.osc(1)
            gradient: Gradient { GradientStop { position: 0; color: "#ccfff1c9" } GradientStop { position: 0.5; color: "#00fff1c9" } } }
        Rectangle { x: 1240; y: 330; width: 220; height: 220; radius: 110; color: "#fff1c9"; opacity: 0.95 }
        // thin clouds drifting
        Repeater { model: 3
            Rectangle { required property int index
                width: 520 - index * 90; height: 18; radius: 9; color: "#fff3df"; opacity: 0.35
                x: 1920 - win.cyc(1, index * 0.33) * (1920 + width); y: 200 + index * 70 } }   // wind blows the same way
        // sunbirds crossing the sky
        Repeater { model: 3
            Item { required property int index
                readonly property real p: win.cyc(1, index * 0.12)
                x: 2000 - p * 2200; y: 230 + index * 36 + 22 * win.osc(3, index)   // fly the way they face (left)
                Image { id: fb; source: win.birdSrc; width: 46 - index * 8; height: width; visible: false
                    sourceSize.width: 64; sourceSize.height: 64 }
                ColorOverlay { anchors.fill: fb; source: fb; color: "#3d2442"
                    transform: Scale { origin.y: fb.height / 2; yScale: 0.85 + 0.15 * Math.abs(win.osc(40)) } } } }
        // hills, back to front, each drifting a little (paper layers)
        Repeater { model: [ { y: 0.58, c: "#c86a6e", a: 70, d: 6 }, { y: 0.68, c: "#9a4f66", a: 60, d: 10 },
                            { y: 0.79, c: "#6c3a5a", a: 50, d: 16 }, { y: 0.9, c: "#3d2442", a: 40, d: 24 } ]
            Item { required property var modelData; required property int index
                width: 1920; height: 1080
                x: modelData.d * win.osc(1, index)
                Shape { id: hill; x: -60; width: 2040; height: 1080; preferredRendererType: Shape.CurveRenderer; visible: false
                    ShapePath { strokeWidth: -1; fillColor: modelData.c; startX: 0; startY: 1080 * modelData.y
                        PathCubic { x: 2040; y: 1080 * modelData.y - 20 * index; control1X: 560; control1Y: 1080 * modelData.y - modelData.a * 2; control2X: 1360; control2Y: 1080 * modelData.y + modelData.a }
                        PathLine { x: 2040; y: 1080 } PathLine { x: 0; y: 1080 } } }
                DropShadow { anchors.fill: hill; source: hill; verticalOffset: -6; radius: 24; samples: 49; color: "#55000000" }
                Repeater { model: 5 - index
                    Item { required property int index
                        readonly property int row: parent.index
                        x: 180 + index * 380 + row * 140; y: 1080 * modelData.y - 150 + row * 10
                        rotation: 1.5 * win.osc(1, index + row)
                        transformOrigin: Item.Bottom
                        width: 70; height: 160
                        Rectangle { x: 28; y: 70; width: 10; height: 90; radius: 3; color: Qt.darker(modelData.c, 1.1) }
                        Repeater { model: 6
                            Rectangle { required property int index
                                x: [0, 30, -16, 46, 16, 34][index]; y: [30, 20, 54, 52, 0, 60][index]
                                width: 46; height: 30; radius: 15; color: Qt.darker(modelData.c, 1.18 + (index % 2) * 0.06) } } } } } }
    }
}
