import QtQuick
import QtQuick.Window
import QtQuick.Shapes

// Sunbird Release Trailer — Neon Edition (60.0 s, 1920x1080, 30 fps, 1800 frames)
// Real Sunbird screenshots, real live wallpaper video frames, real installer captures only.
// Palette: Navy #0C132F, Blue #91cef5, Amber #f2b866, Text #eef1ff, Font: Rubik.
//
// Usage:
//   QT_QPA_PLATFORM=offscreen QT_SCALE_FACTOR=1 qml6 promo/trailer-neon.qml -- OUT_DIR LIVE_DIR [START] [END]
//   QT_QPA_PLATFORM=offscreen QT_SCALE_FACTOR=1 qml6 promo/trailer-neon.qml -- OUT_DIR LIVE_DIR @45,135,240
Window {
    id: win
    width: 1920
    height: 1080
    visible: true
    color: "#070b1e"

    // ---- CLI arguments ------------------------------------------------------
    readonly property var cliArgs: {
        const a = Qt.application.arguments;
        const sep = a.indexOf("--");
        return sep >= 0 ? a.slice(sep + 1) : [];
    }
    readonly property string outDir: cliArgs.length > 0 ? cliArgs[0] : "/tmp/sunbird-neon-frames"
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

    readonly property color colNavyDeep: "#070b1e"
    readonly property color colNavy: "#0C132F"
    readonly property color colNavyCard: "#101a40"
    readonly property color colBlue: "#91cef5"
    readonly property color colAmber: "#f2b866"
    readonly property color colText: "#eef1ff"
    readonly property color colMuted: "#b6c5ea"

    // ---- Real Sunbird Assets ONLY -------------------------------------------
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

    // ---- Math & Easing Helpers ----------------------------------------------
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
    function easeOutExpo(v) { const x = clamp01(v); return x >= 1 ? 1 : 1 - Math.pow(2, -10 * x); }
    function windowFade(s, e, fi, fo) {
        const a = easeOutCubic(span(s, s + fi));
        const b = 1 - easeInCubic(span(e - fo, e));
        return clamp01(Math.min(a, b));
    }
    function pad4(n) {
        return String(Math.max(0, Math.floor(n))).padStart(4, "0");
    }

    // Beat pulse @ 120 BPM (0.5 s per beat, subtle breathing for glows)
    readonly property real beatPhase: (t % 0.5) / 0.5
    readonly property real beatPulse: Math.exp(-5.0 * beatPhase)

    // ---- Reusable Soft Radial Glow (pure Canvas2D, headless-safe) -----------
    component AuraGlow: Canvas {
        property color innerColor: "#4091cef5"
        property color midColor: "#1491cef5"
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

    // ---- Reusable Subtle Dot Grid Backdrop (architectural texture) ----------
    component DotGrid: Canvas {
        property real spacing: 48
        property color dotColor: "#1891cef5"
        renderTarget: Canvas.Image
        onPaint: {
            const c = getContext("2d");
            c.clearRect(0, 0, width, height);
            c.fillStyle = dotColor;
            for (let gx = spacing / 2; gx < width; gx += spacing) {
                for (let gy = spacing / 2; gy < height; gy += spacing) {
                    // Fade gently near center so footage stays crisp
                    const dx = (gx - width / 2) / (width / 2);
                    const dy = (gy - height / 2) / (height / 2);
                    const dist = Math.sqrt(dx * dx + dy * dy);
                    if (dist < 0.35) continue;
                    c.globalAlpha = Math.min(1.0, (dist - 0.35) * 1.15);
                    c.beginPath();
                    c.arc(gx, gy, 1.35, 0, Math.PI * 2);
                    c.fill();
                }
            }
        }
        Component.onCompleted: requestPaint()
    }

    // ---- Reusable Cinema Top Header (for wide showcase scenes) --------------
    component CinemaHeader: Item {
        property string tagText: ""
        property string titleText: ""
        property color accent: win.colBlue
        property real startSec: 0
        property real endSec: 6

        readonly property real tagIn: win.easeOutQuint(win.span(startSec + 0.05, startSec + 0.65))
        readonly property real titleIn: win.easeOutQuint(win.span(startSec + 0.14, startSec + 0.80))
        readonly property real fadeOut: 1 - win.easeInCubic(win.span(endSec - 0.40, endSec))

        x: 0; y: 36; width: 1920; height: 120

        // Pill-dot category tag
        Row {
            anchors.horizontalCenter: parent.horizontalCenter
            y: 4 + 10 * (1 - parent.tagIn)
            spacing: 12
            opacity: parent.tagIn * parent.fadeOut

            Rectangle {
                anchors.verticalCenter: parent.verticalCenter
                width: 9; height: 9; radius: 4.5
                color: accent
            }
            Text {
                text: tagText
                color: accent
                font.family: win.fontName
                font.pixelSize: 22
                font.weight: Font.Bold
                font.letterSpacing: 4.5
            }
            Rectangle {
                anchors.verticalCenter: parent.verticalCenter
                width: 9; height: 9; radius: 4.5
                color: accent
            }
        }

        // Bold phone-readable single-line headline
        Text {
            anchors.horizontalCenter: parent.horizontalCenter
            y: 42 + 16 * (1 - parent.titleIn)
            opacity: parent.titleIn * parent.fadeOut
            text: titleText
            color: win.colText
            font.family: win.fontName
            font.pixelSize: 58
            font.weight: Font.Medium
            font.letterSpacing: -0.6
        }
    }

    // ---- Reusable Tactile Keycap Pill Row (phone-readable 26px) -------------
    component KeycapCombo: Row {
        id: kc
        property string keyA: "Super"
        property string keyB: "Space"
        property color accent: win.colBlue
        property real pulse: 0.0
        spacing: 14

        // Key A
        Rectangle {
            width: Math.max(126, txtA.implicitWidth + 46)
            height: 58; radius: 14
            color: "#dd0f1a40"
            border.width: 1.8
            border.color: Qt.rgba(kc.accent.r, kc.accent.g, kc.accent.b, 0.48 + 0.48 * kc.pulse)
            scale: 1.0 - 0.028 * kc.pulse

            Rectangle {
                anchors.left: parent.left; anchors.right: parent.right; anchors.bottom: parent.bottom
                anchors.margins: 2; height: 6; radius: 4
                color: "#44000000"
            }
            Text {
                id: txtA
                anchors.centerIn: parent
                anchors.verticalCenterOffset: -2
                text: kc.keyA
                color: win.colText
                font.family: win.fontName
                font.pixelSize: 26
                font.weight: Font.Medium
                font.letterSpacing: 0.4
            }
        }

        Text {
            anchors.verticalCenter: parent.verticalCenter
            text: "+"
            color: win.colAmber
            font.family: win.fontName
            font.pixelSize: 30
            font.weight: Font.Bold
        }

        // Key B
        Rectangle {
            width: Math.max(76, txtB.implicitWidth + 48)
            height: 58; radius: 14
            color: "#dd0f1a40"
            border.width: 1.8
            border.color: Qt.rgba(kc.accent.r, kc.accent.g, kc.accent.b, 0.48 + 0.48 * kc.pulse)
            scale: 1.0 - 0.028 * kc.pulse

            Rectangle {
                anchors.left: parent.left; anchors.right: parent.right; anchors.bottom: parent.bottom
                anchors.margins: 2; height: 6; radius: 4
                color: "#44000000"
            }
            Text {
                id: txtB
                anchors.centerIn: parent
                anchors.verticalCenterOffset: -2
                text: kc.keyB
                color: win.colText
                font.family: win.fontName
                font.pixelSize: 26
                font.weight: Font.Medium
                font.letterSpacing: 0.5
            }
        }
    }

    // ---- Reusable Luminous Showcase Frame (pure QtQuick + Canvas2D) ---------
    // Correctly preserves exact aspect ratio for both 16:9 screenshots and
    // vertical installer captures with smooth zoom + focus pan + optional wipe.
    component NeonFrame: Item {
        id: nf
        property url imageSource: ""
        property real sourceAspect: 16.0 / 9.0
        property real zoomScale: 1.0
        property real focusX: 0.5
        property real focusY: 0.5
        property real cornerRadius: 22
        property real bezelPad: 8
        property color bezelColor: "#091029"
        property color rimColor: "#7291cef5"
        property bool fitMode: false
        property bool cacheImage: true

        // Optional left-to-right wipe image
        property url wipeSource: ""
        property real wipeProgress: 0.0
        property color wipeGlowColor: win.colAmber

        readonly property real innerW: Math.max(1, nf.width - nf.bezelPad * 2)
        readonly property real innerH: Math.max(1, nf.height - nf.bezelPad * 2)
        readonly property real innerR: Math.max(6, nf.cornerRadius - nf.bezelPad)

        // Multi-layer soft elevation shadow
        Rectangle {
            x: -22; y: 16; width: nf.width + 44; height: nf.height + 40
            radius: nf.cornerRadius + 22
            color: "#22020512"
        }
        Rectangle {
            x: -10; y: 12; width: nf.width + 20; height: nf.height + 22
            radius: nf.cornerRadius + 10
            color: "#44020512"
        }

        // Outer dark-navy bezel shell
        Rectangle {
            anchors.fill: parent
            radius: nf.cornerRadius
            color: nf.bezelColor
        }

        // Clipped screenshot viewport
        Item {
            id: vp
            x: nf.bezelPad; y: nf.bezelPad
            width: nf.innerW; height: nf.innerH
            clip: true

            // Exact cover geometry preserving original aspect ratio
            readonly property real baseW: nf.fitMode ? nf.innerW : Math.max(nf.innerW, nf.innerH * nf.sourceAspect)
            readonly property real baseH: nf.fitMode ? nf.innerH : (baseW / nf.sourceAspect)
            readonly property real dispW: baseW * nf.zoomScale
            readonly property real dispH: baseH * nf.zoomScale
            readonly property real imgX: nf.fitMode ? 0 : Math.max(nf.innerW - dispW, Math.min(0, nf.innerW * 0.5 - nf.focusX * dispW))
            readonly property real imgY: nf.fitMode ? 0 : Math.max(nf.innerH - dispH, Math.min(0, nf.innerH * 0.5 - nf.focusY * dispH))

            Rectangle { anchors.fill: parent; color: "#080d22" }

            Image {
                x: vp.imgX; y: vp.imgY
                width: vp.dispW; height: vp.dispH
                source: nf.imageSource
                fillMode: nf.fitMode ? Image.PreserveAspectFit : Image.Stretch
                smooth: true
                mipmap: true
                asynchronous: false
                cache: nf.cacheImage
            }

            // Optional left-to-right wipe overlay
            Item {
                visible: nf.wipeSource !== "" && nf.wipeProgress > 0.001
                x: 0; y: 0
                width: nf.innerW * win.clamp01(nf.wipeProgress)
                height: nf.innerH
                clip: true

                Image {
                    x: vp.imgX; y: vp.imgY
                    width: vp.dispW; height: vp.dispH
                    source: nf.wipeSource
                    fillMode: nf.fitMode ? Image.PreserveAspectFit : Image.Stretch
                    smooth: true
                    mipmap: true
                    asynchronous: false
                    cache: nf.cacheImage
                }
            }

            // Luminous amber/white frontier beam during wipe
            Item {
                readonly property real wp: win.clamp01(nf.wipeProgress)
                visible: nf.wipeSource !== "" && wp > 0.005 && wp < 0.995
                x: nf.innerW * wp - 36
                y: 0
                width: 72
                height: nf.innerH
                opacity: Math.sin(Math.PI * wp)

                Rectangle {
                    anchors.fill: parent
                    gradient: Gradient {
                        orientation: Gradient.Horizontal
                        GradientStop { position: 0.0; color: "#00000000" }
                        GradientStop { position: 0.42; color: Qt.rgba(nf.wipeGlowColor.r, nf.wipeGlowColor.g, nf.wipeGlowColor.b, 0.45) }
                        GradientStop { position: 0.50; color: "#ffffffff" }
                        GradientStop { position: 0.58; color: Qt.rgba(nf.wipeGlowColor.r, nf.wipeGlowColor.g, nf.wipeGlowColor.b, 0.45) }
                        GradientStop { position: 1.0; color: "#00000000" }
                    }
                }
            }

            // Antialiased inner rounded corner fillets
            Canvas {
                anchors.fill: parent
                renderTarget: Canvas.Image
                onPaint: {
                    const c = getContext("2d");
                    const w = width, h = height, r = nf.innerR;
                    c.clearRect(0, 0, w, h);
                    c.fillStyle = nf.bezelColor;
                    c.beginPath(); c.moveTo(0, 0); c.lineTo(r, 0); c.arcTo(0, 0, 0, r, r); c.closePath(); c.fill();
                    c.beginPath(); c.moveTo(w, 0); c.lineTo(w - r, 0); c.arcTo(w, 0, w, r, r); c.closePath(); c.fill();
                    c.beginPath(); c.moveTo(w, h); c.lineTo(w - r, h); c.arcTo(w, h, w, h - r, r); c.closePath(); c.fill();
                    c.beginPath(); c.moveTo(0, h); c.lineTo(r, h); c.arcTo(0, h, 0, h - r, r); c.closePath(); c.fill();
                }
                Component.onCompleted: requestPaint()
            }
        }

        // Inner hairline rim
        Rectangle {
            x: nf.bezelPad; y: nf.bezelPad
            width: nf.innerW; height: nf.innerH
            radius: nf.innerR
            color: "transparent"
            border.width: 1
            border.color: "#26ffffff"
        }

        // Outer luminous rim
        Rectangle {
            anchors.fill: parent
            radius: nf.cornerRadius
            color: "transparent"
            border.width: 1.8
            border.color: nf.rimColor
        }

        // Top specular highlight sheen
        Rectangle {
            anchors.top: parent.top
            anchors.topMargin: 1
            anchors.horizontalCenter: parent.horizontalCenter
            width: parent.width * 0.62
            height: 2
            opacity: 0.72
            gradient: Gradient {
                orientation: Gradient.Horizontal
                GradientStop { position: 0.0; color: "#00ffffff" }
                GradientStop { position: 0.5; color: "#ddffffff" }
                GradientStop { position: 1.0; color: "#00ffffff" }
            }
        }
    }

    // ---- Frame Capture Loop -------------------------------------------------
    Timer {
        interval: 220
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

        // ---- Persistent Architectural Navy Backdrop -------------------------
        Rectangle {
            anchors.fill: parent
            gradient: Gradient {
                GradientStop { position: 0.0; color: "#070b1e" }
                GradientStop { position: 0.48; color: "#0C132F" }
                GradientStop { position: 1.0; color: "#121d46" }
            }
        }

        // Warm amber mood blooms during Intro reveal, Adaptive Colour, Settings, Grove, End Card
        readonly property real warmMood: Math.max(
            win.windowFade(2.9, 6.2, 0.7, 0.8) * 0.55,
            win.windowFade(23.0, 35.8, 1.0, 1.0) * 0.78,
            win.windowFade(42.5, 46.2, 0.9, 0.9) * 0.85,
            win.easeOutCubic(win.span(53.8, 56.0))
        )

        // Subtle sweeping aurora glows in Sunbird's sky-blue & dawn-amber
        AuraGlow {
            x: -240 + 180 * Math.sin(win.t * 0.16)
            y: -260 + 90 * Math.cos(win.t * 0.13)
            width: 1380; height: 920
            opacity: (0.48 - 0.14 * stage.warmMood) + 0.04 * win.beatPulse
            innerColor: "#3891cef5"
            midColor: "#1291cef5"
            midStop: 0.42
        }
        AuraGlow {
            x: 880 - 150 * Math.sin(win.t * 0.14)
            y: 340 + 80 * Math.cos(win.t * 0.11)
            width: 1300; height: 880
            opacity: 0.22 + 0.44 * stage.warmMood
            innerColor: "#42f2b866"
            midColor: "#16f2b866"
            midStop: 0.40
        }
        AuraGlow {
            x: 340 + 110 * Math.cos(win.t * 0.12)
            y: 440 - 60 * Math.sin(win.t * 0.15)
            width: 1180; height: 780
            opacity: 0.28 * (1 - 0.35 * stage.warmMood)
            innerColor: "#2e91cef5"
            midColor: "#0e91cef5"
            midStop: 0.45
        }

        // Subtle architectural dot grid around outer margins
        DotGrid {
            anchors.fill: parent
            opacity: 0.55
            spacing: 52
            dotColor: stage.warmMood > 0.5 ? "#1ef2b866" : "#1c91cef5"
        }

        // Subtle large orbital ring accent drifting slowly in background
        Shape {
            anchors.fill: parent
            preferredRendererType: Shape.CurveRenderer
            opacity: 0.16
            ShapePath {
                strokeColor: stage.warmMood > 0.5 ? "#f2b866" : "#91cef5"
                strokeWidth: 1.5
                fillColor: "transparent"
                PathAngleArc {
                    centerX: 960 + 140 * Math.sin(win.t * 0.08)
                    centerY: 540 + 60 * Math.cos(win.t * 0.09)
                    radiusX: 780
                    radiusY: 780
                    startAngle: 0
                    sweepAngle: 360
                }
            }
        }

        // =====================================================================
        // SCENE 01: KINETIC OPENER (0.0 – 6.0 s)
        // Beat A (0.0–3.0 s): "Arch Linux + Hyprland." / "Ready from day one."
        // Beat B (3.0–6.0 s): Bird emblem + "Sunbird" / "Inspired by the Palestinian sunbird."
        // =====================================================================
        Item {
            id: scene01
            anchors.fill: parent
            visible: win.t < 6.4

            // Beat A: 0.25 – 3.05 s
            Item {
                anchors.fill: parent
                readonly property real pIn: win.easeOutQuint(win.span(0.25, 1.15))
                readonly property real pSub: win.easeOutQuint(win.span(0.55, 1.45))
                readonly property real pOut: 1 - win.easeInCubic(win.span(2.45, 3.05))
                opacity: pIn * pOut

                Column {
                    anchors.centerIn: parent
                    spacing: 22

                    Text {
                        anchors.horizontalCenter: parent.horizontalCenter
                        y: 24 * (1 - parent.parent.pIn)
                        text: "Arch Linux + Hyprland."
                        color: win.colText
                        font.family: win.fontName
                        font.pixelSize: 72
                        font.weight: Font.Medium
                        font.letterSpacing: -0.8
                    }

                    // Thin luminous accent bar between lines
                    Rectangle {
                        anchors.horizontalCenter: parent.horizontalCenter
                        width: 140 * parent.parent.pSub
                        height: 3; radius: 1.5
                        gradient: Gradient {
                            orientation: Gradient.Horizontal
                            GradientStop { position: 0.0; color: "#0091cef5" }
                            GradientStop { position: 0.5; color: "#ff91cef5" }
                            GradientStop { position: 1.0; color: "#0091cef5" }
                        }
                    }

                    Text {
                        anchors.horizontalCenter: parent.horizontalCenter
                        opacity: parent.parent.pSub
                        text: "Ready from day one."
                        color: win.colBlue
                        font.family: win.fontName
                        font.pixelSize: 40
                        font.weight: Font.Light
                        font.letterSpacing: 0.4
                    }
                }
            }

            // Beat B: 3.00 – 6.00 s — Sunbird Emblem + Title + Origin
            Item {
                anchors.fill: parent
                readonly property real logoIn: win.easeOutQuint(win.span(3.00, 3.95))
                readonly property real titleIn: win.easeOutQuint(win.span(3.25, 4.15))
                readonly property real subIn: win.easeOutQuint(win.span(3.55, 4.45))
                readonly property real pOut: 1 - win.easeInCubic(win.span(5.45, 6.05))
                opacity: pOut

                // Warm radial bloom behind logo
                AuraGlow {
                    anchors.centerIn: parent
                    anchors.verticalCenterOffset: -40
                    width: 820; height: 520
                    opacity: 0.72 * parent.logoIn
                    innerColor: "#54f2b866"
                    midColor: "#2691cef5"
                    midStop: 0.42
                }

                // Sunbird bird disc
                Item {
                    anchors.horizontalCenter: parent.horizontalCenter
                    y: 230 + 28 * (1 - parent.logoIn)
                    width: 224; height: 224
                    opacity: parent.logoIn
                    scale: 0.88 + 0.12 * parent.logoIn

                    Rectangle {
                        anchors.centerIn: parent
                        width: 212; height: 212; radius: 106
                        color: "#0C132F"
                        border.width: 2
                        border.color: "#88f2b866"
                    }
                    Image {
                        source: win.imgLogoMono
                        anchors.centerIn: parent
                        width: 196; height: 196
                        sourceSize.width: 512; sourceSize.height: 512
                        smooth: true
                        mipmap: true
                    }
                }

                // "Sunbird"
                Text {
                    anchors.horizontalCenter: parent.horizontalCenter
                    y: 486 + 22 * (1 - parent.titleIn)
                    opacity: parent.titleIn
                    text: "Sunbird"
                    color: win.colText
                    font.family: win.fontName
                    font.pixelSize: 92
                    font.weight: Font.DemiBold
                    font.letterSpacing: 1.0
                }

                // "Inspired by the Palestinian sunbird."
                Text {
                    anchors.horizontalCenter: parent.horizontalCenter
                    y: 612 + 18 * (1 - parent.subIn)
                    opacity: parent.subIn
                    text: "Inspired by the Palestinian sunbird."
                    color: win.colAmber
                    font.family: win.fontName
                    font.pixelSize: 36
                    font.weight: Font.Normal
                    font.letterSpacing: 0.3
                }
            }

            // Smooth initial fade-in from deep night
            Rectangle {
                anchors.fill: parent
                color: "#040714"
                opacity: 1 - win.easeOutCubic(win.span(0.0, 0.55))
            }
        }

        // =====================================================================
        // SCENE 02: DESKTOP REVEAL (6.0 – 10.0 s)
        // Cinema Wide Header + Crisp Full-Desktop Frame with gentle push-in
        // =====================================================================
        Item {
            id: scene02
            anchors.fill: parent
            visible: win.t >= 5.7 && win.t <= 10.4
            readonly property real alpha: win.windowFade(6.0, 10.0, 0.50, 0.45)
            readonly property real enterP: win.easeOutQuint(win.span(6.0, 7.0))
            readonly property real pushP: win.easeInOutCubic(win.span(6.0, 10.0))

            CinemaHeader {
                tagText: "DESKTOP"
                titleText: "Calm, uncluttered, and ready."
                accent: win.colBlue
                startSec: 6.0; endSec: 10.0
            }

            NeonFrame {
                x: (1920 - width) / 2
                y: 186 + 38 * (1 - scene02.enterP)
                width: 1408; height: 792
                opacity: scene02.alpha
                scale: (0.95 + 0.05 * scene02.enterP) * (1.00 + 0.03 * scene02.pushP)
                imageSource: win.imgDesktopNight
                zoomScale: 1.00
                rimColor: "#6691cef5"
            }
        }

        // =====================================================================
        // SCENE 03: LAUNCHER (10.0 – 16.0 s)
        // Split Asymmetric: Left Editorial Copy + Super+Space | Right Focused Frame
        // =====================================================================
        Item {
            id: scene03
            anchors.fill: parent
            visible: win.t >= 9.7 && win.t <= 16.4
            readonly property real alpha: win.windowFade(10.0, 16.0, 0.50, 0.45)
            readonly property real textIn: win.easeOutQuint(win.span(10.05, 11.0))
            readonly property real frameIn: win.easeOutQuint(win.span(10.15, 11.2))
            readonly property real zoomP: win.easeInOutCubic(win.span(10.8, 15.2))
            readonly property real keyPulse: Math.sin(Math.PI * win.clamp01((win.t - 11.0) / 0.75))

            // Left Copy Column (x: 112..722)
            Item {
                x: 112 - 34 * (1 - scene03.textIn)
                y: 318
                width: 610; height: 444
                opacity: scene03.alpha * scene03.textIn

                Column {
                    anchors.fill: parent
                    spacing: 24

                    Row {
                        spacing: 12
                        Rectangle {
                            anchors.verticalCenter: parent.verticalCenter
                            width: 34; height: 3; radius: 1.5
                            color: win.colBlue
                        }
                        Text {
                            text: "LAUNCHER"
                            color: win.colBlue
                            font.family: win.fontName
                            font.pixelSize: 22
                            font.weight: Font.Bold
                            font.letterSpacing: 4.5
                        }
                    }

                    Column {
                        spacing: 8
                        Text {
                            text: "Open anything"
                            color: win.colText
                            font.family: win.fontName
                            font.pixelSize: 64
                            font.weight: Font.Medium
                            font.letterSpacing: -0.8
                        }
                        Text {
                            text: "in a keystroke."
                            color: win.colBlue
                            font.family: win.fontName
                            font.pixelSize: 64
                            font.weight: Font.Medium
                            font.letterSpacing: -0.8
                        }
                    }

                    Item { width: 1; height: 14 }

                    KeycapCombo {
                        keyA: "Super"
                        keyB: "Space"
                        accent: win.colBlue
                        pulse: scene03.keyPulse
                    }
                }
            }

            // Right Focused Launcher Frame (x: 800..1808, y: 130..950)
            NeonFrame {
                x: 800 + 48 * (1 - scene03.frameIn)
                y: 130
                width: 1008; height: 820
                opacity: scene03.alpha * scene03.frameIn
                imageSource: win.imgLauncher
                sourceAspect: 16.0 / 9.0
                zoomScale: 1.18 + 0.14 * scene03.zoomP
                focusX: 0.50
                focusY: 0.50
                rimColor: "#7491cef5"
            }
        }

        // =====================================================================
        // SCENE 04: DASHBOARD (16.0 – 22.0 s)
        // Split Flipped: Left Focused Dashboard Frame | Right Editorial Copy + Super+D
        // =====================================================================
        Item {
            id: scene04
            anchors.fill: parent
            visible: win.t >= 15.7 && win.t <= 22.4
            readonly property real alpha: win.windowFade(16.0, 22.0, 0.50, 0.45)
            readonly property real frameIn: win.easeOutQuint(win.span(16.05, 17.1))
            readonly property real textIn: win.easeOutQuint(win.span(16.15, 17.1))
            readonly property real zoomP: win.easeInOutCubic(win.span(16.8, 21.2))
            readonly property real keyPulse: Math.sin(Math.PI * win.clamp01((win.t - 17.0) / 0.75))

            // Left Focused Dashboard Frame (x: 104..1164, y: 164..916)
            NeonFrame {
                x: 104 - 48 * (1 - scene04.frameIn)
                y: 164
                width: 1060; height: 752
                opacity: scene04.alpha * scene04.frameIn
                imageSource: win.imgDashboard
                sourceAspect: 16.0 / 9.0
                zoomScale: 1.18 + 0.22 * scene04.zoomP
                focusX: 0.50
                focusY: 0.27
                rimColor: "#7491cef5"
            }

            // Right Copy Column (x: 1244..1816)
            Item {
                x: 1244 + 34 * (1 - scene04.textIn)
                y: 318
                width: 572; height: 444
                opacity: scene04.alpha * scene04.textIn

                Column {
                    anchors.fill: parent
                    spacing: 24

                    Row {
                        spacing: 12
                        Rectangle {
                            anchors.verticalCenter: parent.verticalCenter
                            width: 34; height: 3; radius: 1.5
                            color: win.colBlue
                        }
                        Text {
                            text: "DASHBOARD"
                            color: win.colBlue
                            font.family: win.fontName
                            font.pixelSize: 22
                            font.weight: Font.Bold
                            font.letterSpacing: 4.5
                        }
                    }

                    Column {
                        spacing: 8
                        Text {
                            text: "Time, weather,"
                            color: win.colText
                            font.family: win.fontName
                            font.pixelSize: 64
                            font.weight: Font.Medium
                            font.letterSpacing: -0.8
                        }
                        Text {
                            text: "and media."
                            color: win.colBlue
                            font.family: win.fontName
                            font.pixelSize: 64
                            font.weight: Font.Medium
                            font.letterSpacing: -0.8
                        }
                    }

                    Item { width: 1; height: 14 }

                    KeycapCombo {
                        keyA: "Super"
                        keyB: "D"
                        accent: win.colBlue
                        pulse: scene04.keyPulse
                    }
                }
            }
        }

        // =====================================================================
        // SCENE 05: ADAPTIVE COLOUR (22.0 – 30.0 s)
        // Beat A (22–26 s): desktop-night -> desktop-keffiyeh luminous wipe
        // Beat B (26–30 s): settings -> settings-keffiyeh luminous wipe
        // =====================================================================
        Item {
            id: scene05
            anchors.fill: parent
            visible: win.t >= 21.7 && win.t <= 30.4
            readonly property real alpha: win.windowFade(22.0, 30.0, 0.50, 0.45)
            readonly property real enterP: win.easeOutQuint(win.span(22.0, 22.95))
            readonly property real beatBAlpha: win.easeInOutCubic(win.span(25.7, 26.35))
            readonly property real wipeDesktop: win.easeInOutCubic(win.span(22.9, 24.9))
            readonly property real wipeSettings: win.easeInOutCubic(win.span(26.7, 28.7))
            readonly property real zoomSettings: win.easeInOutCubic(win.span(26.2, 29.6))

            CinemaHeader {
                tagText: "ADAPTIVE COLOUR"
                titleText: "Colours follow your wallpaper."
                accent: win.colAmber
                startSec: 22.0; endSec: 30.0
            }

            // Beat A: Full Desktop Night -> Keffiyeh wipe (y: 180..918)
            NeonFrame {
                x: (1920 - width) / 2
                y: 180 + 32 * (1 - scene05.enterP)
                width: 1312; height: 738
                visible: scene05.beatBAlpha < 0.999
                opacity: scene05.alpha * (1 - scene05.beatBAlpha)
                scale: 0.96 + 0.04 * scene05.enterP
                imageSource: win.imgDesktopNight
                wipeSource: win.imgDesktopKeff
                wipeProgress: scene05.wipeDesktop
                wipeGlowColor: win.colAmber
                rimColor: scene05.wipeDesktop > 0.45 ? "#88f2b866" : "#6691cef5"
            }

            // Beat B: Settings Night -> Settings Keffiyeh smooth crossfade (y: 180..918)
            // Uses clean opacity crossfade instead of mid-window wipe so text inside Settings never splits.
            Item {
                x: (1920 - 1312) / 2
                y: 180
                width: 1312; height: 738
                visible: scene05.beatBAlpha > 0.001
                opacity: scene05.alpha * scene05.beatBAlpha

                NeonFrame {
                    anchors.fill: parent
                    imageSource: win.imgSettings
                    zoomScale: 1.00 + 0.12 * scene05.zoomSettings
                    focusX: 0.53
                    focusY: 0.54
                    rimColor: "#6691cef5"
                    opacity: 1 - scene05.wipeSettings
                }
                NeonFrame {
                    anchors.fill: parent
                    imageSource: win.imgSettingsKeff
                    zoomScale: 1.00 + 0.12 * scene05.zoomSettings
                    focusX: 0.51
                    focusY: 0.54
                    rimColor: "#88f2b866"
                    opacity: scene05.wipeSettings
                }
            }

            // Clean bottom status pill (y: 954..1012, 36px clear of frame)
            Rectangle {
                anchors.horizontalCenter: parent.horizontalCenter
                y: 954
                width: colourPillTxt.implicitWidth + 60
                height: 54; radius: 27
                opacity: scene05.alpha
                color: "#cc0d1638"
                border.width: 1.5
                border.color: scene05.wipeDesktop > 0.45 ? "#88f2b866" : "#6691cef5"

                Text {
                    id: colourPillTxt
                    anchors.centerIn: parent
                    text: scene05.beatBAlpha < 0.5
                          ? (scene05.wipeDesktop < 0.4 ? "Night" : "Night   →   Keffiyeh")
                          : "Settings adapt right along with it."
                    color: win.colText
                    font.family: win.fontName
                    font.pixelSize: 24
                    font.weight: Font.Medium
                    font.letterSpacing: 0.3
                }
            }
        }

        // =====================================================================
        // SCENE 06: SETTINGS & SIX BAR STYLES (30.0 – 36.0 s)
        // Split: Left Copy + Super+I | Right Focused Settings Frame
        // =====================================================================
        Item {
            id: scene06
            anchors.fill: parent
            visible: win.t >= 29.7 && win.t <= 36.4
            readonly property real alpha: win.windowFade(30.0, 36.0, 0.50, 0.45)
            readonly property real textIn: win.easeOutQuint(win.span(30.05, 31.0))
            readonly property real frameIn: win.easeOutQuint(win.span(30.15, 31.2))
            readonly property real panP: win.easeInOutCubic(win.span(30.8, 35.2))
            readonly property real keyPulse: Math.sin(Math.PI * win.clamp01((win.t - 31.0) / 0.75))

            // Left Copy Column (x: 112..710)
            Item {
                x: 112 - 34 * (1 - scene06.textIn)
                y: 318
                width: 598; height: 444
                opacity: scene06.alpha * scene06.textIn

                Column {
                    anchors.fill: parent
                    spacing: 24

                    Row {
                        spacing: 12
                        Rectangle {
                            anchors.verticalCenter: parent.verticalCenter
                            width: 34; height: 3; radius: 1.5
                            color: win.colAmber
                        }
                        Text {
                            text: "SETTINGS"
                            color: win.colAmber
                            font.family: win.fontName
                            font.pixelSize: 22
                            font.weight: Font.Bold
                            font.letterSpacing: 4.5
                        }
                    }

                    Column {
                        spacing: 8
                        Text {
                            text: "Six bar styles."
                            color: win.colText
                            font.family: win.fontName
                            font.pixelSize: 64
                            font.weight: Font.Medium
                            font.letterSpacing: -0.8
                        }
                        Text {
                            text: "One settings app."
                            color: win.colAmber
                            font.family: win.fontName
                            font.pixelSize: 64
                            font.weight: Font.Medium
                            font.letterSpacing: -0.8
                        }
                    }

                    Item { width: 1; height: 14 }

                    KeycapCombo {
                        keyA: "Super"
                        keyB: "I"
                        accent: win.colAmber
                        pulse: scene06.keyPulse
                    }
                }
            }

            // Right Focused Settings Frame (x: 756..1816, y: 184..896)
            NeonFrame {
                x: 756 + 48 * (1 - scene06.frameIn)
                y: 184
                width: 1060; height: 712
                opacity: scene06.alpha * scene06.frameIn
                imageSource: win.imgSettings
                sourceAspect: 16.0 / 9.0
                zoomScale: 1.02 + 0.12 * scene06.panP
                focusX: 0.53
                focusY: 0.54
                rimColor: "#80f2b866"
            }
        }

        // =====================================================================
        // SCENE 07: WORKSPACES OVERVIEW (36.0 – 40.0 s)
        // Cinema Wide Header + Crisp Overview Frame
        // =====================================================================
        Item {
            id: scene07
            anchors.fill: parent
            visible: win.t >= 35.7 && win.t <= 40.4
            readonly property real alpha: win.windowFade(36.0, 40.0, 0.50, 0.45)
            readonly property real enterP: win.easeOutQuint(win.span(36.0, 37.0))
            readonly property real pushP: win.easeInOutCubic(win.span(36.2, 39.7))

            CinemaHeader {
                tagText: "WORKSPACES"
                titleText: "See every workspace at once."
                accent: win.colBlue
                startSec: 36.0; endSec: 40.0
            }

            NeonFrame {
                x: (1920 - width) / 2
                y: 186 + 34 * (1 - scene07.enterP)
                width: 1408; height: 792
                opacity: scene07.alpha
                scale: 0.96 + 0.04 * scene07.enterP
                imageSource: win.imgOverview
                zoomScale: 1.00 + 0.24 * scene07.pushP
                focusX: 0.50
                focusY: 0.50
                rimColor: "#6e91cef5"
            }
        }

        // =====================================================================
        // SCENE 08: WALLPAPER PICKER & LIVE WALLPAPERS (40.0 – 48.0 s)
        // Beat A (40.0–42.8 s): sunbird-night.mp4 LIVE
        // Beat B (42.8–45.5 s): sunbird-grove.mp4 LIVE
        // Beat C (45.5–48.0 s): Keffiyeh + Glow side-by-side duo
        // Bottom Bar: Super + W  |  Active Wallpaper Pill
        // =====================================================================
        Item {
            id: scene08
            anchors.fill: parent
            visible: win.t >= 39.7 && win.t <= 48.4
            readonly property real alpha: win.windowFade(40.0, 48.0, 0.50, 0.45)
            readonly property real enterP: win.easeOutQuint(win.span(40.0, 40.9))

            // Crossfade weights across Beat A (Night Live) -> Beat B (Grove Live) -> Beat C (Keffiyeh + Glow Duo)
            readonly property real toB: win.easeInOutCubic(win.span(42.55, 43.05))
            readonly property real toC: win.easeInOutCubic(win.span(45.25, 45.75))
            readonly property real wA: 1 - toB
            readonly property real wB: toB * (1 - toC)
            readonly property real wC: toC

            readonly property int nightIdx: Math.max(0, Math.min(239, Math.floor((win.t - 39.8) * 30)))
            readonly property int groveIdx: Math.max(0, Math.min(239, Math.floor((win.t - 42.4) * 30)))
            readonly property bool useLive: win.liveDir !== "" && win.t >= 39.7 && win.t <= 46.0

            readonly property url liveNightSrc: useLive
                ? ("file://" + win.liveDir + "/night/" + win.pad4(nightIdx) + ".jpg")
                : win.imgWallNight
            readonly property url liveGroveSrc: useLive
                ? ("file://" + win.liveDir + "/grove/" + win.pad4(groveIdx) + ".jpg")
                : win.imgWallGrove

            readonly property real keyPulse: Math.sin(Math.PI * win.clamp01((win.t - 40.7) / 0.75))

            CinemaHeader {
                tagText: "WALLPAPER PICKER"
                titleText: "Live wallpapers, built in."
                accent: win.colAmber
                startSec: 40.0; endSec: 48.0
            }

            // Beat A: Live Night Wallpaper (1312x738, y: 180..918)
            NeonFrame {
                x: (1920 - width) / 2
                y: 180 + 30 * (1 - scene08.enterP)
                width: 1312; height: 738
                visible: scene08.wA > 0.002
                opacity: scene08.alpha * scene08.wA
                scale: (0.96 + 0.04 * scene08.enterP) * (1.00 + 0.025 * win.span(40.0, 43.0))
                imageSource: scene08.liveNightSrc
                cacheImage: false
                rimColor: "#7891cef5"
            }

            // Beat B: Live Grove Wallpaper (1312x738, y: 180..918)
            NeonFrame {
                x: (1920 - width) / 2
                y: 180
                width: 1312; height: 738
                visible: scene08.wB > 0.002
                opacity: scene08.alpha * scene08.wB
                scale: 1.00 + 0.025 * win.span(42.8, 45.7)
                imageSource: scene08.liveGroveSrc
                cacheImage: false
                rimColor: "#88f2b866"
            }

            // Beat C: Keffiyeh & Glow side-by-side duo (strictly inside safe margins, zero overlap)
            Item {
                anchors.fill: parent
                visible: scene08.wC > 0.002
                opacity: scene08.alpha * scene08.wC

                // Left card: Keffiyeh (x: 120..936, y: 268..727)
                Column {
                    x: 120 - 24 * (1 - scene08.wC)
                    y: 268
                    spacing: 22

                    NeonFrame {
                        width: 816; height: 459
                        imageSource: win.imgWallKeff
                        rimColor: "#88f2b866"
                    }
                    Text {
                        anchors.horizontalCenter: parent.horizontalCenter
                        text: "Keffiyeh"
                        color: win.colText
                        font.family: win.fontName
                        font.pixelSize: 28
                        font.weight: Font.Medium
                    }
                }

                // Right card: Glow (x: 984..1800, y: 268..727)
                Column {
                    x: 984 + 24 * (1 - scene08.wC)
                    y: 268
                    spacing: 22

                    NeonFrame {
                        width: 816; height: 459
                        imageSource: win.imgWallGlow
                        rimColor: "#7891cef5"
                    }
                    Text {
                        anchors.horizontalCenter: parent.horizontalCenter
                        text: "Glow"
                        color: win.colText
                        font.family: win.fontName
                        font.pixelSize: 28
                        font.weight: Font.Medium
                    }
                }
            }

            // Bottom Control Row: Super + W  |  Active Wallpaper Indicator (y: 952..1010)
            Row {
                anchors.horizontalCenter: parent.horizontalCenter
                y: 952
                spacing: 30
                opacity: scene08.alpha

                KeycapCombo {
                    anchors.verticalCenter: parent.verticalCenter
                    keyA: "Super"
                    keyB: "W"
                    accent: win.colAmber
                    pulse: scene08.keyPulse
                }

                // Active wallpaper pill
                Rectangle {
                    anchors.verticalCenter: parent.verticalCenter
                    width: wallPillRow.implicitWidth + 48
                    height: 58; radius: 29
                    color: "#cc0d1638"
                    border.width: 1.5
                    border.color: scene08.toC < 0.5 ? "#88f2b866" : "#6691cef5"

                    Row {
                        id: wallPillRow
                        anchors.centerIn: parent
                        spacing: 12

                        Rectangle {
                            anchors.verticalCenter: parent.verticalCenter
                            width: 11; height: 11; radius: 5.5
                            color: scene08.toC < 0.5 ? win.colAmber : win.colBlue
                        }
                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            text: scene08.toB < 0.5 ? "Night  ·  Live"
                                : scene08.toC < 0.5 ? "Grove  ·  Live"
                                : "Keffiyeh  &  Glow"
                            color: win.colText
                            font.family: win.fontName
                            font.pixelSize: 25
                            font.weight: Font.Medium
                        }
                    }
                }
            }
        }

        // =====================================================================
        // SCENE 09: OWN INSTALLER (48.0 – 54.0 s)
        // Split: Left Copy + 3-Step Tracker | Right Tall Real Installer (740x815)
        // Welcome (48–50 s) -> Disks (50–52 s) -> Drivers (52–54 s)
        // =====================================================================
        Item {
            id: scene09
            anchors.fill: parent
            visible: win.t >= 47.7 && win.t <= 54.4
            readonly property real alpha: win.windowFade(48.0, 54.0, 0.50, 0.45)
            readonly property real textIn: win.easeOutQuint(win.span(48.05, 49.0))
            readonly property real frameIn: win.easeOutQuint(win.span(48.10, 49.1))

            // Smooth index 0 -> 1 -> 2 right on bars 25 & 26 (50.0 s & 52.0 s)
            readonly property real stepPos: {
                const s1 = win.easeInOutCubic(win.span(49.75, 50.25));
                const s2 = win.easeInOutCubic(win.span(51.75, 52.25));
                return s1 + s2;
            }

            readonly property var stepsData: [
                { num: "01", label: "Welcome", src: win.imgInstWelcome },
                { num: "02", label: "Disks",   src: win.imgInstDisks },
                { num: "03", label: "Drivers", src: win.imgInstDrivers }
            ]

            // Left Copy & Live Step Tracker (x: 128..868)
            Item {
                x: 128 - 34 * (1 - scene09.textIn)
                y: 230
                width: 740; height: 620
                opacity: scene09.alpha * scene09.textIn

                Column {
                    anchors.fill: parent
                    spacing: 24

                    Row {
                        spacing: 12
                        Rectangle {
                            anchors.verticalCenter: parent.verticalCenter
                            width: 34; height: 3; radius: 1.5
                            color: win.colBlue
                        }
                        Text {
                            text: "OWN INSTALLER"
                            color: win.colBlue
                            font.family: win.fontName
                            font.pixelSize: 22
                            font.weight: Font.Bold
                            font.letterSpacing: 4.5
                        }
                    }

                    Column {
                        spacing: 8
                        Text {
                            text: "Install Sunbird"
                            color: win.colText
                            font.family: win.fontName
                            font.pixelSize: 64
                            font.weight: Font.Medium
                            font.letterSpacing: -0.8
                        }
                        Text {
                            text: "in clear steps."
                            color: win.colBlue
                            font.family: win.fontName
                            font.pixelSize: 64
                            font.weight: Font.Medium
                            font.letterSpacing: -0.8
                        }
                    }

                    Item { width: 1; height: 16 }

                    // Clean 3-step vertical list synced to the real screens
                    Column {
                        spacing: 16

                        Repeater {
                            model: scene09.stepsData.length
                            Rectangle {
                                required property int index
                                readonly property var item: scene09.stepsData[index]
                                readonly property real activeW: win.clamp01(1 - Math.abs(index - scene09.stepPos))

                                width: 340
                                height: 62
                                radius: 16
                                color: Qt.rgba(0.08, 0.13, 0.30, 0.35 + 0.55 * activeW)
                                border.width: 1.5
                                border.color: activeW > 0.5
                                    ? Qt.rgba(0.57, 0.81, 0.96, 0.85)
                                    : Qt.rgba(0.57, 0.81, 0.96, 0.16)

                                Row {
                                    anchors.verticalCenter: parent.verticalCenter
                                    x: 24
                                    spacing: 18

                                    Text {
                                        anchors.verticalCenter: parent.verticalCenter
                                        text: item.num
                                        color: activeW > 0.5 ? win.colAmber : win.colMuted
                                        opacity: 0.5 + 0.5 * activeW
                                        font.family: win.fontName
                                        font.pixelSize: 24
                                        font.weight: Font.Bold
                                    }
                                    Text {
                                        anchors.verticalCenter: parent.verticalCenter
                                        text: item.label
                                        color: activeW > 0.5 ? win.colText : win.colMuted
                                        opacity: 0.55 + 0.45 * activeW
                                        font.family: win.fontName
                                        font.pixelSize: 28
                                        font.weight: activeW > 0.5 ? Font.Medium : Font.Normal
                                    }
                                }
                            }
                        }
                    }
                }
            }

            // Right Tall Real Installer Screens (740x815 matches 885x975 exact aspect)
            Item {
                x: 1016 + 44 * (1 - scene09.frameIn)
                y: 132
                width: 740; height: 815
                opacity: scene09.alpha * scene09.frameIn

                Repeater {
                    model: scene09.stepsData.length
                    NeonFrame {
                        required property int index
                        readonly property real dist: index - scene09.stepPos
                        readonly property real focusW: win.clamp01(1 - Math.abs(dist))

                        anchors.fill: parent
                        y: dist * 34
                        scale: 0.96 + 0.04 * focusW
                        opacity: focusW * focusW
                        visible: focusW > 0.01
                        imageSource: scene09.stepsData[index].src
                        fitMode: true
                        cornerRadius: 20
                        bezelPad: 7
                        rimColor: "#8091cef5"
                    }
                }
            }
        }

        // =====================================================================
        // SCENE 10: GRAND FINALE END CARD (54.0 – 60.0 s)
        // Dawn horizon arc, Sunbird bird logo, "Sunbird", "Calm. Fast. Free.",
        // "Free and open source", "github.com/kopfror/Sunbird-dot"
        // =====================================================================
        Item {
            id: scene10
            anchors.fill: parent
            visible: win.t >= 53.7
            readonly property real dawnP: win.easeOutQuint(win.span(54.0, 55.8))
            readonly property real logoP: win.easeOutQuint(win.span(54.1, 55.1))
            readonly property real titleP: win.easeOutQuint(win.span(54.45, 55.4))
            readonly property real tagP: win.easeOutQuint(win.span(54.85, 55.75))
            readonly property real urlP: win.easeOutQuint(win.span(55.25, 56.15))

            opacity: win.easeOutCubic(win.span(53.8, 54.45))

            // Dawn horizon arc at the bottom
            Repeater {
                model: [
                    { g: 46, c: "#2091cef5" },
                    { g: 18, c: "#4491cef5" },
                    { g: 4,  c: "#88f2b866" },
                    { g: 0,  c: "#ff060a1b" }
                ]
                Shape {
                    required property var modelData
                    anchors.fill: parent
                    preferredRendererType: Shape.CurveRenderer
                    opacity: scene10.dawnP
                    ShapePath {
                        strokeWidth: -1
                        fillColor: modelData.c
                        PathAngleArc {
                            centerX: 960
                            centerY: 910 + 2700
                            radiusX: 2700 + modelData.g
                            radiusY: 2700 + modelData.g
                            startAngle: 0
                            sweepAngle: 360
                        }
                    }
                }
            }

            // Warm sunrise glow along the arc crest
            AuraGlow {
                x: 960 - 820
                y: 910 - 290
                width: 1640; height: 580
                opacity: 0.25 + 0.72 * scene10.dawnP
                innerColor: "#a0f2b866"
                midColor: "#3091cef5"
                midStop: 0.34
            }

            // Centered End Card Stack (strictly above horizon y: 120..820)
            Item {
                anchors.horizontalCenter: parent.horizontalCenter
                y: 128
                width: 1200; height: 700

                // Sunbird Bird Logo Disc
                Item {
                    anchors.horizontalCenter: parent.horizontalCenter
                    y: 18 * (1 - scene10.logoP)
                    width: 244; height: 244
                    opacity: scene10.logoP
                    scale: 0.90 + 0.10 * scene10.logoP

                    AuraGlow {
                        anchors.centerIn: parent
                        width: 440; height: 440
                        innerColor: "#66f2b866"
                        midColor: "#3291cef5"
                        midStop: 0.40
                    }

                    Rectangle {
                        anchors.centerIn: parent
                        width: 214; height: 214; radius: 107
                        color: "#0C132F"
                        border.width: 2.2
                        border.color: "#99f2b866"
                    }

                    Image {
                        source: win.imgLogoMono
                        anchors.centerIn: parent
                        width: 200; height: 200
                        sourceSize.width: 512; sourceSize.height: 512
                        smooth: true
                        mipmap: true
                    }
                }

                // "Sunbird"
                Text {
                    anchors.horizontalCenter: parent.horizontalCenter
                    y: 266 + 18 * (1 - scene10.titleP)
                    opacity: scene10.titleP
                    text: "Sunbird"
                    color: win.colText
                    font.family: win.fontName
                    font.pixelSize: 88
                    font.weight: Font.DemiBold
                    font.letterSpacing: 1.2
                }

                // Short tagline: "Calm. Fast. Free."
                Text {
                    anchors.horizontalCenter: parent.horizontalCenter
                    y: 382 + 16 * (1 - scene10.tagP)
                    opacity: scene10.tagP
                    text: "Calm. Fast. Free."
                    color: win.colBlue
                    font.family: win.fontName
                    font.pixelSize: 38
                    font.weight: Font.Normal
                    font.letterSpacing: 1.0
                }

                // "Free and open source"
                Text {
                    anchors.horizontalCenter: parent.horizontalCenter
                    y: 452 + 12 * (1 - scene10.urlP)
                    opacity: scene10.urlP * 0.90
                    text: "Free and open source"
                    color: win.colText
                    font.family: win.fontName
                    font.pixelSize: 26
                    font.weight: Font.Normal
                    font.letterSpacing: 0.4
                }

                // Prominent GitHub URL pill (28px, easily readable on a phone)
                Rectangle {
                    anchors.horizontalCenter: parent.horizontalCenter
                    y: 506 + 14 * (1 - scene10.urlP)
                    width: urlTxt.implicitWidth + 72
                    height: 64; radius: 32
                    opacity: scene10.urlP
                    color: "#dd0C132F"
                    border.width: 1.8
                    border.color: "#99f2b866"

                    Text {
                        id: urlTxt
                        anchors.centerIn: parent
                        text: "github.com/kopfror/Sunbird-dot"
                        color: win.colAmber
                        font.family: win.fontName
                        font.pixelSize: 28
                        font.weight: Font.Medium
                        font.letterSpacing: 0.3
                    }
                }
            }

            // Final fade to deep navy at 59.0 – 60.0 s
            Rectangle {
                anchors.fill: parent
                color: "#040714"
                opacity: win.easeInCubic(win.span(59.0, 60.0))
            }
        }

        // ---- Subtle bottom progress hairline (6.0 – 54.0 s showcase arc) ----
        Item {
            x: 0; y: 1075; width: 1920; height: 5
            opacity: win.windowFade(6.0, 54.0, 0.6, 0.6) * 0.85

            Rectangle {
                anchors.fill: parent
                color: "#1a91cef5"
            }
            Rectangle {
                x: 0; y: 0
                width: 1920 * win.clamp01((win.t - 6.0) / 48.0)
                height: 5
                gradient: Gradient {
                    orientation: Gradient.Horizontal
                    GradientStop { position: 0.0; color: "#91cef5" }
                    GradientStop { position: 1.0; color: "#f2b866" }
                }
            }
        }
    }
}
