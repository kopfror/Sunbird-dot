import QtQuick 2.15
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import Quickshell.Widgets
import qs.config
import qs.services
import "../components"

// Settings > Big screen mode: Steam Big Picture full screen on the main screen, game mode with it, and only the
// apps allowed here stay open (the rest close by force, after a warning) (scripts/big-picture.sh, scripts/bigscreen.py). Three things, nothing more:
// the switch for all of it (off: its key does nothing), the shortcut, the allowed apps (found by name). Sunbird's own Settings and Steam are always allowed
// and are not listed.
ColumnLayout {
    id: root
    spacing: 16
    Layout.fillWidth: true

    property var settings: null

    readonly property string scripts: Quickshell.env("HOME") + "/.config/quickshell/sunbird/scripts/"
    property bool modeOn: false
    // with no Steam installed everything here waits (grey) under an Install Steam button
    property bool hasSteam: true
    readonly property bool on: Config.bigScreen.enabled !== false && hasSteam

    Process {
        id: steamCheck
        command: ["sh", "-c", Quickshell.env("SUNBIRD_TEST_NOSTEAM") ? "exit 1" : "command -v steam >/dev/null"]
        onExited: code => root.hasSteam = code === 0
    }
    Timer {
        interval: 3000                     // picks up an install finishing in its terminal
        running: true
        repeat: true
        triggeredOnStart: true
        onTriggered: if (!steamCheck.running) steamCheck.running = true
    }
    readonly property var allowedApps: Config.bigScreen.allowed || []

    // ── on / off, read from the mode itself (it also starts and stops from its key) ──
    Process {
        id: statusProc
        command: ["python3", root.scripts + "bigscreen.py", "status"]
        stdout: StdioCollector {
            onStreamFinished: {
                root.modeOn = text.trim() === "on";
            }
        }
    }
    Timer {
        interval: 1500
        running: true
        repeat: true
        triggeredOnStart: true
        onTriggered: if (!statusProc.running) statusProc.running = true
    }

    // ── the shortcut, from the same list Settings > Shortcuts shows ──
    property string bindKeys: ""           // as shown ("COPILOT KEY")
    property string bindRaw: ""            // as Hyprland has it
    property bool recording: false
    property string bindMessage: ""

    Process {
        id: bindReader
        running: true
        command: ["python3", root.scripts + "keybinds.py"]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const b = JSON.parse(text).find(x => x.label === "Steam Big Picture");
                    root.bindKeys = b ? b.keys : "";
                    root.bindRaw = b ? b.bind : "";
                } catch (e) {
                    console.warn("BigScreen: cannot read the shortcut: " + e);
                }
            }
        }
    }
    Process {
        id: bindSetter
        stdout: StdioCollector {
            onStreamFinished: {
                const out = text.trim();
                root.bindMessage = out === "ok" ? "" : out.replace(/^error: /, "");
                bindReader.running = true;
            }
        }
    }

    // Qt key event -> Hyprland key string; "" while only modifiers are held (as on the Shortcuts page)
    function comboFor(event) {
        const mods = [];
        if (event.modifiers & Qt.MetaModifier) mods.push("SUPER");
        if (event.modifiers & Qt.ControlModifier) mods.push("CTRL");
        if (event.modifiers & Qt.AltModifier) mods.push("ALT");
        if (event.modifiers & Qt.ShiftModifier) mods.push("SHIFT");
        const k = event.key;
        let name = "";
        if (k >= Qt.Key_A && k <= Qt.Key_Z) name = String.fromCharCode(k);
        else if (k >= Qt.Key_0 && k <= Qt.Key_9) name = String.fromCharCode(k);
        else if (k >= Qt.Key_F1 && k <= Qt.Key_F35) name = "F" + (k - Qt.Key_F1 + 1);
        else if (k === Qt.Key_Space) name = "Space";
        else if (k === Qt.Key_Return || k === Qt.Key_Enter) name = "Return";
        else if (k === Qt.Key_Home) name = "Home";
        else if (k === Qt.Key_End) name = "End";
        if (name === "" || mods.length === 0) return "";
        const combo = mods.concat([name]).join(" + ");
        // the Copilot key: Shift+Super+F23, whose key name changes with Shift, so it is bound by its key code
        return combo === "SUPER + SHIFT + F23" ? "SUPER + SHIFT + code:201" : combo;
    }

    // ── allowed apps ──
    function isAllowed(id) {
        return root.allowedApps.some(a => a.id === id);
    }
    function allow(app) {
        if (!app || root.isAllowed(app.id))
            return;
        const list = root.allowedApps.slice();
        list.push({ id: app.id, name: app.name, icon: app.icon || "", wmclass: app.startupClass || "",
                    exec: app.execString || "" });
        list.sort((a, b) => a.name.localeCompare(b.name));
        Config.set("bigScreen.allowed", list);
    }
    function disallow(id) {
        Config.set("bigScreen.allowed", root.allowedApps.filter(a => a.id !== id));
    }
    readonly property var searchResults: {
        const q = search.text.trim();
        if (q.length === 0)
            return [];
        return Apps.search(q, 12).filter(a => !root.isAllowed(a.id)
                                             && !/^(steam|org\.quickshell)/i.test(a.id)).slice(0, 6);
    }

    Text {
        text: "Big screen mode"
        font.family: "Inter"
        font.pixelSize: 16
        font.weight: Font.DemiBold
        color: Palette.text
        Layout.bottomMargin: 4
    }

    // ── no Steam yet: install it first ──
    Card {
        visible: !root.hasSteam
        SettingRow {
            icon: "download"
            title: "Steam is not installed"
            description: "Big screen mode shows Steam Big Picture. Install opens a terminal: you type your password and agree to the download (about 1.5 GB)."
            Rectangle {
                implicitWidth: installLabel.implicitWidth + 32
                implicitHeight: 34
                radius: 10
                color: installMouse.containsMouse ? Palette.buttonHover : Palette.accent
                Behavior on color { ColorAnimation { duration: 150 } }
                Text {
                    id: installLabel
                    anchors.centerIn: parent
                    text: "Install Steam"
                    font.family: "Inter"
                    font.pixelSize: 12
                    font.weight: Font.DemiBold
                    color: Palette.accentText
                }
                MouseArea {
                    id: installMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: Quickshell.execDetached([Config.general.terminal || "kitty", "-e", root.scripts + "steam-install.sh"])
                }
            }
        }
    }

    // ── 1. the switch for all of it: off, the key does nothing and the rest is grey ──
    Card {
        enabled: root.hasSteam
        opacity: enabled ? 1 : 0.4
        SettingRow {
            icon: "sports_esports"
            title: "Enable big screen mode"
            description: !root.hasSteam ? "Waits for Steam"
                       : !root.on ? "Off: its key does nothing, and the settings below wait until it is on again"
                       : root.modeOn ? "On now: Steam Big Picture is open, your allowed apps on their own workspace"
                       : "Steam Big Picture on the main screen with game mode; only the apps below stay open"
            Toggle {
                checked: Config.bigScreen.enabled !== false
                onToggled: function(c) {
                    Config.set("bigScreen.enabled", c);
                    if (!c && root.modeOn)          // switched off while in it: leave it now
                        Quickshell.execDetached([root.scripts + "big-picture.sh"]);
                }
            }
        }
    }

    // ── the warning: apps that are not allowed close by force; the user takes it on ──
    Rectangle {
        Layout.fillWidth: true
        implicitHeight: warnCol.implicitHeight + 28
        radius: 14
        color: Qt.rgba(0.97, 0.44, 0.44, 0.08)
        border.width: 1
        border.color: Qt.rgba(0.97, 0.44, 0.44, 0.35)
        enabled: root.on
        opacity: enabled ? 1 : 0.4

        ColumnLayout {
            id: warnCol
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.margins: 14
            spacing: 12

            RowLayout {
                Layout.fillWidth: true
                spacing: 12
                Icon {
                    Layout.alignment: Qt.AlignTop
                    name: "warning"
                    size: 20
                    color: "#f87171"
                }
                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 4
                    Text {
                        text: "Other apps close by force"
                        font.family: "Inter"
                        font.pixelSize: 13
                        font.weight: Font.DemiBold
                        color: Palette.text
                    }
                    Text {
                        Layout.fillWidth: true
                        wrapMode: Text.WordWrap
                        text: "When big screen mode starts, every app that is not in Allowed apps below is closed by force, to give the game all the memory. Anything unsaved in them is lost, and they do not open again by themselves. Save your work first: you are responsible for what you close this way."
                        font.family: "Inter"
                        font.pixelSize: 12
                        lineHeight: 1.15
                        color: Palette.muted
                    }
                }
            }

            Rectangle {
                Layout.fillWidth: true
                implicitHeight: 1
                color: Qt.rgba(0.97, 0.44, 0.44, 0.2)
            }

            RowLayout {
                Layout.fillWidth: true
                spacing: 12
                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 2
                    Text {
                        text: "Warn me before closing apps"
                        font.family: "Inter"
                        font.pixelSize: 13
                        color: Palette.text
                    }
                    Text {
                        Layout.fillWidth: true
                        wrapMode: Text.WordWrap
                        text: Config.bigScreen.skipWarning
                            ? "Off: you chose \"Don't show this again\". Turn it on to see the list of apps before they close."
                            : "Shows the apps that will close and waits for your yes; if you cancel, it does not start"
                        font.family: "Inter"
                        font.pixelSize: 12
                        color: Palette.muted
                    }
                }
                Toggle {
                    checked: !Config.bigScreen.skipWarning
                    onToggled: function(c) { Config.set("bigScreen.skipWarning", !c); }
                }
            }
        }
    }

    // ── 2. the shortcut ─────────────────────────
    Card {
        enabled: root.on
        opacity: enabled ? 1 : 0.4
        SettingRow {
            icon: "keyboard_command_key"
            title: "Shortcut"
            description: root.bindMessage !== "" ? "⚠ " + root.bindMessage
                       : "Starts and stops big screen mode. Click it, then press the new keys."

            Rectangle {
                id: chip
                height: 26
                implicitWidth: chipText.implicitWidth + 16
                radius: 7
                color: root.recording ? Palette.accent : (chipMouse.containsMouse ? Palette.cardHover : Palette.page)
                border.width: 1
                border.color: root.recording ? Palette.accent : Palette.borderStrong
                focus: root.recording

                Text {
                    id: chipText
                    anchors.centerIn: parent
                    text: root.recording ? "Press new keys… (Esc cancels)" : (root.bindKeys || "Not set")
                    font.family: "JetBrainsMono Nerd Font"
                    font.pixelSize: 11
                    color: root.recording ? Palette.accentText : Palette.text
                }
                MouseArea {
                    id: chipMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    enabled: root.bindRaw !== ""
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        root.bindMessage = "";
                        root.recording = true;
                        chip.forceActiveFocus();
                    }
                }
                Keys.onPressed: function(event) {
                    if (!root.recording) return;
                    event.accepted = true;
                    if (event.key === Qt.Key_Escape) { root.recording = false; return; }
                    const combo = root.comboFor(event);
                    if (combo === "") return;
                    root.recording = false;
                    bindSetter.command = ["python3", root.scripts + "keybinds.py", "set", root.bindRaw, combo];
                    bindSetter.running = true;
                }
            }
        }
    }

    // ── 3. allowed apps ─────────────────────────
    SectionLabel {
        enabled: root.on
        opacity: enabled ? 1 : 0.4
        text: "Allowed apps"
        Layout.topMargin: 4
    }

    Text {
        opacity: root.on ? 1 : 0.4
        Layout.fillWidth: true
        text: "These stay open while big screen mode is on, on a workspace of their own. Every other app is closed when it starts."
        wrapMode: Text.WordWrap
        font.family: "Inter"
        font.pixelSize: 12
        color: Palette.muted
    }

    // search to add
    Rectangle {
        enabled: root.on
        opacity: enabled ? 1 : 0.4
        Layout.fillWidth: true
        Layout.preferredHeight: 36
        radius: 12
        color: search.activeFocus ? Palette.cardHover : Palette.page
        border.width: 1
        border.color: search.activeFocus ? Palette.borderFocus : Palette.borderStrong

        Icon {
            id: searchIcon
            anchors.left: parent.left
            anchors.leftMargin: 12
            anchors.verticalCenter: parent.verticalCenter
            name: "search"
            size: 16
            color: Palette.muted
        }
        TextInput {
            id: search
            anchors.left: searchIcon.right
            anchors.leftMargin: 8
            anchors.right: parent.right
            anchors.rightMargin: 12
            anchors.verticalCenter: parent.verticalCenter
            font.family: "Inter"
            font.pixelSize: 13
            color: Palette.text
            selectionColor: Palette.accent
            selectedTextColor: Palette.accentText
            selectByMouse: true
            clip: true
            Keys.onEscapePressed: text = ""
            Keys.onReturnPressed: if (root.searchResults.length > 0) { root.allow(root.searchResults[0]); text = ""; }

            Text {
                visible: search.text === ""
                text: "Search an app to allow…"
                font: search.font
                color: Palette.dim
            }
        }
    }

    // results while typing
    Card {
        enabled: root.on
        opacity: enabled ? 1 : 0.4
        visible: root.searchResults.length > 0 || search.text.trim() !== ""

        Text {
            visible: root.searchResults.length === 0
            Layout.fillWidth: true
            Layout.margins: 14
            text: "No app by that name (or it is already allowed)."
            font.family: "Inter"
            font.pixelSize: 12
            color: Palette.muted
        }

        Repeater {
            model: root.searchResults
            delegate: SettingRow {
                required property var modelData
                required property int index
                title: modelData.name
                description: modelData.genericName || ""
                showDivider: index > 0

                IconImage {
                    implicitSize: 22
                    source: Quickshell.iconPath(modelData.icon, "application-x-executable")
                }
                Rectangle {
                    implicitWidth: addLabel.implicitWidth + 24
                    implicitHeight: 28
                    radius: 8
                    color: addMouse.containsMouse ? Palette.buttonHover : Palette.accent
                    Text {
                        id: addLabel
                        anchors.centerIn: parent
                        text: "Allow"
                        font.family: "Inter"
                        font.pixelSize: 12
                        font.weight: Font.DemiBold
                        color: Palette.accentText
                    }
                    MouseArea {
                        id: addMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: { root.allow(modelData); search.text = ""; }
                    }
                }
            }
        }
    }

    // the allowed list
    Card {
        enabled: root.on
        opacity: enabled ? 1 : 0.4
        Text {
            visible: root.allowedApps.length === 0
            Layout.fillWidth: true
            Layout.margins: 14
            text: "No apps allowed yet: every app closes when big screen mode starts."
            font.family: "Inter"
            font.pixelSize: 12
            color: Palette.muted
        }

        Repeater {
            model: root.allowedApps
            delegate: SettingRow {
                required property var modelData
                required property int index
                title: modelData.name
                showDivider: index > 0

                IconImage {
                    implicitSize: 22
                    source: Quickshell.iconPath(modelData.icon || "", "application-x-executable")
                }
                Rectangle {
                    width: 28
                    height: 28
                    radius: 8
                    color: delMouse.containsMouse ? Palette.cardHover : Palette.page
                    border.width: 1
                    border.color: delMouse.containsMouse ? Palette.borderHover : Palette.borderStrong
                    Icon {
                        anchors.centerIn: parent
                        name: "close"
                        size: 15
                        color: delMouse.containsMouse ? Palette.text : Palette.muted
                    }
                    MouseArea {
                        id: delMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.disallow(modelData.id)
                    }
                }
            }
        }
    }
}
