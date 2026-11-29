import QtQuick
import QtQuick.Window
import QtQuick.Shapes

// Sunbird 60-second release trailer (1920x1080, 30 fps, 1800 frames).
// Real screenshots and real installer captures only — no fake UI mockups.
//
// Usage:
//   QT_QPA_PLATFORM=offscreen QT_SCALE_FACTOR=1 qml6 promo/trailer.qml -- OUT_DIR LIVE_DIR [START_FRAME] [END_FRAME]
//   QT_QPA_PLATFORM=offscreen QT_SCALE_FACTOR=1 qml6 promo/trailer.qml -- OUT_DIR LIVE_DIR @60,135,270
Window {
    id: win
    width: 1920
    height: 1080
    visible: true
    color: "#040715"

    // ---- CLI arguments ------------------------------------------------------
    readonly property var cliArgs: {
        const a = Qt.application.arguments;
        const sep = a.indexOf("--");
        return sep >= 0 ? a.slice(sep + 1) : [];
    }
    readonly property string outDir: cliArgs.length > 0 ? cliArgs[0] : "/tmp/sunbird-trailer-frames"
    readonly property string liveDir: cliArgs.length > 1 ? cliArgs[1] : ""
    readonly property string argStart: cliArgs.length > 2 ? cliArgs[2] : "0"
    readonly property string argEnd: cliArgs.length > 3 ? cliArgs[3] : "1800"

    readonly property bool listMode: argStart.indexOf("@") === 0
    readonly property var frameList: {
        if (!listMode) return [];
        return argStart.slice(1).split(",").map(function(s) { return Number(s); }).filter(function(n) { return !isNaN(n); });
    }
    readonly property int startFrame: listMode ? 0 : (Number(argStart) || 0)
    readonly property int endFrame: listMode ? frameList.length : (Number(argEnd) || 1800)

    readonly property real fps: 30.0
    readonly property int totalFrames: 1800
    readonly property real totalSec: totalFrames / fps

    property int cursor: startFrame
    property int frame: listMode ? (frameList.length > 0 ? frameList[0] : 0) : startFrame
    property real t: frame / fps

    // ---- Font & Palette -----------------------------------------------------
    FontLoader {
        id: rubikLoader
        source: Qt.resolvedUrl("footage/rubik.ttf")
    }
    readonly property string fontName: rubikLoader.status === FontLoader.Ready ? rubikLoader.name : "Rubik"

    readonly property color colNavyDeep: "#040715"
    readonly property color colNavy: "#0C132F"
    readonly property color colNavyLift: "#15204d"
    readonly property color colBlue: "#91cef5"
    readonly property color colBlueGlow: "#4d7cff"
    readonly property color colAmber: "#f2b866"
    readonly property color colAmberSoft: "#fff1c9"
    readonly property color colText: "#eef1ff"
    readonly property color colMuted: "#a8b6dc"

    // ---- Asset URLs ---------------------------------------------------------
    readonly property url imgDesktopNight: Qt.resolvedUrl("footage/desktop-night.png")
    readonly property url imgDesktopKeff: Qt.resolvedUrl("footage/desktop-keffiyeh.png")
    readonly property url imgLauncher: Qt.resolvedUrl("footage/launcher.png")
    readonly property url imgDashboard: Qt.resolvedUrl("footage/dashboard.png")
    readonly property url imgSettings: Qt.resolvedUrl("footage/settings.png")
    readonly property url imgSettingsKeff: Qt.resolvedUrl("footage/settings-keffiyeh.png")
    readonly property url imgOverview: Qt.resolvedUrl("footage/overview.png")

    readonly property url imgInstWelcome: Qt.resolvedUrl("footage/installer-welcome.png")
    readonly property url imgInstDisks: Qt.resolvedUrl("footage/installer-disks.png")
    readonly property url imgInstDrivers: Qt.resolvedUrl("footage/installer-drivers.png")

    readonly property url imgWallNight: Qt.resolvedUrl("../assets/wallpapers/sunbird-night.png")
    readonly property url imgWallKeff: Qt.resolvedUrl("../assets/wallpapers/sunbird-keffiyeh.png")
    readonly property url imgWallGrove: Qt.resolvedUrl("../assets/wallpapers/sunbird-grove.png")
    readonly property url imgWallGlow: Qt.resolvedUrl("../assets/wallpapers/sunbird-glow.png")

    readonly property url imgLogoMono: Qt.resolvedUrl("../assets/logo/sunbird-mono-512.png")
    readonly property url imgBirdSil: Qt.resolvedUrl("../assets/logo/sunbird-bird-256.png")

    // ---- Math & easing helpers ----------------------------------------------
    function clamp01(v) { return Math.max(0, Math.min(1, v)); }
    function span(a, b) { return clamp01((t - a) / Math.max(0.0001, b - a)); }
    function lerp(a, b, p) { return a + (b - a) * p; }
    function easeOutCubic(v) { const u = 1 - clamp01(v); return 1 - u * u * u; }
    function easeInCubic(v) { const u = clamp01(v); return u * u * u; }
    function easeInOutCubic(v) {
        const x = clamp01(v);
        return x < 0.5 ? 4 * x * x * x : 1 - Math.pow(-2 * x + 2, 3) / 2;
    }
    function easeOutQuint(v) { const u = 1 - clamp01(v); return 1 - u * u * u * u * u; }
    function windowFade(startSec, endSec, fadeInSec, fadeOutSec) {
        const fi = easeOutCubic(span(startSec, startSec + fadeInSec));
        const fo = 1 - easeInCubic(span(endSec - fadeOutSec, endSec));
        return clamp01(Math.min(fi, fo));
    }
    function hash01(seed) {
        const x = Math.sin(seed * 127.1 + 311.7) * 43758.5453123;
        return x - Math.floor(x);
    }
    function pad4(n) {
        return String(Math.max(0, Math.floor(n))).padStart(4, "0");
    }

    // ---- Reusable Canvas radial glow ----------------------------------------
    component RadialGlow: Canvas {
        property color innerColor: "#4091cef5"
        property color midColor: "#00000000"
        property real midStop: 0.45
        property color outerColor: "#00000000"
        renderTarget: Canvas.Image
        onPaint: {
            const c = getContext("2d");
            c.clearRect(0, 0, width, height);
            c.save();
            c.translate(width / 2, height / 2);
            const r = Math.min(width, height) / 2;
            c.scale(width / (2 * r), height / (2 * r));
            const g = c.createRadialGradient(0, 0, 0, 0, 0, r);
            g.addColorStop(0.0, innerColor);
            g.addColorStop(midStop, midColor);
            g.addColorStop(1.0, outerColor);
            c.fillStyle = g;
            c.beginPath();
            c.arc(0, 0, r, 0, Math.PI * 2);
            c.fill();
            c.restore();
        }
        Component.onCompleted: requestPaint()
    }

    // ---- Reusable Section Header (01 — DESKTOP + Headline) ------------------
    component SectionHeader: Item {
        property string labelText: ""
        property string headlineText: ""
        property real startSec: 0
        property real endSec: 6
        property color accentColor: win.colBlue

        readonly property real labelIn: win.easeOutCubic(win.span(startSec + 0.08, startSec + 0.65))
        readonly property real headIn: win.easeOutCubic(win.span(startSec + 0.22, startSec + 0.85))
        readonly property real fadeOut: 1 - win.easeInCubic(win.span(endSec - 0.50, endSec))

        width: 1920
        height: 190
        y: 36

        // Tracked section tag with subtle hairlines
        Row {
            anchors.horizontalCenter: parent.horizontalCenter
            y: 16 + 10 * (1 - parent.labelIn)
            spacing: 14
            opacity: parent.labelIn * parent.fadeOut

            Rectangle {
                anchors.verticalCenter: parent.verticalCenter
                width: 40; height: 2
                color: Qt.rgba(accentColor.r, accentColor.g, accentColor.b, 0.7)
            }
            Text {
                text: labelText
                color: accentColor
                font.family: win.fontName
                font.pixelSize: 21
                font.weight: Font.Bold
                font.letterSpacing: 5.0
            }
            Rectangle {
                anchors.verticalCenter: parent.verticalCenter
                width: 40; height: 2
                color: Qt.rgba(accentColor.r, accentColor.g, accentColor.b, 0.7)
            }
        }

        // Big centered one-line tagline
        Text {
            anchors.horizontalCenter: parent.horizontalCenter
            y: 54 + 14 * (1 - parent.headIn)
            opacity: parent.headIn * parent.fadeOut
            text: headlineText
            color: win.colText
            font.family: win.fontName
            font.pixelSize: 52
            font.weight: Font.Medium
            font.letterSpacing: -0.5
        }
    }

    // ---- Reusable Floating Glassy Screen Frame ------------------------------
    // Pure QtQuick + Canvas2D (no GPU shaders), so it renders identically and
    // crisply in both headless offscreen and Wayland GPU modes.
    component GlassFrame: Item {
        id: gf
        property url imageSource: ""
        property real zoomScale: 1.0
        property real focusX: 0.5
        property real focusY: 0.5
        property real cornerRadius: 22
        property real bezelPad: 9
        property color bezelColor: "#0a1128"
        property color rimColor: "#5091cef5"
        property bool cacheImage: true
        property bool smoothFill: true

        // Optional secondary wipe-over image (left-to-right reveal)
        property url wipeSource: ""
        property real wipeProgress: 0.0
        property color wipeGlowColor: win.colAmber

        readonly property real innerW: Math.max(1, gf.width - gf.bezelPad * 2)
        readonly property real innerH: Math.max(1, gf.height - gf.bezelPad * 2)
        readonly property real innerR: Math.max(6, gf.cornerRadius - gf.bezelPad)

        // Soft multi-layer elevation shadow (true rounded corners over starfield)
        Rectangle {
            x: -20; y: 14; width: gf.width + 40; height: gf.height + 38
            radius: gf.cornerRadius + 20
            color: "#1e01030b"
        }
        Rectangle {
            x: -11; y: 16; width: gf.width + 22; height: gf.height + 24
            radius: gf.cornerRadius + 11
            color: "#3601030b"
        }
        Rectangle {
            x: -4; y: 10; width: gf.width + 8; height: gf.height + 14
            radius: gf.cornerRadius + 4
            color: "#5201030b"
        }

        // Outer floating dark-glass display shell (true rounded corners)
        Rectangle {
            anchors.fill: parent
            radius: gf.cornerRadius
            color: gf.bezelColor
        }

        // Clipped screenshot viewport inside the bezel
        Item {
            id: viewport
            x: gf.bezelPad
            y: gf.bezelPad
            width: gf.innerW
            height: gf.innerH
            clip: true

            readonly property real dispW: gf.innerW * gf.zoomScale
            readonly property real dispH: gf.innerH * gf.zoomScale
            readonly property real imgX: Math.max(gf.innerW - dispW, Math.min(0, gf.innerW * (0.5 - gf.focusX * gf.zoomScale)))
            readonly property real imgY: Math.max(gf.innerH - dispH, Math.min(0, gf.innerH * (0.5 - gf.focusY * gf.zoomScale)))

            Rectangle { anchors.fill: parent; color: "#070c1e" }

            Image {
                x: viewport.imgX
                y: viewport.imgY
                width: viewport.dispW
                height: viewport.dispH
                source: gf.imageSource
                fillMode: gf.smoothFill ? Image.PreserveAspectCrop : Image.PreserveAspectFit
                smooth: true
                mipmap: true
                asynchronous: false
                cache: gf.cacheImage
            }

            // Optional left-to-right wipe overlay (used in Section 03 COLOUR)
            Item {
                visible: gf.wipeSource !== "" && gf.wipeProgress > 0.001
                x: 0; y: 0
                width: gf.innerW * win.clamp01(gf.wipeProgress)
                height: gf.innerH
                clip: true

                Image {
                    x: viewport.imgX
                    y: viewport.imgY
                    width: viewport.dispW
                    height: viewport.dispH
                    source: gf.wipeSource
                    fillMode: gf.smoothFill ? Image.PreserveAspectCrop : Image.PreserveAspectFit
                    smooth: true
                    mipmap: true
                    asynchronous: false
                    cache: gf.cacheImage
                }
            }

            // Luminous seam right along the wipe frontier
            Item {
                readonly property real wp: win.clamp01(gf.wipeProgress)
                visible: gf.wipeSource !== "" && wp > 0.004 && wp < 0.996
                x: gf.innerW * wp - 32
                y: 0
                width: 64
                height: gf.innerH
                opacity: Math.sin(Math.PI * wp)

                Rectangle {
                    anchors.fill: parent
                    gradient: Gradient {
                        orientation: Gradient.Horizontal
                        GradientStop { position: 0.0; color: "#00000000" }
                        GradientStop { position: 0.45; color: Qt.rgba(gf.wipeGlowColor.r, gf.wipeGlowColor.g, gf.wipeGlowColor.b, 0.35) }
                        GradientStop { position: 0.50; color: "#eeffffff" }
                        GradientStop { position: 0.55; color: Qt.rgba(gf.wipeGlowColor.r, gf.wipeGlowColor.g, gf.wipeGlowColor.b, 0.35) }
                        GradientStop { position: 1.0; color: "#00000000" }
                    }
                }
            }

            // Antialiased rounded inner-corner fillets matching bezelColor
            Canvas {
                anchors.fill: parent
                renderTarget: Canvas.Image
                onPaint: {
                    const c = getContext("2d");
                    const w = width, h = height, r = gf.innerR;
                    c.clearRect(0, 0, w, h);
                    c.fillStyle = gf.bezelColor;
                    // Top-left fillet
                    c.beginPath(); c.moveTo(0, 0); c.lineTo(r, 0); c.arcTo(0, 0, 0, r, r); c.closePath(); c.fill();
                    // Top-right fillet
                    c.beginPath(); c.moveTo(w, 0); c.lineTo(w - r, 0); c.arcTo(w, 0, w, r, r); c.closePath(); c.fill();
                    // Bottom-right fillet
                    c.beginPath(); c.moveTo(w, h); c.lineTo(w - r, h); c.arcTo(w, h, w, h - r, r); c.closePath(); c.fill();
                    // Bottom-left fillet
                    c.beginPath(); c.moveTo(0, h); c.lineTo(r, h); c.arcTo(0, h, 0, h - r, r); c.closePath(); c.fill();
                }
                Component.onCompleted: requestPaint()
            }
        }

        // Subtle inner screen border
        Rectangle {
            x: gf.bezelPad; y: gf.bezelPad
            width: gf.innerW; height: gf.innerH
            radius: gf.innerR
            color: "transparent"
            border.width: 1
            border.color: "#22ffffff"
        }

        // Crisp translucent outer glassy rim + top highlight sheen
        Rectangle {
            anchors.fill: parent
            radius: gf.cornerRadius
            color: "transparent"
            border.width: 1.5
            border.color: gf.rimColor
        }
        Rectangle {
            anchors.top: parent.top
            anchors.topMargin: 1
            anchors.horizontalCenter: parent.horizontalCenter
            width: parent.width * 0.56
            height: 1.5
            opacity: 0.62
            gradient: Gradient {
                orientation: Gradient.Horizontal
                GradientStop { position: 0.0; color: "#00ffffff" }
                GradientStop { position: 0.5; color: "#ccffffff" }
                GradientStop { position: 1.0; color: "#00ffffff" }
            }
        }
    }

    // ---- Frame capture loop -------------------------------------------------
    Timer {
        interval: 250
        running: true
        onTriggered: win.shoot()
    }

    function shoot() {
        if (listMode) {
            if (cursor >= frameList.length) { Qt.quit(); return; }
            frame = frameList[cursor];
        } else {
            if (cursor >= endFrame) { Qt.quit(); return; }
            frame = cursor;
        }
        t = frame / fps;
        Qt.callLater(function() {
            stage.grabToImage(function(res) {
                res.saveToFile(outDir + "/" + pad4(frame) + ".png");
                cursor++;
                if ((listMode && cursor >= frameList.length) || (!listMode && cursor >= endFrame)) {
                    Qt.quit();
                } else {
                    win.shoot();
                }
            });
        });
    }

    // =========================================================================
    // MAIN 1920x1080 STAGE
    // =========================================================================
    Item {
        id: stage
        width: 1920
        height: 1080

        // ---- Persistent Living Night-Sky Canvas -----------------------------
        Rectangle {
            anchors.fill: parent
            gradient: Gradient {
                GradientStop { position: 0.0; color: "#040715" }
                GradientStop { position: 0.52; color: "#0C132F" }
                GradientStop { position: 1.0; color: "#141f49" }
            }
        }

        // Warmth factor: gently warms background ambient glow during Keffiyeh,
        // Olive Grove wallpaper, and End Card dawn
        readonly property real warmMood: Math.max(
            win.easeInOutCubic(win.span(19.2, 21.2)) * (1 - win.easeInOutCubic(win.span(25.5, 27.2))),
            win.easeInOutCubic(win.span(42.2, 43.8)) * (1 - win.easeInOutCubic(win.span(45.5, 47.0))),
            win.easeOutCubic(win.span(54.2, 56.2))
        )

        // Atmospheric blue nebula washes
        RadialGlow {
            x: 160 + 90 * Math.sin(win.t * 0.14)
            y: -180 + 40 * Math.cos(win.t * 0.12)
            width: 1400; height: 920
            opacity: (0.48 - 0.18 * stage.warmMood)
            innerColor: "#324d7cff"
            midColor: "#1491cef5"
            midStop: 0.42
        }
        RadialGlow {
            x: 780 - 80 * Math.sin(win.t * 0.11)
            y: 360 + 35 * Math.cos(win.t * 0.16)
            width: 1240; height: 840
            opacity: 0.34
            innerColor: "#2491cef5"
            midColor: "#0c4d7cff"
            midStop: 0.45
        }
        // Subtle amber warmth wash (blooms during Colour / Grove / End Card)
        RadialGlow {
            x: 960 - 700
            y: 540 - 460
            width: 1400; height: 920
            opacity: 0.10 + 0.48 * stage.warmMood
            innerColor: "#3af2b866"
            midColor: "#14f2b866"
            midStop: 0.40
        }

        // Persistent twinkling drifting starfield
        // Bright & rich during Intro (0..6s) and End Card (54..60s), softly dimmed during UI showcase
        readonly property real starFieldAlpha: {
            const introW = 1 - win.easeInOutCubic(win.span(5.4, 6.8));
            const endW = win.easeInOutCubic(win.span(53.4, 54.8));
            return 0.24 + 0.76 * Math.max(introW, endW);
        }
        Item {
            anchors.fill: parent
            opacity: stage.starFieldAlpha
            x: -26 * (win.t / win.totalSec)
            y: -12 * (win.t / win.totalSec)

            Repeater {
                model: 300
                Rectangle {
                    required property int index
                    readonly property real sx: win.hash01(index * 1.73 + 3.1)
                    readonly property real sy: win.hash01(index * 2.91 + 17.4)
                    readonly property real sz: win.hash01(index * 5.37 + 9.2)
                    x: sx * 1980
                    y: sy * 1110
                    width: index % 19 === 0 ? 3.0 : index % 5 === 0 ? 2.0 : 1.25
                    height: width
                    radius: width / 2
                    color: index % 11 === 0 ? "#ffe3b8" : index % 7 === 0 ? "#b8dcff" : "#ffffff"
                    opacity: (0.24 + 0.65 * sz) * (0.48 + 0.52 * Math.sin(win.t * (1.3 + (index % 5) * 0.45) + sz * 6.283))
                }
            }
        }

        // =====================================================================
        // SCENE 0: INTRO (0.0 – 6.0 s)
        // Night sky with stars, Sunbird constellation, & two calm taglines
        // =====================================================================
        Item {
            id: introScene
            anchors.fill: parent
            visible: win.t < 6.4
            readonly property real sceneAlpha: 1 - win.easeInCubic(win.span(5.4, 6.2))
            opacity: sceneAlpha

            // Subtle milky-way diagonal nebula (inspired by walls.qml)
            Item {
                anchors.fill: parent
                opacity: 0.48 * win.easeOutCubic(win.span(0.0, 1.8))
                Repeater {
                    model: 7
                    RadialGlow {
                        required property int index
                        x: -180 + index * 300
                        y: 660 - index * 100
                        width: 760; height: 500
                        innerColor: index % 3 === 0 ? "#285d6bd8"
                                  : index % 3 === 1 ? "#208a5fc0"
                                  : "#1ac17fae"
                        midColor: "#00000000"
                        midStop: 0.52
                    }
                }
            }

            // Sunbird constellation gently drawing in behind the words
            Item {
                id: introCons
                x: 960 - 340
                y: 540 - 360
                width: 680; height: 680
                opacity: 0.52 * win.easeOutCubic(win.span(0.4, 2.2))

                readonly property var pts: ({
                    beak: [0.07, 0.42], head: [0.36, 0.40], crown: [0.42, 0.33], chest: [0.44, 0.55],
                    wb: [0.56, 0.36], w1: [0.72, 0.05], w2: [0.80, 0.20], w3: [0.77, 0.33], back: [0.66, 0.45],
                    belly: [0.56, 0.68], tb: [0.55, 0.80], t1: [0.58, 0.96], t2: [0.70, 0.92]
                })
                readonly property var links: [
                    ["beak","head"],["head","crown"],["crown","wb"],["wb","w1"],["w1","w2"],["w2","w3"],
                    ["w3","back"],["back","belly"],["head","chest"],["chest","belly"],["belly","tb"],["tb","t1"],["tb","t2"]
                ]
                readonly property real drawP: win.easeInOutCubic(win.span(0.5, 4.6))

                Image {
                    source: win.imgBirdSil
                    anchors.fill: parent
                    sourceSize.width: 680; sourceSize.height: 680
                    smooth: true
                    opacity: 0.07 * win.easeOutCubic(win.span(1.8, 4.2))
                }

                Repeater {
                    model: introCons.links.length
                    Shape {
                        required property int index
                        anchors.fill: parent
                        preferredRendererType: Shape.CurveRenderer
                        readonly property var a: introCons.pts[introCons.links[index][0]]
                        readonly property var b: introCons.pts[introCons.links[index][1]]
                        readonly property real k: win.clamp01(introCons.drawP * introCons.links.length - index)
                        opacity: 0.48 * (k > 0 ? 1 : 0)
                        ShapePath {
                            strokeColor: "#91cef5"
                            strokeWidth: 1.6
                            fillColor: "transparent"
                            capStyle: ShapePath.RoundCap
                            startX: a[0] * 680; startY: a[1] * 680
                            PathLine {
                                x: (a[0] + (b[0] - a[0]) * k) * 680
                                y: (a[1] + (b[1] - a[1]) * k) * 680
                            }
                        }
                    }
                }

                Repeater {
                    model: Object.keys(introCons.pts)
                    Item {
                        required property string modelData
                        required property int index
                        readonly property var p: introCons.pts[modelData]
                        x: p[0] * 680; y: p[1] * 680
                        readonly property real tw: 0.65 + 0.35 * Math.sin(win.t * (2.0 + index % 3) + index)
                        Rectangle {
                            anchors.centerIn: parent; width: 28; height: 28; radius: 14
                            color: "#4d7cff"; opacity: 0.16 * tw
                        }
                        Rectangle {
                            anchors.centerIn: parent; width: 10; height: 10; radius: 5
                            color: "#91cef5"; opacity: 0.42 * tw
                        }
                        Rectangle {
                            anchors.centerIn: parent; width: 4.5; height: 4.5; radius: 2.25
                            color: "white"; opacity: tw
                        }
                    }
                }
            }

            // Graceful shooting star during intro
            Item {
                readonly property real p: (win.t - 2.35) / 0.85
                visible: p >= 0 && p <= 1
                x: 1620 - p * 740
                y: 135 + p * 255
                rotation: 160
                Rectangle {
                    width: 240; height: 2.4; radius: 1.2
                    opacity: Math.sin(Math.PI * parent.p) * 0.85
                    gradient: Gradient {
                        orientation: Gradient.Horizontal
                        GradientStop { position: 0.0; color: "#ffffff" }
                        GradientStop { position: 1.0; color: "#00ffffff" }
                    }
                }
            }

            // Line 1: "We wanted Linux to feel like home." (0.45 – 3.15 s)
            Item {
                anchors.fill: parent
                readonly property real pIn: win.easeOutCubic(win.span(0.45, 1.35))
                readonly property real pOut: 1 - win.easeInCubic(win.span(2.55, 3.20))
                opacity: pIn * pOut
                Text {
                    anchors.centerIn: parent
                    anchors.verticalCenterOffset: 16 * (1 - parent.pIn) - 8 * (1 - parent.pOut)
                    text: "We wanted Linux to feel like home."
                    color: win.colText
                    font.family: win.fontName
                    font.pixelSize: 60
                    font.weight: Font.Light
                    font.letterSpacing: -0.4
                }
            }

            // Line 2: "So we built Sunbird." (3.25 – 5.85 s)
            Item {
                anchors.fill: parent
                readonly property real pIn: win.easeOutCubic(win.span(3.25, 4.15))
                readonly property real pOut: 1 - win.easeInCubic(win.span(5.25, 5.95))
                opacity: pIn * pOut

                RadialGlow {
                    anchors.centerIn: parent
                    width: 960; height: 340
                    opacity: 0.65 * parent.pIn
                    innerColor: "#3091cef5"
                    midColor: "#14f2b866"
                    midStop: 0.45
                }

                Row {
                    anchors.centerIn: parent
                    anchors.verticalCenterOffset: 16 * (1 - parent.pIn)
                    scale: 0.97 + 0.03 * parent.pIn
                    spacing: 0
                    Text {
                        text: "So we built "
                        color: win.colText
                        font.family: win.fontName
                        font.pixelSize: 64
                        font.weight: Font.Light
                        font.letterSpacing: -0.5
                    }
                    Text {
                        text: "Sunbird."
                        color: win.colBlue
                        font.family: win.fontName
                        font.pixelSize: 64
                        font.weight: Font.Medium
                        font.letterSpacing: -0.5
                    }
                }
            }

            // Initial fade in from pure night
            Rectangle {
                anchors.fill: parent
                color: "#03050e"
                opacity: 1 - win.easeOutCubic(win.span(0.0, 0.7))
            }
        }

        // =====================================================================
        // SCENE 1: 01 — DESKTOP (6.0 – 12.0 s)
        // desktop-night in floating rounded frame with soft shadow, slow push-in
        // =====================================================================
        Item {
            id: scene01
            anchors.fill: parent
            visible: win.t >= 5.8 && win.t <= 12.3
            readonly property real alpha: win.windowFade(6.0, 12.0, 0.65, 0.55)
            readonly property real enterP: win.easeOutCubic(win.span(6.0, 7.1))
            readonly property real pushP: win.easeInOutCubic(win.span(6.0, 12.0))

            SectionHeader {
                labelText: "01 — DESKTOP"
                headlineText: "A desktop that stays out of your way."
                startSec: 6.0; endSec: 12.0
                accentColor: win.colBlue
            }

            GlassFrame {
                x: (1920 - width) / 2
                y: 222 + 34 * (1 - scene01.enterP) - 6 * scene01.pushP
                width: 1320; height: 742
                opacity: scene01.alpha
                scale: (0.955 + 0.045 * scene01.enterP) * (1.00 + 0.045 * scene01.pushP)
                imageSource: win.imgDesktopNight
                zoomScale: 1.00
                focusX: 0.50
                focusY: 0.50
                rimColor: "#4891cef5"
            }
        }

        // =====================================================================
        // SCENE 2: 02 — LAUNCHER (12.0 – 18.0 s)
        // Zoom into launcher panel + tactile Super + Space keycaps
        // =====================================================================
        Item {
            id: scene02
            anchors.fill: parent
            visible: win.t >= 11.8 && win.t <= 18.3
            readonly property real alpha: win.windowFade(12.0, 18.0, 0.60, 0.55)
            readonly property real enterP: win.easeOutCubic(win.span(12.0, 13.0))
            readonly property real zoomP: win.easeInOutCubic(win.span(12.8, 16.8))
            readonly property real keysIn: win.easeOutCubic(win.span(12.45, 13.15))
            // Gentle keycap illumination pulse right when the zoom begins
            readonly property real keyPulse: Math.sin(Math.PI * win.clamp01((win.t - 12.85) / 0.95))

            SectionHeader {
                labelText: "02 — LAUNCHER"
                headlineText: "Everything, one key away."
                startSec: 12.0; endSec: 18.0
                accentColor: win.colBlue
            }

            GlassFrame {
                x: (1920 - width) / 2
                y: 204 + 28 * (1 - scene02.enterP)
                width: 1248; height: 702
                opacity: scene02.alpha
                scale: 0.96 + 0.04 * scene02.enterP
                imageSource: win.imgLauncher
                zoomScale: 1.02 + 0.54 * scene02.zoomP
                focusX: 0.50
                focusY: 0.44
                rimColor: "#5091cef5"
            }

            // Glassy Super + Space keycaps below frame
            Row {
                anchors.horizontalCenter: parent.horizontalCenter
                y: 942 + 16 * (1 - scene02.keysIn)
                spacing: 16
                opacity: scene02.keysIn * scene02.alpha

                // Super keycap
                Rectangle {
                    width: 126; height: 54; radius: 13
                    color: Qt.rgba(0.09, 0.14, 0.28, 0.88)
                    border.width: 1.5
                    border.color: Qt.rgba(0.57, 0.81, 0.96, 0.45 + 0.50 * scene02.keyPulse)
                    scale: 1.0 - 0.03 * scene02.keyPulse
                    Rectangle {
                        anchors.left: parent.left; anchors.right: parent.right; anchors.bottom: parent.bottom
                        anchors.margins: 2; height: 5; radius: 4
                        color: "#33000000"
                    }
                    Text {
                        anchors.centerIn: parent
                        anchors.verticalCenterOffset: -1
                        text: "Super"
                        color: win.colText
                        font.family: win.fontName
                        font.pixelSize: 22
                        font.weight: Font.Medium
                        font.letterSpacing: 0.6
                    }
                }

                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    text: "+"
                    color: win.colAmber
                    font.family: win.fontName
                    font.pixelSize: 26
                    font.weight: Font.Medium
                }

                // Space keycap
                Rectangle {
                    width: 184; height: 54; radius: 13
                    color: Qt.rgba(0.09, 0.14, 0.28, 0.88)
                    border.width: 1.5
                    border.color: Qt.rgba(0.57, 0.81, 0.96, 0.45 + 0.50 * scene02.keyPulse)
                    scale: 1.0 - 0.03 * scene02.keyPulse
                    Rectangle {
                        anchors.left: parent.left; anchors.right: parent.right; anchors.bottom: parent.bottom
                        anchors.margins: 2; height: 5; radius: 4
                        color: "#33000000"
                    }
                    Text {
                        anchors.centerIn: parent
                        anchors.verticalCenterOffset: -1
                        text: "Space"
                        color: win.colText
                        font.family: win.fontName
                        font.pixelSize: 22
                        font.weight: Font.Medium
                        font.letterSpacing: 0.8
                    }
                }
            }
        }

        // =====================================================================
        // SCENE 3: 03 — COLOUR (18.0 – 26.5 s)
        // Beat A: desktop-night wipes to desktop-keffiyeh (18.0 – 22.3 s)
        // Beat B: settings wipes to settings-keffiyeh with zoom (22.3 – 26.5 s)
        // =====================================================================
        Item {
            id: scene03
            anchors.fill: parent
            visible: win.t >= 17.8 && win.t <= 26.8
            readonly property real alpha: win.windowFade(18.0, 26.5, 0.60, 0.55)
            readonly property real enterP: win.easeOutCubic(win.span(18.0, 18.9))

            // Beat A -> Beat B smooth crossfade around 22.0 – 22.7 s
            readonly property real beatBAlpha: win.easeInOutCubic(win.span(22.0, 22.7))
            readonly property real wipeDesktop: win.easeInOutCubic(win.span(19.0, 21.1))
            readonly property real wipeSettings: win.easeInOutCubic(win.span(23.2, 25.1))
            readonly property real zoomSettings: win.easeInOutCubic(win.span(22.7, 26.2))

            SectionHeader {
                labelText: "03 — COLOUR"
                headlineText: "Your wallpaper paints the desktop."
                startSec: 18.0; endSec: 26.5
                accentColor: win.colAmber
            }

            // Beat A: Desktop Night -> Desktop Keffiyeh wipe (full desktop + bars unclipped)
            GlassFrame {
                x: (1920 - width) / 2
                y: 214 + 28 * (1 - scene03.enterP)
                width: 1296; height: 729
                visible: scene03.beatBAlpha < 0.999
                opacity: scene03.alpha * (1 - scene03.beatBAlpha)
                scale: (0.96 + 0.04 * scene03.enterP) * (1.00 + 0.03 * win.easeInOutCubic(win.span(18.0, 22.5)))
                imageSource: win.imgDesktopNight
                wipeSource: win.imgDesktopKeff
                wipeProgress: scene03.wipeDesktop
                wipeGlowColor: win.colAmber
                zoomScale: 1.00
                focusX: 0.50; focusY: 0.50
                rimColor: scene03.wipeDesktop > 0.5 ? "#58f2b866" : "#4891cef5"
            }

            // Beat B: Settings (Night) -> Settings (Keffiyeh) wipe with gentle push-in
            GlassFrame {
                x: (1920 - width) / 2
                y: 214
                width: 1296; height: 729
                visible: scene03.beatBAlpha > 0.001
                opacity: scene03.alpha * scene03.beatBAlpha
                scale: 1.00 + 0.03 * scene03.zoomSettings
                imageSource: win.imgSettings
                wipeSource: win.imgSettingsKeff
                wipeProgress: scene03.wipeSettings
                wipeGlowColor: win.colAmber
                zoomScale: 1.00 + 0.14 * scene03.zoomSettings
                focusX: 0.52
                focusY: 0.56
                rimColor: scene03.wipeSettings > 0.5 ? "#58f2b866" : "#4891cef5"
            }

            // Subtle caption pill below frame indicating the live palette shift
            Rectangle {
                anchors.horizontalCenter: parent.horizontalCenter
                y: 974
                width: colourPillText.implicitWidth + 44
                height: 38; radius: 19
                opacity: scene03.alpha * 0.92
                color: "#aa0d1636"
                border.width: 1
                border.color: scene03.wipeDesktop > 0.5 ? "#55f2b866" : "#4491cef5"

                Text {
                    id: colourPillText
                    anchors.centerIn: parent
                    text: scene03.beatBAlpha < 0.5
                          ? (scene03.wipeDesktop < 0.45 ? "Night" : "Night  →  Keffiyeh")
                          : "The settings follow it too"
                    color: win.colMuted
                    font.family: win.fontName
                    font.pixelSize: 16
                    font.weight: Font.Medium
                    font.letterSpacing: 0.4
                }
            }
        }

        // =====================================================================
        // SCENE 4: 04 — DASHBOARD (26.5 – 32.5 s)
        // Zoom on the dashboard hanging cleanly from the top bar
        // =====================================================================
        Item {
            id: scene04
            anchors.fill: parent
            visible: win.t >= 26.3 && win.t <= 32.8
            readonly property real alpha: win.windowFade(26.5, 32.5, 0.60, 0.55)
            readonly property real enterP: win.easeOutCubic(win.span(26.5, 27.5))
            readonly property real zoomP: win.easeInOutCubic(win.span(27.1, 31.6))

            SectionHeader {
                labelText: "04 — DASHBOARD"
                headlineText: "Your day at a glance."
                startSec: 26.5; endSec: 32.5
                accentColor: win.colBlue
            }

            GlassFrame {
                x: (1920 - width) / 2
                y: 222 + 30 * (1 - scene04.enterP)
                width: 1320; height: 742
                opacity: scene04.alpha
                scale: 0.96 + 0.04 * scene04.enterP
                imageSource: win.imgDashboard
                // Zooms smoothly toward top-center so the bar + hanging dashboard fill the frame
                zoomScale: 1.02 + 0.56 * scene04.zoomP
                focusX: 0.50
                focusY: 0.255
                rimColor: "#5091cef5"
            }
        }

        // =====================================================================
        // SCENE 5: 05 — WORKSPACES (32.5 – 38.5 s)
        // Overview with calm cinematic push-in
        // =====================================================================
        Item {
            id: scene05
            anchors.fill: parent
            visible: win.t >= 32.3 && win.t <= 38.8
            readonly property real alpha: win.windowFade(32.5, 38.5, 0.60, 0.55)
            readonly property real enterP: win.easeOutCubic(win.span(32.5, 33.5))
            readonly property real pushP: win.easeInOutCubic(win.span(32.8, 38.0))

            SectionHeader {
                labelText: "05 — WORKSPACES"
                headlineText: "All your workspaces, in one view."
                startSec: 32.5; endSec: 38.5
                accentColor: win.colBlue
            }

            GlassFrame {
                x: (1920 - width) / 2
                y: 222 + 30 * (1 - scene05.enterP)
                width: 1320; height: 742
                opacity: scene05.alpha
                scale: 0.96 + 0.04 * scene05.enterP
                imageSource: win.imgOverview
                zoomScale: 1.00 + 0.30 * scene05.pushP
                focusX: 0.50
                focusY: 0.50
                rimColor: "#5091cef5"
            }
        }

        // =====================================================================
        // SCENE 6: 06 — WALLPAPERS (38.5 – 47.0 s)
        // Four original wallpapers sliding past; Night & Grove are LIVE video!
        // =====================================================================
        Item {
            id: scene06
            anchors.fill: parent
            visible: win.t >= 38.3 && win.t <= 47.3
            readonly property real alpha: win.windowFade(38.5, 47.0, 0.60, 0.60)
            readonly property real enterP: win.easeOutCubic(win.span(38.5, 39.4))

            // Smooth stepped carousel position 0..3 with gentle continuous drift
            readonly property real glidePos: {
                const seg1 = win.easeInOutCubic(win.span(40.3, 41.2));
                const seg2 = win.easeInOutCubic(win.span(42.3, 43.2));
                const seg3 = win.easeInOutCubic(win.span(44.8, 45.7));
                const microDrift = 0.04 * (win.span(38.5, 47.0) - 0.5);
                return seg1 + seg2 + seg3 + microDrift;
            }

            // Live video frame index for Night & Grove (0..269 at 30 fps)
            readonly property int liveIdx: Math.max(0, Math.min(269, Math.floor((win.t - 38.3) * 30)))
            readonly property bool useLiveFrames: win.liveDir !== "" && win.t >= 38.3 && win.t <= 47.3

            readonly property url liveNightSrc: useLiveFrames
                ? ("file://" + win.liveDir + "/night/" + win.pad4(liveIdx) + ".jpg")
                : win.imgWallNight
            readonly property url liveGroveSrc: useLiveFrames
                ? ("file://" + win.liveDir + "/grove/" + win.pad4(liveIdx) + ".jpg")
                : win.imgWallGrove

            SectionHeader {
                labelText: "06 — WALLPAPERS"
                headlineText: "Original wallpapers, made in Palestine."
                startSec: 38.5; endSec: 47.0
                accentColor: win.colAmber
            }

            readonly property var wallCards: [
                { title: "Night",         badge: "LIVE", accent: "#91cef5", isLive: 1 },
                { title: "Keffiyeh",      badge: "STILL",   accent: "#f2b866", isLive: 0 },
                { title: "Grove",         badge: "LIVE", accent: "#f2b866", isLive: 2 },
                { title: "Glow",          badge: "STILL",   accent: "#91cef5", isLive: 3 }
            ]

            Item {
                anchors.fill: parent
                opacity: scene06.alpha

                Repeater {
                    model: scene06.wallCards.length
                    Item {
                        required property int index
                        readonly property var card: scene06.wallCards[index]
                        readonly property real dist: index - scene06.glidePos
                        readonly property real absDist: Math.abs(dist)
                        readonly property real focusW: win.clamp01(1 - absDist * 0.85)
                        readonly property real cardScale: 0.82 + 0.18 * focusW

                        width: 1080
                        height: 675
                        x: (1920 - width) / 2 + dist * 1140
                        y: 238 + 26 * (1 - scene06.enterP) + 22 * (1 - focusW)
                        scale: cardScale
                        opacity: win.clamp01(0.32 + 0.68 * focusW)
                        z: Math.round(100 - absDist * 20)

                        GlassFrame {
                            x: 0; y: 0
                            width: 1080; height: 608
                            cornerRadius: 22
                            imageSource: card.isLive === 1 ? scene06.liveNightSrc
                                       : card.isLive === 2 ? scene06.liveGroveSrc
                                       : card.isLive === 0 ? win.imgWallKeff
                                       : win.imgWallGlow
                            cacheImage: card.isLive !== 1 && card.isLive !== 2
                            zoomScale: 1.00 + 0.04 * focusW
                            rimColor: focusW > 0.5
                                ? Qt.rgba(Qt.color(card.accent).r, Qt.color(card.accent).g, Qt.color(card.accent).b, 0.55)
                                : "#2891cef5"
                        }

                        // Card caption below wallpaper
                        Row {
                            anchors.horizontalCenter: parent.horizontalCenter
                            y: 632
                            spacing: 14
                            opacity: win.clamp01(focusW * 1.25)

                            Text {
                                anchors.verticalCenter: parent.verticalCenter
                                text: card.title
                                color: win.colText
                                font.family: win.fontName
                                font.pixelSize: 22
                                font.weight: Font.Medium
                            }
                            Rectangle {
                                anchors.verticalCenter: parent.verticalCenter
                                width: badgeTxt.implicitWidth + 22
                                height: 26; radius: 13
                                color: card.isLive === 1 || card.isLive === 2 ? "#30f2b866" : "#2291cef5"
                                border.width: 1
                                border.color: card.isLive === 1 || card.isLive === 2 ? "#88f2b866" : "#6691cef5"
                                Text {
                                    id: badgeTxt
                                    anchors.centerIn: parent
                                    text: card.badge
                                    color: card.isLive === 1 || card.isLive === 2 ? win.colAmber : win.colBlue
                                    font.family: win.fontName
                                    font.pixelSize: 11
                                    font.weight: Font.DemiBold
                                    font.letterSpacing: 1.6
                                }
                            }
                        }
                    }
                }
            }
        }

        // =====================================================================
        // SCENE 7: 07 — INSTALL (47.0 – 54.0 s)
        // Three REAL curses installer screens (Welcome, Disks, Drivers)
        // =====================================================================
        Item {
            id: scene07
            anchors.fill: parent
            visible: win.t >= 46.8 && win.t <= 54.3
            readonly property real alpha: win.windowFade(47.0, 54.0, 0.60, 0.60)
            readonly property real enterP: win.easeOutCubic(win.span(47.0, 48.0))

            // Smooth focal progression across the 3 real screens: 0 -> 1 -> 2
            readonly property real focusIdx: {
                const s1 = win.easeInOutCubic(win.span(48.9, 49.65));
                const s2 = win.easeInOutCubic(win.span(51.2, 51.95));
                return s1 + s2;
            }

            SectionHeader {
                labelText: "07 — INSTALL"
                headlineText: "Install in a few steps."
                startSec: 47.0; endSec: 54.0
                accentColor: win.colBlue
            }

            readonly property var instCards: [
                { num: "01", title: "Welcome",  src: win.imgInstWelcome },
                { num: "02", title: "Disks",    src: win.imgInstDisks },
                { num: "03", title: "Drivers",  src: win.imgInstDrivers }
            ]

            Item {
                anchors.fill: parent
                opacity: scene07.alpha

                Repeater {
                    model: scene07.instCards.length
                    Item {
                        required property int index
                        readonly property var card: scene07.instCards[index]
                        readonly property real dist: index - scene07.focusIdx
                        readonly property real absDist: Math.abs(dist)
                        readonly property real focusW: win.clamp01(1 - absDist * 0.92)
                        readonly property real cardScale: 0.94 + 0.06 * focusW

                        // One screen at a time, centred and large enough to read
                        // (native capture 885x975, ratio 0.9077 -> 640x705).
                        width: 640
                        height: 705
                        x: (1920 - width) / 2 + dist * 90
                        y: 236 + 28 * (1 - scene07.enterP)
                        scale: cardScale
                        opacity: focusW * focusW
                        z: Math.round(100 - absDist * 30)

                        GlassFrame {
                            anchors.fill: parent
                            cornerRadius: 18
                            imageSource: card.src
                            smoothFill: false
                            zoomScale: 1.0
                            rimColor: focusW > 0.5 ? "#7891cef5" : "#2a91cef5"
                        }
                    }
                }

                // Step pill strip below the three installer frames
                Row {
                    anchors.horizontalCenter: parent.horizontalCenter
                    y: 966
                    spacing: 26

                    Repeater {
                        model: scene07.instCards.length
                        Row {
                            required property int index
                            readonly property var card: scene07.instCards[index]
                            readonly property real activeW: win.clamp01(1 - Math.abs(index - scene07.focusIdx))
                            spacing: 9

                            Rectangle {
                                anchors.verticalCenter: parent.verticalCenter
                                width: 8 + 14 * activeW; height: 8; radius: 4
                                color: activeW > 0.5 ? win.colBlue : "#3b4c78"
                            }
                            Text {
                                anchors.verticalCenter: parent.verticalCenter
                                text: card.num + "  " + card.title
                                color: activeW > 0.5 ? win.colText : win.colMuted
                                opacity: 0.55 + 0.45 * activeW
                                font.family: win.fontName
                                font.pixelSize: 17
                                font.weight: activeW > 0.5 ? Font.Medium : Font.Normal
                            }
                        }
                    }
                }
            }
        }

        // =====================================================================
        // SCENE 8: END CARD (54.0 – 60.0 s)
        // Dawn horizon, Sunbird bird logo, "Sunbird", "Simple. Free. Yours.",
        // "Free and open source · github.com/kopfror/Sunbird-dot"
        // =====================================================================
        Item {
            id: endScene
            anchors.fill: parent
            visible: win.t >= 53.7
            readonly property real dawnP: win.easeOutCubic(win.span(54.0, 55.8))
            readonly property real logoP: win.easeOutCubic(win.span(54.2, 55.2))
            readonly property real titleP: win.easeOutCubic(win.span(54.65, 55.55))
            readonly property real tagP: win.easeOutCubic(win.span(55.10, 56.00))
            readonly property real footP: win.easeOutCubic(win.span(55.55, 56.45))

            opacity: win.easeOutCubic(win.span(53.8, 54.6))

            // Curved atmospheric horizon rings (echoing Sunbird's dawn aesthetic)
            Repeater {
                model: [
                    { g: 58, c: "#1a4d7cff" },
                    { g: 28, c: "#344d7cff" },
                    { g: 11, c: "#6691cef5" },
                    { g: 0,  c: "#ff050814" }
                ]
                Shape {
                    required property var modelData
                    anchors.fill: parent
                    preferredRendererType: Shape.CurveRenderer
                    opacity: endScene.dawnP
                    ShapePath {
                        strokeWidth: -1
                        fillColor: modelData.c
                        PathAngleArc {
                            centerX: 960
                            centerY: 880 + 2600
                            radiusX: 2600 + modelData.g
                            radiusY: 2600 + modelData.g
                            startAngle: 0
                            sweepAngle: 360
                        }
                    }
                }
            }

            // Warm amber sunrise glow breaking along the horizon
            RadialGlow {
                x: 960 - 880
                y: 880 - 300
                width: 1760; height: 600
                opacity: 0.25 + 0.72 * endScene.dawnP
                innerColor: "#a8f2b866"
                midColor: "#3891cef5"
                midStop: 0.30
            }
            Rectangle {
                anchors.horizontalCenter: parent.horizontalCenter
                y: 879
                width: 960 * endScene.dawnP
                height: 2
                opacity: 0.9
                gradient: Gradient {
                    orientation: Gradient.Horizontal
                    GradientStop { position: 0.0; color: "#00fff1c9" }
                    GradientStop { position: 0.5; color: "#fff1c9" }
                    GradientStop { position: 1.0; color: "#00fff1c9" }
                }
            }

            // Centered Sunbird logo, name, tagline, and open-source footer
            Item {
                anchors.horizontalCenter: parent.horizontalCenter
                y: 162
                width: 1200; height: 640

                // Sunbird bird disc logo (assets/logo/sunbird-mono-512.png styled like SunbirdLogo.qml)
                Item {
                    anchors.horizontalCenter: parent.horizontalCenter
                    y: 16 * (1 - endScene.logoP) + 4 * Math.sin(win.t * 1.4)
                    width: 244; height: 244
                    opacity: endScene.logoP
                    scale: 0.92 + 0.08 * endScene.logoP

                    RadialGlow {
                        anchors.centerIn: parent
                        width: 440; height: 440
                        innerColor: "#62f2b866"
                        midColor: "#3a91cef5"
                        midStop: 0.38
                    }

                    // Deep glowing backing disc so the transparent sunbird cutout glows warmly
                    Rectangle {
                        anchors.centerIn: parent
                        width: 198; height: 198; radius: 99
                        gradient: Gradient {
                            GradientStop { position: 0.0; color: "#1c316e" }
                            GradientStop { position: 1.0; color: "#0c132f" }
                        }
                    }

                    // Pure crisp white Sunbird disc with transparent Palestinian sunbird cutout
                    Image {
                        source: win.imgLogoMono
                        anchors.centerIn: parent
                        width: 204; height: 204
                        sourceSize.width: 512; sourceSize.height: 512
                        smooth: true
                        mipmap: true
                    }
                }

                // "Sunbird"
                Text {
                    anchors.horizontalCenter: parent.horizontalCenter
                    y: 274 + 16 * (1 - endScene.titleP)
                    opacity: endScene.titleP
                    text: "Sunbird"
                    color: win.colText
                    font.family: win.fontName
                    font.pixelSize: 74
                    font.weight: Font.Medium
                    font.letterSpacing: 1.5
                }

                // "Simple. Free. Yours."
                Text {
                    anchors.horizontalCenter: parent.horizontalCenter
                    y: 376 + 14 * (1 - endScene.tagP)
                    opacity: endScene.tagP
                    text: "Simple. Free. Yours."
                    color: win.colBlue
                    font.family: win.fontName
                    font.pixelSize: 32
                    font.weight: Font.Light
                    font.letterSpacing: 1.2
                }

                // "Free and open source · github.com/kopfror/Sunbird-dot"
                Rectangle {
                    anchors.horizontalCenter: parent.horizontalCenter
                    y: 454 + 12 * (1 - endScene.footP)
                    width: footerRow.implicitWidth + 62
                    height: 56; radius: 28
                    opacity: endScene.footP
                    color: "#bb0c132f"
                    border.width: 1.5
                    border.color: "#66f2b866"

                    Row {
                        id: footerRow
                        anchors.centerIn: parent
                        spacing: 14

                        Text {
                            text: "Free and open source"
                            color: win.colMuted
                            font.family: win.fontName
                            font.pixelSize: 21
                            font.weight: Font.Normal
                        }
                        Text {
                            text: "·"
                            color: win.colAmber
                            font.family: win.fontName
                            font.pixelSize: 22
                            font.weight: Font.Bold
                        }
                        Text {
                            text: "github.com/kopfror/Sunbird-dot"
                            color: win.colAmberSoft
                            font.family: win.fontName
                            font.pixelSize: 21
                            font.weight: Font.Medium
                            font.letterSpacing: 0.3
                        }
                    }
                }
            }

            // Final graceful fade to deep night matching the 3s audio fade-out
            Rectangle {
                anchors.fill: parent
                color: "#03050e"
                opacity: win.easeInCubic(win.span(59.05, 60.0))
            }
        }
    }
}
