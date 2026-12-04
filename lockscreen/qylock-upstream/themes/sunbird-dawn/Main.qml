import QtQuick
import QtQuick.Window
import QtQuick.Shapes
import Qt5Compat.GraphicalEffects
import SddmComponents 2.0

// Sunbird login / lock theme: a dawn sky over hills, a keffiyeh pattern on
// the ground, an olive branch with a flower, and the Palestinian sunbird
// hovering at it. On login the bird flies away; on a wrong password it
// startles. Original art drawn in QML (the bird is the Sunbird logo).
Rectangle {
    id: root

    readonly property real s: Screen.height / 768
    width: Screen.width
    height: Screen.height
    color: "#0b1026"

    property bool isQuickshell: typeof sddm === "undefined" || sddm.hostName === undefined
    // Login screen with several monitors: the password box goes on the laptop's own
    // panel (eDP/LVDS/DSI) when there is one, else on SDDM's primary screen; the
    // others show only the picture. (The lock screen picks its screen in lock_shell.qml.)
    readonly property bool isMainScreen: {
        if (root.isQuickshell)
            return true;
        const internal = /^(eDP|LVDS|DSI)/i;
        const all = Qt.application.screens || [];
        let hasInternal = false;
        for (let i = 0; i < all.length; i++)
            if (internal.test(all[i].name || ""))
                hasInternal = true;
        if (hasInternal)
            return internal.test(Screen.name || "");
        return typeof primaryScreen === "undefined" ? true : primaryScreen;
    }
    property int sessionIndex: (typeof sessionModel !== "undefined" && sessionModel.lastIndex >= 0) ? sessionModel.lastIndex : 0
    property int userIndex: (typeof userModel !== "undefined" && userModel.lastIndex >= 0) ? userModel.lastIndex : 0

    // 0 = night, 1 = full dawn. Rises when the screen appears.
    property real dawn: 0
    // UI fade-in
    property real ui: 0
    // shared animation clock (seconds)
    property real t: 0

    readonly property color ink: "#f3ead8"
    readonly property color muted: "#c9b8a6"
    readonly property color accent: "#f2a65a"
    readonly property color olive: "#6f7f3a"

    // Blend two colours (strings or colors); Qt.lighter(x, 1) turns a
    // "#rrggbb" string into a real color so .r/.g/.b exist.
    function mix(a, b, k) {
        const c1 = Qt.lighter(a, 1.0), c2 = Qt.lighter(b, 1.0);
        return Qt.rgba(c1.r + (c2.r - c1.r) * k, c1.g + (c2.g - c1.g) * k, c1.b + (c2.b - c1.b) * k, 1);
    }

    MouseArea { anchors.fill: parent; cursorShape: Qt.ArrowCursor; z: -1 }

    FontLoader { id: rubik; source: "font/Rubik.ttf" }   // Rubik (OFL), shipped with the theme
    readonly property string font: rubik.status === FontLoader.Ready ? rubik.name : "Rubik"

    ListView { id: sessionHelper; model: typeof sessionModel !== "undefined" ? sessionModel : null; currentIndex: root.sessionIndex; opacity: 0; width: 1; height: 1; z: -100
        delegate: Item { property string sName: model.name || "" } }
    ListView { id: userHelper; model: typeof userModel !== "undefined" ? userModel : null; currentIndex: root.userIndex; opacity: 0; width: 1; height: 1; z: -100
        delegate: Item { property string uName: model.realName || model.name || ""; property string uLogin: model.name || "" } }

    Timer { interval: 300; running: true; onTriggered: pwd.forceActiveFocus() }
    Component.onCompleted: {
        dawnAnim.start();
        uiAnim.start();
        if (typeof keyboard !== "undefined") keyboard.numLock = true;
    }
    NumberAnimation { id: dawnAnim; target: root; property: "dawn"; from: 0.15; to: 1; duration: 14000; easing.type: Easing.InOutSine }
    NumberAnimation { id: uiAnim; target: root; property: "ui"; from: 0; to: 1; duration: 1800; easing.type: Easing.OutCubic }
    NumberAnimation on t { from: 0; to: 3600; duration: 3600000; loops: Animation.Infinite }

    // ---------------------------------------------------------------- sky
    Rectangle {
        anchors.fill: parent
        gradient: Gradient {
            GradientStop { position: 0.0; color: root.mix("#0b1026", "#2b3a6b", root.dawn) }
            GradientStop { position: 0.45; color: root.mix("#1b1f45", "#8f5a8a", root.dawn) }
            GradientStop { position: 0.72; color: root.mix("#2a2350", "#f08a5d", root.dawn) }
            GradientStop { position: 1.0; color: root.mix("#30264f", "#ffd39a", root.dawn) }
        }
    }

    // Stars fade as the dawn comes.
    Repeater {
        model: 70
        Rectangle {
            required property int index
            readonly property real seed: (index * 73 % 997) / 997
            x: ((index * 137) % 1000) / 1000 * root.width
            y: ((index * 251) % 1000) / 1000 * root.height * 0.5
            width: (1 + (index % 3)) * root.s * 0.8
            height: width
            radius: width / 2
            color: "white"
            opacity: (1 - root.dawn) * (0.35 + 0.45 * Math.abs(Math.sin(root.t * (0.6 + seed) + index)))
        }
    }

    // The sun rising behind the hills.
    Item {
        id: sun
        readonly property real r: 90 * root.s
        width: r * 6
        height: r * 6
        x: root.width * 0.62 - width / 2
        y: root.height * 0.70 - height / 2 - root.dawn * root.height * 0.10
        opacity: 0.35 + 0.65 * root.dawn

        RadialGradient {
            anchors.fill: parent
            gradient: Gradient {
                GradientStop { position: 0.0; color: "#fff3c4" }
                GradientStop { position: 0.10; color: "#ffd27a" }
                GradientStop { position: 0.22; color: "#80ffb36b" }
                GradientStop { position: 0.5; color: "#00ff9f6b" }
            }
        }
    }

    // ------------------------------------------------------------ hills
    Shape {
        anchors.fill: parent
        preferredRendererType: Shape.CurveRenderer
        ShapePath {
            strokeWidth: -1
            fillColor: root.mix("#1d1a3a", "#7a4f6b", root.dawn)
            startX: 0; startY: root.height * 0.70
            PathCubic { x: root.width * 0.45; y: root.height * 0.66; control1X: root.width * 0.15; control1Y: root.height * 0.60; control2X: root.width * 0.30; control2Y: root.height * 0.70 }
            PathCubic { x: root.width; y: root.height * 0.64; control1X: root.width * 0.62; control1Y: root.height * 0.61; control2X: root.width * 0.82; control2Y: root.height * 0.70 }
            PathLine { x: root.width; y: root.height }
            PathLine { x: 0; y: root.height }
        }
        ShapePath {
            strokeWidth: -1
            fillColor: root.mix("#141029", "#4a3149", root.dawn)
            startX: 0; startY: root.height * 0.78
            PathCubic { x: root.width * 0.55; y: root.height * 0.76; control1X: root.width * 0.18; control1Y: root.height * 0.72; control2X: root.width * 0.36; control2Y: root.height * 0.80 }
            PathCubic { x: root.width; y: root.height * 0.74; control1X: root.width * 0.72; control1Y: root.height * 0.72; control2X: root.width * 0.88; control2Y: root.height * 0.78 }
            PathLine { x: root.width; y: root.height }
            PathLine { x: 0; y: root.height }
        }
    }

    // ------------------------------------------- keffiyeh pattern ground
    Canvas {
        id: keffiyeh
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        height: root.height * 0.16
        opacity: 0.07 + 0.05 * root.dawn
        onPaint: {
            const ctx = getContext("2d");
            ctx.reset();
            const w = width, h = height, c = 18 * root.s;
            ctx.strokeStyle = "#f3ead8";
            ctx.lineWidth = 1.2 * root.s;
            // fishnet (the keffiyeh's net)
            for (let x = -h; x < w + h; x += c) {
                ctx.beginPath(); ctx.moveTo(x, h * 0.32); ctx.lineTo(x + h, h); ctx.stroke();
                ctx.beginPath(); ctx.moveTo(x + h, h * 0.32); ctx.lineTo(x, h); ctx.stroke();
            }
            // band of olive leaves
            ctx.fillStyle = "#f3ead8";
            for (let x = 0; x < w; x += 2.2 * c) {
                ctx.save(); ctx.translate(x, h * 0.18); ctx.rotate(0.6);
                ctx.beginPath(); ctx.ellipse(-0.55 * c, -0.2 * c, 1.1 * c, 0.4 * c); ctx.fill(); ctx.restore();
                ctx.save(); ctx.translate(x + 1.1 * c, h * 0.18); ctx.rotate(-0.6);
                ctx.beginPath(); ctx.ellipse(-0.55 * c, -0.2 * c, 1.1 * c, 0.4 * c); ctx.fill(); ctx.restore();
            }
            // bold lines
            ctx.lineWidth = 3 * root.s;
            ctx.beginPath(); ctx.moveTo(0, h * 0.05); ctx.lineTo(w, h * 0.05); ctx.stroke();
            ctx.beginPath(); ctx.moveTo(0, h * 0.30); ctx.lineTo(w, h * 0.30); ctx.stroke();
        }
        Component.onCompleted: requestPaint()
    }

    // ------------------------------------------- floating light motes
    Repeater {
        model: 28
        Rectangle {
            required property int index
            readonly property real sp: 0.02 + (index % 5) * 0.006
            readonly property real f: (root.t * sp + index * 0.37) % 1
            width: (2 + index % 3) * root.s
            height: width
            radius: width / 2
            color: "#fff1c9"
            x: ((index * 211) % 1000) / 1000 * root.width + Math.sin(root.t * 0.4 + index) * 18 * root.s
            y: root.height * (0.85 - f * 0.7)
            opacity: Math.sin(Math.PI * f) * (0.25 + 0.35 * root.dawn)
        }
    }

    // ------------------------------------------------ olive branch
    Item {
        id: branch
        readonly property real bx: root.width * 0.12
        readonly property real by: root.height * 0.30
        x: 0
        y: 0
        width: root.width
        height: root.height
        opacity: 0.35 + 0.65 * root.dawn
        transformOrigin: Item.TopLeft
        rotation: Math.sin(root.t * 0.7) * 0.6

        Shape {
            anchors.fill: parent
            preferredRendererType: Shape.CurveRenderer
            ShapePath {
                strokeColor: root.mix("#2a1d17", "#4b3428", root.dawn)
                strokeWidth: 7 * root.s
                fillColor: "transparent"
                capStyle: ShapePath.RoundCap
                startX: -20 * root.s; startY: root.height * 0.22
                PathCubic { x: root.width * 0.30; y: root.height * 0.34; control1X: root.width * 0.10; control1Y: root.height * 0.20; control2X: root.width * 0.20; control2Y: root.height * 0.36 }
            }
        }

        Repeater {
            model: [
                { x: 0.05, y: 0.215, r: -30 }, { x: 0.08, y: 0.245, r: 35 }, { x: 0.11, y: 0.235, r: -40 },
                { x: 0.14, y: 0.275, r: 30 }, { x: 0.17, y: 0.275, r: -35 }, { x: 0.20, y: 0.31, r: 40 },
                { x: 0.23, y: 0.31, r: -30 }, { x: 0.26, y: 0.34, r: 35 }
            ]
            Rectangle {
                required property var modelData
                required property int index
                x: root.width * modelData.x
                y: root.height * modelData.y
                width: 44 * root.s
                height: 10 * root.s
                radius: height / 2
                color: index % 2 ? root.mix("#36401c", "#7d8f43", root.dawn) : root.mix("#2c3517", "#62733a", root.dawn)
                rotation: modelData.r + Math.sin(root.t * 1.3 + index) * 5
                transformOrigin: Item.Left
            }
        }

        // flower at the tip (sunbirds feed on nectar)
        Item {
            id: flower
            x: root.width * 0.30
            y: root.height * 0.34
            Repeater {
                model: 5
                Rectangle {
                    required property int index
                    width: 18 * root.s
                    height: 10 * root.s
                    radius: height / 2
                    color: root.mix("#7a2638", "#e0475b", root.dawn)
                    x: -2 * root.s
                    y: -5 * root.s
                    transformOrigin: Item.Left
                    rotation: index * 72 + Math.sin(root.t) * 4
                }
            }
            Rectangle { x: -5 * root.s; y: -5 * root.s; width: 10 * root.s; height: 10 * root.s; radius: 5 * root.s; color: "#ffd166" }
        }
    }

    // ------------------------------------------------ the sunbird
    Item {
        id: bird
        readonly property int size: 96 * root.s
        // 0 hovering, 1 flying away
        property real away: 0
        property real startle: 0
        // 1 = facing the flower (left), -1 = turned round to fly off (right)
        property real facing: 1
        readonly property real flap: Math.abs(Math.sin(root.t * 22))

        width: size
        height: size
        x: root.width * 0.315 + Math.sin(root.t * 1.1) * 8 * root.s + away * root.width * 0.8 + Math.sin(root.t * 40) * startle * 8 * root.s
        y: root.height * 0.27 + Math.sin(root.t * 2.3) * 6 * root.s - away * root.height * 0.5 - startle * 30 * root.s
        rotation: 6 + Math.sin(root.t * 2.3) * 4 - away * 25
        opacity: (0.4 + 0.6 * root.dawn) * (1 - away * 0.7)

        transform: Scale {
            origin.x: bird.size / 2
            origin.y: bird.size / 2
            yScale: 0.8 + 0.2 * bird.flap
            xScale: bird.facing
        }

        Image {
            id: birdImg
            anchors.fill: parent
            source: "assets/bird.png"   // faces left, towards the flower
            sourceSize.width: bird.size * 2
            sourceSize.height: bird.size * 2
            smooth: true
            visible: false
        }
        ColorOverlay {
            anchors.fill: birdImg
            source: birdImg
            // a sunbird's iridescent blue-violet, warming with the light
            color: root.mix("#2a3f9a", "#3b5bdb", root.dawn)
        }
        // a soft light around it so it reads against the sky
        Rectangle {
            anchors.centerIn: parent
            width: parent.width * 1.4
            height: width
            radius: width / 2
            z: -1
            color: "transparent"
            RadialGradient {
                anchors.fill: parent
                gradient: Gradient {
                    GradientStop { position: 0.0; color: "#55fff1c9" }
                    GradientStop { position: 0.5; color: "#00fff1c9" }
                }
            }
        }
    }

    SequentialAnimation {
        id: flyAway
        // turn round first, then fly off forwards (up and to the right)
        NumberAnimation { target: bird; property: "facing"; from: 1; to: -1; duration: 280; easing.type: Easing.InOutSine }
        NumberAnimation { target: bird; property: "away"; from: 0; to: 1; duration: 900; easing.type: Easing.InCubic }
        ScriptAction { script: root.reallyLogin() }
        PauseAnimation { duration: 2500 }
        // (lock screen: if still here) come back and face the flower again
        NumberAnimation { target: bird; property: "away"; to: 0; duration: 1200; easing.type: Easing.OutCubic }
        NumberAnimation { target: bird; property: "facing"; to: 1; duration: 280; easing.type: Easing.InOutSine }
    }
    SequentialAnimation {
        id: startleAnim
        NumberAnimation { target: bird; property: "startle"; from: 0; to: 1; duration: 140 }
        NumberAnimation { target: bird; property: "startle"; to: 0; duration: 900; easing.type: Easing.OutElastic }
    }

    // ------------------------------------------------------- login card
    Item {
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.bottom: parent.bottom
        anchors.bottomMargin: root.height * 0.15
        width: 360 * root.s
        height: card.height
        visible: root.isMainScreen
        opacity: root.ui
        transform: Translate { y: (1 - root.ui) * 30 * root.s }

        Column {
            id: card
            width: parent.width
            spacing: 10 * root.s

            Text {
                id: clock
                anchors.horizontalCenter: parent.horizontalCenter
                text: Qt.formatTime(new Date(), "hh:mm")
                color: root.ink
                font.family: root.font
                font.pixelSize: 72 * root.s
                font.weight: Font.Light
                Timer { interval: 1000; running: true; repeat: true; onTriggered: clock.text = Qt.formatTime(new Date(), "hh:mm") }
            }
            Text {
                anchors.horizontalCenter: parent.horizontalCenter
                text: Qt.formatDate(new Date(), "dddd, d MMMM")
                color: root.muted
                font.family: root.font
                font.pixelSize: 15 * root.s
                font.letterSpacing: 2 * root.s
            }
            Item { width: 1; height: 14 * root.s }
            Text {
                anchors.horizontalCenter: parent.horizontalCenter
                text: (userHelper.currentItem && userHelper.currentItem.uName) ? userHelper.currentItem.uName : ((typeof userModel !== "undefined" && userModel.lastUser) || "User")
                color: root.ink
                font.family: root.font
                font.pixelSize: 17 * root.s
                font.weight: Font.Medium
                MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                    onClicked: if (typeof userModel !== "undefined" && userModel.rowCount() > 0) root.userIndex = (root.userIndex + 1) % userModel.rowCount() }
            }

            // password capsule (glass)
            Rectangle {
                id: field
                width: parent.width
                height: 46 * root.s
                radius: height / 2
                color: Qt.rgba(1, 1, 1, 0.10)
                border.width: 1 * root.s
                border.color: pwd.activeFocus ? Qt.rgba(0.95, 0.65, 0.35, 0.9) : Qt.rgba(1, 1, 1, 0.25)
                Behavior on border.color { ColorAnimation { duration: 250 } }
                property real shake: 0
                transform: Translate { x: Math.sin(field.shake * Math.PI * 6) * 10 * root.s * field.shake }

                TextInput {
                    id: pwd
                    anchors.fill: parent
                    anchors.leftMargin: 22 * root.s
                    anchors.rightMargin: 52 * root.s
                    verticalAlignment: TextInput.AlignVCenter
                    color: root.ink
                    font.family: root.font
                    font.pixelSize: 16 * root.s
                    font.letterSpacing: 3 * root.s
                    echoMode: TextInput.Password
                    passwordCharacter: "•"
                    focus: root.isMainScreen
                    clip: true
                    selectionColor: root.accent
                    onTextEdited: err.text = ""
                    Keys.onReturnPressed: root.doLogin()
                    Keys.onEnterPressed: root.doLogin()
                }
                Text {
                    anchors.left: parent.left
                    anchors.leftMargin: 22 * root.s
                    anchors.verticalCenter: parent.verticalCenter
                    text: "Password"
                    color: root.muted
                    font.family: root.font
                    font.pixelSize: 15 * root.s
                    opacity: pwd.text.length === 0 ? 0.7 : 0
                    Behavior on opacity { NumberAnimation { duration: 200 } }
                }
                Rectangle {
                    anchors.right: parent.right
                    anchors.rightMargin: 6 * root.s
                    anchors.verticalCenter: parent.verticalCenter
                    width: 34 * root.s
                    height: width
                    radius: width / 2
                    color: go.containsMouse ? root.accent : Qt.rgba(0.95, 0.65, 0.35, 0.75)
                    Text { anchors.centerIn: parent; text: "→"; color: "#2a1606"; font.pixelSize: 18 * root.s; font.bold: true }
                    MouseArea { id: go; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: root.doLogin() }
                }
                MouseArea { anchors.fill: parent; z: -1; onClicked: pwd.forceActiveFocus() }
            }
            Text {
                id: err
                anchors.horizontalCenter: parent.horizontalCenter
                height: 16 * root.s
                text: ""
                color: "#ff9b8a"
                font.family: root.font
                font.pixelSize: 13 * root.s
            }
        }
    }

    NumberAnimation { id: shakeAnim; target: field; property: "shake"; from: 1; to: 0; duration: 500; easing.type: Easing.OutQuad }

    // ---------------------------------------------- session + power
    Text {
        anchors.top: parent.top
        anchors.left: parent.left
        anchors.margins: 32 * root.s
        visible: !root.isQuickshell && root.isMainScreen
        opacity: root.ui * (sm.containsMouse ? 1 : 0.6)
        text: sessionHelper.currentItem && sessionHelper.currentItem.sName ? sessionHelper.currentItem.sName : "Session"
        color: root.ink
        font.family: root.font
        font.pixelSize: 13 * root.s
        MouseArea { id: sm; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
            onClicked: if (typeof sessionModel !== "undefined" && sessionModel.rowCount() > 0) root.sessionIndex = (root.sessionIndex + 1) % sessionModel.rowCount() }
    }
    Row {
        anchors.top: parent.top
        anchors.right: parent.right
        anchors.margins: 32 * root.s
        spacing: 22 * root.s
        visible: root.isMainScreen
        opacity: root.ui
        Repeater {
            model: [{ l: "Restart", a: 0 }, { l: "Shut down", a: 1 }]
            Text {
                required property var modelData
                text: modelData.l
                color: root.ink
                opacity: pm.containsMouse ? 1 : 0.6
                font.family: root.font
                font.pixelSize: 13 * root.s
                MouseArea { id: pm; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                    onClicked: modelData.a === 0 ? sddm.reboot() : sddm.powerOff() }
            }
        }
    }

    // ------------------------------------------------------------ logic
    Connections {
        target: typeof sddm !== "undefined" ? sddm : null
        function onLoginFailed() {
            err.text = "Wrong password - try again";
            pwd.text = "";
            pwd.forceActiveFocus();
            flyAway.stop();
            bird.away = 0;
            bird.facing = 1;
            shakeAnim.restart();
            startleAnim.restart();
        }
    }

    property string pendingPassword: ""
    function doLogin() {
        if (flyAway.running) return;
        pendingPassword = pwd.text;
        flyAway.restart();
    }
    function reallyLogin() {
        const u = (userHelper.currentItem && userHelper.currentItem.uLogin) ? userHelper.currentItem.uLogin
                : (typeof userModel !== "undefined" ? userModel.lastUser : "");
        if (typeof sddm !== "undefined")
            sddm.login(u, pendingPassword, root.sessionIndex);
    }
}
