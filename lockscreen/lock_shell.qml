// lock_shell.qml - Sunbird in-session Wayland lock screen (ported from qylock/Ryoku)
//
// Entry point for the lock screen launched by scripts/lock.sh.
// Creates a secure Wayland session lock (via WlSessionLock) and loads
// the selected qylock theme (default: sunbird-dawn).

import QtQuick
import Quickshell
import Quickshell.Wayland
import QtMultimedia
import Quickshell.Io
import "./shim"

ShellRoot {
    id: shellRoot

    // ── theme configuration ────────────────────────────────────────────────
    // QS_THEME and QS_THEME_PATH are set by lock.sh, which reads
    // ~/.config/qylock/theme and resolves the theme directory. Default: "sunbird-dawn".
    property string activeTheme: Quickshell.env("QS_THEME") || "sunbird-dawn"
    property string themePath: Quickshell.env("QS_THEME_PATH") || (Quickshell.shellDir + "/themes/" + activeTheme)

    // Test/preview mode: if QS_TESTING=1, loads in a window without locking session
    property bool isTesting: Quickshell.env("QS_TESTING") === "1"

    // Primary screen configuration:
    // Configured via lock.sh --primary <out> or SUNBIRD_LOCK_PRIMARY env, default "eDP-1".
    property string configuredPrimary: Quickshell.env("SUNBIRD_LOCK_PRIMARY") || "eDP-1"

    readonly property string primaryScreenName: {
        const screens = Quickshell.screens;
        if (!screens || screens.length === 0)
            return configuredPrimary;
        for (let i = 0; i < screens.length; i++) {
            if (screens[i] && screens[i].name === configuredPrimary)
                return configuredPrimary;
        }
        return (screens[0] && screens[0].name) ? screens[0].name : configuredPrimary;
    }

    property var primaryThemeItem: null
    property var primaryTextInput: null
    property var primaryLockSurface: null
    property var bufferedKeys: []

    function bufferKey(event) {
        if (!event) return;
        try {
            if (!shellRoot.primaryTextInput && shellRoot.primaryThemeItem) {
                shellRoot.primaryTextInput = shellRoot.findTextInput(shellRoot.primaryThemeItem);
            }
            if (shellRoot.primaryTextInput) {
                shellRoot.handleSecondaryKey(event);
                return;
            }
            if (event.key !== undefined) {
                shellRoot.bufferedKeys.push({
                    key: event.key,
                    text: event.text || ""
                });
            }
            if (typeof event.accepted !== "undefined") {
                event.accepted = true;
            }
        } catch (e) {
            console.warn("Exception in bufferKey:", e);
        }
    }

    function flushBufferedKeys() {
        try {
            if (!primaryTextInput && primaryThemeItem) {
                primaryTextInput = findTextInput(primaryThemeItem);
            }
            if (primaryTextInput && bufferedKeys && bufferedKeys.length > 0) {
                const keys = bufferedKeys.slice();
                bufferedKeys = [];
                for (let i = 0; i < keys.length; i++) {
                    try {
                        handleSecondaryKey(keys[i]);
                    } catch (e) {
                        console.warn("Exception replaying buffered key:", e);
                    }
                }
            }
        } catch (e) {
            console.warn("Exception in flushBufferedKeys:", e);
        }
    }

    function findTextInput(item) {
        if (!item) return null;
        try {
            if (item.echoMode !== undefined && item.text !== undefined && typeof item.forceActiveFocus === "function") {
                return item;
            }
            if (item.children) {
                for (let i = 0; i < item.children.length; i++) {
                    const found = findTextInput(item.children[i]);
                    if (found) return found;
                }
            }
        } catch (e) {
            console.warn("Exception in findTextInput:", e);
        }
        return null;
    }

    function focusPrimaryInput() {
        Qt.callLater(function() {
            try {
                if (!shellRoot.primaryTextInput && shellRoot.primaryThemeItem) {
                    shellRoot.primaryTextInput = shellRoot.findTextInput(shellRoot.primaryThemeItem);
                }
                const input = shellRoot.primaryTextInput;
                if (input) {
                    try {
                        if (input.wasClicked !== undefined)
                            input.wasClicked = true;
                        if (typeof input.forceActiveFocus === "function")
                            input.forceActiveFocus(Qt.OtherFocusReason);
                    } catch (e) {
                        // Stale/deleted item, re-probe
                        shellRoot.primaryTextInput = null;
                    }
                }
            } catch (e) {
                console.warn("Exception in focusPrimaryInput:", e);
            }
        });
    }

    function handleSecondaryKey(event) {
        if (!event) return;
        try {
            if (!shellRoot.primaryTextInput && shellRoot.primaryThemeItem) {
                shellRoot.primaryTextInput = shellRoot.findTextInput(shellRoot.primaryThemeItem);
            }
            const input = shellRoot.primaryTextInput;
            if (!input) {
                shellRoot.focusPrimaryInput();
                return;
            }

            shellRoot.focusPrimaryInput();

            if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
                if (typeof event.accepted !== "undefined") event.accepted = true;
                if (shellRoot.primaryThemeItem && typeof shellRoot.primaryThemeItem.doLogin === "function") {
                    try { shellRoot.primaryThemeItem.doLogin(); } catch (e) { console.warn("doLogin error:", e); }
                } else if (shellRoot.primaryThemeItem && typeof shellRoot.primaryThemeItem.startLoginSequence === "function") {
                    try { shellRoot.primaryThemeItem.startLoginSequence(); } catch (e) { console.warn("startLoginSequence error:", e); }
                } else if (typeof input.accepted === "function") {
                    try { input.accepted(); } catch (e) { console.warn("accepted error:", e); }
                } else {
                    const uname = (shellRoot.userModel && shellRoot.userModel.lastUser) ? shellRoot.userModel.lastUser : "";
                    const pwd = (input.text !== undefined && input.text !== null) ? String(input.text) : "";
                    shellRoot.sddm.login(uname, pwd, 0);
                }
                return;
            }

            if (event.key === Qt.Key_Backspace) {
                if (typeof event.accepted !== "undefined") event.accepted = true;
                const cur = (input.text !== undefined && input.text !== null) ? String(input.text) : "";
                if (cur.length > 0) {
                    input.text = cur.slice(0, -1);
                    try { input.cursorPosition = input.text.length; } catch (e) {}
                    try {
                        if (typeof input.textEdited === "function")
                            input.textEdited();
                    } catch (e) {}
                }
                return;
            }

            if (event.key === Qt.Key_Escape) {
                if (typeof event.accepted !== "undefined") event.accepted = true;
                input.text = "";
                try { input.cursorPosition = 0; } catch (e) {}
                try {
                    if (typeof input.textEdited === "function")
                        input.textEdited();
                } catch (e) {}
                return;
            }

            if (event.text && event.text.length > 0 && event.text >= " ") {
                if (typeof event.accepted !== "undefined") event.accepted = true;
                const cur = (input.text !== undefined && input.text !== null) ? String(input.text) : "";
                input.text = cur + event.text;
                try { input.cursorPosition = input.text.length; } catch (e) {}
                try {
                    if (input.wasClicked !== undefined)
                        input.wasClicked = true;
                } catch (e) {}
                try {
                    if (typeof input.textEdited === "function")
                        input.textEdited();
                } catch (e) {}
                return;
            }
        } catch (e) {
            console.warn("Exception in handleSecondaryKey:", e);
        }
    }

    // Time configuration integration with Sunbird
    property bool is24h: true
    property var clockLocale: Qt.locale()

    FileView {
        id: sunbirdConfigFile
        path: (Quickshell.env("XDG_CONFIG_HOME") || ((Quickshell.env("HOME") || "") + "/.config")) + "/sunbird/config.json"
        blockLoading: false
        printErrors: false
        onLoaded: {
            try {
                const c = JSON.parse(sunbirdConfigFile.text() || "{}");
                if (c && c.general && c.general.clock24h !== undefined)
                    shellRoot.is24h = Boolean(c.general.clock24h);
            } catch (e) {}
        }
    }

    // ── shim interface ──────────────────────────────────────────────────────
    // Expose the SddmShim's properties to the theme via the sddm namespace.
    // Themes bind to sddm.login(), sddm.loginSucceeded, sddm.loginFailed,
    // sddm.hostName, sddm.fingerprintHint, etc.
    readonly property var sddm: sddmShim.sddm
    readonly property var config: {
        const merged = {}
        const themeConfig = sddmShim.config || {}
        for (const key in themeConfig)
            merged[key] = themeConfig[key]
        merged.clock24h = shellRoot.is24h ? "true" : "false"
        return merged
    }
    readonly property var userModel: sddmShim.userModel
    readonly property var sessionModel: sddmShim.sessionModel
    readonly property var keyboard: sddmShim.keyboard
    property bool authenticated: false
    property bool sessionLocked: true
    property bool lockSecure: false
    property bool proofPublished: false
    property bool surfaceAnnounced: false
    property string proofPendingAction: ""
    property bool unlockCancelled: false
    property bool relockPending: false
    readonly property string proofToken: Quickshell.env("QYLOCK_PROOF_TOKEN") || ""
    readonly property string sessionId: Quickshell.env("XDG_SESSION_ID") || "1"

    function startProofOperation() {
        if (shellRoot.isTesting) return;
        if (proofProcess.running || unlockProcess.running || relockProcess.running ||
                proofPendingAction === "")
            return
        proofProcess.action = proofPendingAction
        proofPendingAction = ""
        proofProcess.command = [
            Quickshell.shellDir + "/proof.sh",
            proofProcess.action,
            proofToken,
            sessionId
        ]
        proofProcess.running = true
    }

    function requestProof(action) {
        if (shellRoot.isTesting) return;
        proofPendingAction = action
        startProofOperation()
    }

    function armAuthenticationIfSafe() {
        if (!lockSecure || !proofPublished || relockPending ||
                relockProcess.running || !sddmShim.loginSessionActive)
            return
        sddmShim.armWhenReady = true
        if (!surfaceAnnounced) {
            surfaceAnnounced = true
            sddmShim.sddm.surfaceRevealed()
        }
    }

    // a surface created after the reveal (an output that came back) would stay hidden
    function revealLateSurface() {
        if (surfaceAnnounced && lockSecure)
            sddmShim.sddm.surfaceRevealed()
    }

    function recoverUnlock(showFailure) {
        quitTimer.stop()
        authenticated = false
        sddmShim.armWhenReady = false
        sddmShim.resetAuth()
        if (showFailure)
            sddmShim.sddm.loginFailed()
        proofPublished = false
        relockPending = lockSecure
        requestProof(lockSecure ? "publish" : "clear")
    }

    SddmShim {
        id: sddmShim
        themePath: shellRoot.themePath
    }

    // Publish and clear are serialized. Authentication is armed only after the
    // current generation has reached disk, so an older publish can never land
    // after an authenticated clear.
    Process {
        id: proofProcess
        property string action: ""
        onExited: (code) => {
            let completedAction = proofProcess.action
            proofProcess.action = ""
            if (code !== 0) {
                shellRoot.proofPublished = false
                shellRoot.proofPendingAction = shellRoot.lockSecure ? "publish" : "clear"
                proofRetry.restart()
                return
            }
            shellRoot.proofPublished = completedAction === "publish" && shellRoot.lockSecure
            Qt.callLater(shellRoot.startProofOperation)
            if (completedAction === "publish" && shellRoot.proofPublished &&
                    shellRoot.relockPending)
                relockProcess.running = true
            else if (completedAction === "publish")
                shellRoot.armAuthenticationIfSafe()
        }
    }

    Timer {
        id: proofRetry
        interval: 250
        onTriggered: shellRoot.startProofOperation()
    }

    // A cancelled reveal republishes proof, then reasserts login1's locked
    // state before authentication can arm again.
    Process {
        id: relockProcess
        command: ["loginctl", "lock-session", shellRoot.sessionId]
        onExited: (code) => {
            if (code !== 0 && shellRoot.lockSecure && shellRoot.relockPending) {
                relockRetry.restart()
                return
            }
            shellRoot.relockPending = false
            Qt.callLater(shellRoot.startProofOperation)
            shellRoot.armAuthenticationIfSafe()
        }
    }

    Timer {
        id: relockRetry
        interval: 1000
        onTriggered: {
            if (shellRoot.lockSecure && shellRoot.relockPending)
                relockProcess.running = true
        }
    }

    // Unlocks session and clears proof
    Process {
        id: unlockProcess
        command: [Quickshell.shellDir + "/unlock.sh"]
        onExited: (code) => {
            if (code !== 0 || shellRoot.unlockCancelled ||
                    !sddmShim.loginSessionActive || !shellRoot.lockSecure) {
                shellRoot.recoverUnlock(code !== 0)
                proofRetry.restart()
                return
            }
            let delay = 100
            if (activeTheme.includes("clockwork") && sddmShim.config.enableWindup === "true") {
                delay = sddmShim.fingerprintUnlock ? 2300 : 720
            }
            quitTimer.interval = delay
            quitTimer.start()
        }
    }

    Connections {
        target: sddmShim.sddm
        function onLoginSucceeded() {
            if (unlockProcess.running)
                return
            if (shellRoot.isTesting) {
                quitTimer.interval = 500
                quitTimer.start()
                return
            }
            if (!sddmShim.loginSessionActive || !shellRoot.lockSecure ||
                    !shellRoot.proofPublished || shellRoot.relockPending ||
                    relockProcess.running) {
                shellRoot.recoverUnlock(false)
                return
            }
            shellRoot.authenticated = true
            shellRoot.unlockCancelled = false
            shellRoot.proofPublished = false
            sddmShim.armWhenReady = false
            unlockProcess.running = true
        }
    }

    Connections {
        target: sddmShim
        function onLoginSessionActiveChanged() {
            if (shellRoot.isTesting) return;
            if (sddmShim.loginSessionActive) {
                shellRoot.armAuthenticationIfSafe()
                return
            }
            let pendingUnlock = shellRoot.authenticated || unlockProcess.running || quitTimer.running
            if (pendingUnlock) {
                shellRoot.unlockCancelled = true
                shellRoot.recoverUnlock(false)
                return
            }
            sddmShim.armWhenReady = false
            sddmShim.resetAuth()
        }
    }

    Timer {
        id: quitTimer
        interval: 3000
        onTriggered: {
            if (!shellRoot.isTesting && (!sddmShim.loginSessionActive || !shellRoot.lockSecure)) {
                shellRoot.unlockCancelled = true
                shellRoot.recoverUnlock(false)
                return
            }
            shellRoot.sessionLocked = false
            Qt.quit()
        }
    }

    // ── theme loader ────────────────────────────────────────────────────────
    // Loads the selected theme's Main.qml into a fullscreen surface.
    Component {
        id: themeComponent
        Item {
            anchors.fill: parent
            focus: true
            Keys.enabled: true
            Keys.onPressed: (event) => {
                if (!shellRoot.primaryTextInput) {
                    shellRoot.bufferKey(event);
                }
            }

            // Plain background cover (visible immediately before theme finishes loading)
            Rectangle {
                anchors.fill: parent
                color: "black"
            }

            Loader {
                id: themeLoader
                anchors.fill: parent
                focus: true
                asynchronous: true
                source: "file://" + shellRoot.themePath + "/Main.qml"
                opacity: status === Loader.Ready ? 1.0 : 0.0
                Behavior on opacity {
                    NumberAnimation { duration: 250; easing.type: Easing.OutCubic }
                }
                onLoaded: {
                    console.info("Theme asynchronously loaded and ready");
                    if (item.clock24h !== undefined)
                        item.clock24h = Qt.binding(() => shellRoot.is24h);
                    if (item.clockLocale !== undefined)
                        item.clockLocale = Qt.binding(() => shellRoot.clockLocale);
                    shellRoot.primaryThemeItem = item;
                    shellRoot.primaryTextInput = shellRoot.findTextInput(item);
                    Qt.callLater(() => forceActiveFocus(Qt.OtherFocusReason));
                    if (shellRoot.surfaceAnnounced)
                        Qt.callLater(shellRoot.revealLateSurface);
                    shellRoot.flushBufferedKeys();
                    shellRoot.focusPrimaryInput();
                }
                onStatusChanged: {
                    if (status === Loader.Error) {
                        console.error("FAILED to load theme:", source);
                        shellRoot.checkHasError = true;
                        if (shellRoot.activeTheme !== "sunbird-dawn" && source.toString().indexOf("/themes/sunbird-dawn/") === -1) {
                            console.warn("Falling back to default 'sunbird-dawn' theme");
                            source = "file://" + Quickshell.shellDir + "/themes/sunbird-dawn/Main.qml";
                        } else {
                            emergencyFallback.visible = true;
                        }
                    }
                }
            }

            // Emergency fallback password entry if all themes fail to load
            Item {
                id: emergencyFallback
                anchors.centerIn: parent
                width: 380
                height: 220
                visible: false
                z: 9999

                Rectangle {
                    anchors.fill: parent
                    color: "#18181c"
                    radius: 12
                    border.color: "#ef5350"
                    border.width: 2
                }

                Column {
                    anchors.centerIn: parent
                    spacing: 16
                    width: parent.width - 40

                    Text {
                        anchors.horizontalCenter: parent.horizontalCenter
                        text: "Sunbird Lock Screen"
                        color: "#ffffff"
                        font.pixelSize: 18
                        font.bold: true
                    }

                    Text {
                        anchors.horizontalCenter: parent.horizontalCenter
                        text: "Theme failed to load. Enter password to unlock:"
                        color: "#ef5350"
                        font.pixelSize: 12
                        wrapMode: Text.WordWrap
                        width: parent.width
                        horizontalAlignment: Text.AlignHCenter
                    }

                    Rectangle {
                        width: parent.width
                        height: 38
                        color: "#24242a"
                        radius: 6
                        border.color: emergInput.activeFocus ? "#90caf9" : "#44444c"
                        border.width: 1

                        TextInput {
                            id: emergInput
                            anchors.fill: parent
                            anchors.margins: 8
                            color: "#ffffff"
                            font.pixelSize: 14
                            echoMode: TextInput.Password
                            focus: true
                            Keys.onReturnPressed: doEmergLogin()
                            Keys.onEnterPressed: doEmergLogin()
                            function doEmergLogin() {
                                const u = (shellRoot.userModel && shellRoot.userModel.lastUser) ? shellRoot.userModel.lastUser : "";
                                shellRoot.sddm.login(u, emergInput.text, 0);
                            }
                        }
                    }
                }

                onVisibleChanged: {
                    if (visible) emergInput.forceActiveFocus();
                }
            }
        }
    }

    // ── fingerprint overlay (universal, above any skin) ─────────────────────
    property color fpAccent: "#ffb59b"
    FileView {
        id: paletteFile
        path: (Quickshell.env("XDG_STATE_HOME") || ((Quickshell.env("HOME") || "") + "/.local/state")) + "/sunbird/colors.json"
        blockLoading: false
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
        onLoaded: {
            try {
                const o = JSON.parse(paletteFile.text() || "{}");
                if (o && typeof o.primary === "string" && o.primary.length)
                    shellRoot.fpAccent = o.primary;
            } catch (e) {}
        }
    }

    Component {
        id: fpOverlayComponent
        Item {
            id: ov
            anchors.fill: parent
            z: 10000
            readonly property var s: sddmShim.sddm
            readonly property string ph: !s.fingerprintReady ? "off"
                : (s.fingerprintState === "idle" ? "ready" : s.fingerprintState)
            readonly property bool unavailable: s.fingerprintState === "unavailable"

            FingerprintScan {
                id: fpScan
                anchors.horizontalCenter: parent.horizontalCenter
                y: parent.height * 0.60
                sizePx: Math.round(Math.min(parent.width, parent.height) * 0.10)
                accent: shellRoot.fpAccent
                phase: ov.unavailable ? "off" : ov.ph
            }
            Text {
                anchors.horizontalCenter: parent.horizontalCenter
                anchors.top: fpScan.bottom
                anchors.topMargin: Math.round(fpScan.sizePx * 0.18)
                font.pixelSize: Math.round(fpScan.sizePx * 0.18)
                color: ov.unavailable ? shellRoot.fpAccent : (ov.ph === "fail" ? "#e0806f" : shellRoot.fpAccent)
                opacity: (ov.unavailable || ov.ph === "scanning" || ov.ph === "success" || ov.ph === "fail") ? 0.92 : 0
                Behavior on opacity { NumberAnimation { duration: 180 } }
                text: ov.unavailable ? ("Fingerprint unavailable — use your password")
                    : ov.ph === "success" ? ("Unlocked")
                    : (ov.ph === "fail" ? ("Not recognized") : ("Reading\u2026"))
                visible: opacity > 0.01
            }
        }
    }

    // ── Primary Screen Component ───────────────────────────────────────────
    Component {
        id: primaryComponent
        Item {
            anchors.fill: parent
            focus: true
            Keys.enabled: true
            Keys.onPressed: (event) => {
                if (!shellRoot.primaryTextInput) {
                    shellRoot.bufferKey(event);
                }
            }

            PinchHandler { target: null }
            WheelHandler { target: null }
            MouseArea {
                anchors.fill: parent
                acceptedButtons: Qt.AllButtons
                hoverEnabled: true
                onWheel: (wheel) => { wheel.accepted = true }
            }

            Loader {
                id: themeSurface
                anchors.fill: parent
                focus: true
                sourceComponent: themeComponent
                onLoaded: shellRoot.focusPrimaryInput()
                onActiveFocusChanged: {
                    if (!activeFocus)
                        shellRoot.focusPrimaryInput();
                }
            }
            Loader {
                anchors.fill: parent
                sourceComponent: fpOverlayComponent
            }
        }
    }

    // ── Secondary Screen Component (Solid Black + Clock) ─────────────────────
    Component {
        id: secondaryComponent
        Item {
            id: secondaryScreenItem
            anchors.fill: parent
            focus: true
            Keys.enabled: true
            Keys.onPressed: (event) => shellRoot.handleSecondaryKey(event)

            Rectangle {
                anchors.fill: parent
                color: "black"
            }

            MouseArea {
                anchors.fill: parent
                acceptedButtons: Qt.AllButtons
                hoverEnabled: true
                onClicked: (mouse) => shellRoot.focusPrimaryInput()
                onPressed: (mouse) => shellRoot.focusPrimaryInput()
                onWheel: (wheel) => { wheel.accepted = true }
            }

            Column {
                anchors.centerIn: parent
                spacing: 8

                Text {
                    id: secClockText
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: Qt.formatTime(new Date(), shellRoot.is24h ? "HH:mm" : "h:mm AP")
                    color: "#f0f0f0"
                    font.family: "sans-serif"
                    font.pixelSize: Math.max(48, Math.round(Math.min(secondaryScreenItem.width, secondaryScreenItem.height) * 0.12))
                    font.weight: Font.Light

                    Timer {
                        interval: 1000
                        running: true
                        repeat: true
                        onTriggered: {
                            secClockText.text = Qt.formatTime(new Date(), shellRoot.is24h ? "HH:mm" : "h:mm AP");
                        }
                    }
                }
            }
        }
    }

    // ── Test / Preview Window (active only when QS_TESTING=1) ───────────────
    readonly property bool isCheckMode: Quickshell.env("QS_CHECK_MODE") === "1"
    property bool checkHasError: false

    Process {
        id: checkFailProc
        command: ["kill", "-TERM", String(Quickshell.processId)]
    }

    Timer {
        id: checkTimer
        interval: 2500
        running: shellRoot.isCheckMode
        onTriggered: {
            if (shellRoot.checkHasError) {
                console.error("lock.sh --check: FAILED - themeLoader error or QML error detected");
                checkFailProc.running = true;
            } else {
                console.info("lock.sh --check: SUCCESS - surfaces and theme loaded cleanly");
                if (testLoader.item) {
                    testLoader.item.visible = false;
                }
                Qt.quit();
            }
        }
    }

    // Secondary screen test loader for --check mode
    Loader {
        active: shellRoot.isCheckMode
        sourceComponent: secondaryComponent
        visible: false
    }

    Loader {
        id: testLoader
        active: shellRoot.isTesting
        sourceComponent: Component {
            FloatingWindow {
                id: testWin
                title: "Sunbird Lock Screen Preview: " + shellRoot.activeTheme + " (main: " + shellRoot.primaryScreenName + ")"
                implicitWidth: 1280
                implicitHeight: 720
                visible: true
                color: "black"

                Loader {
                    anchors.fill: parent
                    focus: true
                    sourceComponent: primaryComponent
                }
            }
        }
    }

    // ── Wayland session lock (active during real locking) ────────────────────
    Loader {
        id: waylandLoader
        active: !shellRoot.isTesting
        sourceComponent: Component {
            WlSessionLock {
                id: lock
                locked: shellRoot.sessionLocked

                onSecureChanged: {
                    shellRoot.lockSecure = lock.secure
                    if (lock.secure) {
                        shellRoot.proofPublished = false
                        sddmShim.armWhenReady = false
                        shellRoot.requestProof("publish")
                    } else {
                        shellRoot.proofPublished = false
                        shellRoot.relockPending = false
                        relockRetry.stop()
                        sddmShim.armWhenReady = false
                        sddmShim.resetAuth()
                        shellRoot.requestProof("clear")
                    }
                }

                surface: Component {
                    WlSessionLockSurface {
                        id: lockSurface
                        color: "black"

                        readonly property bool isPrimary: {
                            const screens = Quickshell.screens;
                            if (!screens || screens.length <= 1) return true;
                            if (!lockSurface.screen) return false;
                            const name = lockSurface.screen.name || "";
                            if (name === shellRoot.primaryScreenName) return true;
                            const matchFound = screens.some(s => s && s.name === shellRoot.primaryScreenName);
                            if (!matchFound && screens[0] && screens[0].name === name) return true;
                            return false;
                        }

                        function focusTheme() {
                            if (lockSurface.isPrimary) {
                                shellRoot.focusPrimaryInput();
                            }
                        }

                        onVisibleChanged: {
                            if (visible && isPrimary)
                                focusTheme();
                        }

                        onScreenChanged: {
                            if (isPrimary) {
                                shellRoot.primaryLockSurface = lockSurface;
                                focusTheme();
                            }
                        }

                        onIsPrimaryChanged: {
                            if (isPrimary) {
                                shellRoot.primaryLockSurface = lockSurface;
                                focusTheme();
                            }
                        }

                        Component.onCompleted: {
                            if (isPrimary) {
                                shellRoot.primaryLockSurface = lockSurface;
                                focusTheme();
                            }
                        }

                        Loader {
                            id: surfaceContentLoader
                            anchors.fill: parent
                            focus: true
                            sourceComponent: lockSurface.isPrimary ? primaryComponent : secondaryComponent
                        }
                    }
                }
            }
        }
    }
}
