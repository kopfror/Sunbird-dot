import QtQuick 2.15
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import qs.config
import "../components"

ColumnLayout {
    id: root
    spacing: 16
    Layout.fillWidth: true

    property var settings: null

    // Read live from the Hyprland config by scripts/keybinds.py:
    // [{ group, label, keys }]
    property var binds: []
    readonly property string query: keybindSearchInput.text.trim().toLowerCase()
    readonly property var shown: binds.filter(b => query === ""
        || b.label.toLowerCase().indexOf(query) !== -1
        || b.keys.toLowerCase().indexOf(query) !== -1
        || b.group.toLowerCase().indexOf(query) !== -1)
    readonly property var groups: {
        const out = [];
        for (const b of shown)
            if (out.indexOf(b.group) === -1) out.push(b.group);
        return out;
    }
    readonly property var icons: ({
        "Apps": "apps", "Windows": "select_window", "Workspaces": "grid_view",
        "Screenshots": "screenshot_region", "Session": "logout",
        "Keyboard": "keyboard", "Media keys": "volume_up", "Custom": "bolt", "Other": "keyboard_command_key"
    })

    // Recording a new shortcut: which bind is being changed, and the last error.
    readonly property string script: Quickshell.env("HOME") + "/.config/quickshell/sunbird/scripts/keybinds.py"
    // New custom shortcut being written.
    property bool adding: false
    property string newKeys: ""
    property bool recordingNew: false
    property var nameInput: null
    property var commandInput: null
    property string recording: ""
    property string message: ""
    property string messageFor: ""

    function reload() { reader.running = true; }

    // Qt key event -> Hyprland key string ("SUPER + SHIFT + K"); "" while only
    // modifiers are held.
    function comboFor(event) {
        const mods = [];
        if (event.modifiers & Qt.MetaModifier) mods.push("SUPER");
        if (event.modifiers & Qt.ControlModifier) mods.push("CTRL");
        if (event.modifiers & Qt.AltModifier) mods.push("ALT");
        if (event.modifiers & Qt.ShiftModifier) mods.push("SHIFT");
        const k = event.key;
        const named = {
            [Qt.Key_Space]: "Space", [Qt.Key_Return]: "Return", [Qt.Key_Enter]: "Return",
            [Qt.Key_Tab]: "Tab", [Qt.Key_Backspace]: "BackSpace", [Qt.Key_Delete]: "Delete",
            [Qt.Key_Left]: "left", [Qt.Key_Right]: "right", [Qt.Key_Up]: "up", [Qt.Key_Down]: "down",
            [Qt.Key_Home]: "Home", [Qt.Key_End]: "End", [Qt.Key_PageUp]: "Prior", [Qt.Key_PageDown]: "Next",
            [Qt.Key_Print]: "Print", [Qt.Key_Insert]: "Insert", [Qt.Key_Comma]: "comma",
            [Qt.Key_Period]: "period", [Qt.Key_Slash]: "slash", [Qt.Key_Minus]: "minus",
            [Qt.Key_Equal]: "equal", [Qt.Key_Semicolon]: "semicolon", [Qt.Key_Apostrophe]: "apostrophe",
            [Qt.Key_BracketLeft]: "bracketleft", [Qt.Key_BracketRight]: "bracketright",
            [Qt.Key_Backslash]: "backslash", [Qt.Key_QuoteLeft]: "grave"
        };
        let name = "";
        if (named[k] !== undefined) name = named[k];
        else if (k >= Qt.Key_A && k <= Qt.Key_Z) name = String.fromCharCode(k);
        else if (k >= Qt.Key_0 && k <= Qt.Key_9) name = String.fromCharCode(k);
        else if (k >= Qt.Key_F1 && k <= Qt.Key_F24) name = "F" + (k - Qt.Key_F1 + 1);
        if (name === "") return "";
        if (mods.length === 0) return "";   // a bare key would steal normal typing
        return mods.concat([name]).join(" + ");
    }

    Process {
        id: setter
        property string forBind: ""
        stdout: StdioCollector {
            onStreamFinished: {
                const out = text.trim();
                root.messageFor = setter.forBind;
                root.message = out === "ok" ? "" : out.replace(/^error: /, "");
                if (out === "ok" && setter.forBind === "__new__") {
                    root.adding = false;
                    root.newKeys = "";
                }
                root.reload();
            }
        }
    }

    Process {
        id: reader
        running: true
        command: ["python3", Quickshell.env("HOME") + "/.config/quickshell/sunbird/scripts/keybinds.py"]
        stdout: StdioCollector {
            onStreamFinished: {
                try { root.binds = JSON.parse(text); }
                catch (e) { console.warn("Keybinds: cannot read binds: " + e); }
            }
        }
    }

    Text {
        text: "Shortcuts"
        font.family: "Inter"
        font.pixelSize: 16
        font.weight: Font.DemiBold
        color: Palette.text
        Layout.bottomMargin: 4
    }

    // ── Search bar ─────────────────────────────
    Rectangle {
        Layout.fillWidth: true
        Layout.preferredHeight: 34
        radius: 12
        color: keybindSearchMouseArea.containsMouse || keybindSearchInput.activeFocus ? "#171717" : "#000000"
        border.width: 1
        border.color: keybindSearchInput.activeFocus ? "#ffffff" : (keybindSearchMouseArea.containsMouse ? "#525252" : "#1f1f1f")

        Behavior on color {
            ColorAnimation { duration: 150 }
        }
        Behavior on border.color {
            ColorAnimation { duration: 150 }
        }

        RowLayout {
            anchors.fill: parent
            anchors.leftMargin: 12
            anchors.rightMargin: 12
            spacing: 8

            Icon {
                name: "search"
                size: 16
                color: keybindSearchInput.activeFocus ? "#f5f5f5" : "#525252"
                Layout.alignment: Qt.AlignVCenter
            }

            Item {
                Layout.fillWidth: true
                Layout.fillHeight: true

                Text {
                    anchors.left: parent.left
                    anchors.verticalCenter: parent.verticalCenter
                    text: "Search shortcuts and actions…"
                    font.family: "Inter"
                    font.pixelSize: 12
                    color: "#525252"
                    visible: keybindSearchInput.text === ""
                }

                TextInput {
                    id: keybindSearchInput
                    anchors.fill: parent
                    verticalAlignment: TextInput.AlignVCenter
                    font.family: "Inter"
                    font.pixelSize: 12
                    color: "#f5f5f5"
                    selectionColor: "#ffffff"
                    selectedTextColor: "#000000"
                    selectByMouse: true
                    clip: true

                    Keys.onEscapePressed: function(event) {
                        keybindSearchInput.text = ""
                        keybindSearchInput.focus = false
                        event.accepted = true
                    }
                }
            }
        }

        MouseArea {
            id: keybindSearchMouseArea
            anchors.fill: parent
            cursorShape: Qt.IBeamCursor
            acceptedButtons: Qt.NoButton
        }
    }

    // ── Add a custom shortcut ───────────────────
    RowLayout {
        Layout.fillWidth: true
        Item { Layout.fillWidth: true }
        Rectangle {
            visible: !root.adding
            implicitWidth: addText.implicitWidth + 40
            implicitHeight: 32
            radius: 10
            color: addMouse.containsMouse ? Palette.buttonHover : Palette.accent
            RowLayout {
                anchors.centerIn: parent
                spacing: 6
                Icon { name: "add"; size: 16; color: Palette.accentText }
                Text { id: addText; text: "Add shortcut"; font.family: "Inter"; font.pixelSize: 12; font.weight: Font.DemiBold; color: Palette.accentText }
            }
            MouseArea {
                id: addMouse
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: { root.adding = true; root.newKeys = ""; root.message = ""; if (root.nameInput) { root.nameInput.text = ""; root.nameInput.forceActiveFocus(); } if (root.commandInput) root.commandInput.text = ""; }
            }
        }
    }

    // The welcome page, which lists the desktop's shortcuts (modules/welcome): open it, and whether it opens at login
    Card {
        SettingRow {
            icon: "keyboard"
            title: "Shortcuts page at login"
            description: "Open it any time with Super+/"
            Toggle {
                checked: Config.general.welcomeAtLogin !== false
                onToggled: function(c) { Config.set("general.welcomeAtLogin", c); }
            }
        }
    }

    Card {
        visible: root.adding

        ColumnLayout {
            Layout.fillWidth: true
            Layout.margins: 16
            spacing: 10

            Text { text: "New shortcut"; font.family: "Inter"; font.pixelSize: 14; font.weight: Font.Medium; color: Palette.text }

            Repeater {
                model: [
                    { label: "Name", hint: "e.g. Open Brave" },
                    { label: "Command", hint: "e.g. brave   or   notify-send hi" }
                ]
                RowLayout {
                    required property var modelData
                    required property int index
                    spacing: 12
                    Text { text: modelData.label; font.family: "Inter"; font.pixelSize: 12; color: Palette.muted; Layout.preferredWidth: 70 }
                    Rectangle {
                        Layout.fillWidth: true
                        implicitHeight: 32
                        radius: 8
                        color: Palette.page
                        border.width: 1
                        border.color: field.activeFocus ? Palette.borderFocus : Palette.borderStrong
                        Text {
                            anchors.left: parent.left
                            anchors.leftMargin: 10
                            anchors.verticalCenter: parent.verticalCenter
                            visible: field.text === ""
                            text: modelData.hint
                            font.family: "Inter"; font.pixelSize: 12; color: Palette.dim
                        }
                        TextInput {
                            id: field
                            objectName: index === 0 ? "nameField" : "commandField"
                            anchors.fill: parent
                            anchors.leftMargin: 10
                            anchors.rightMargin: 10
                            verticalAlignment: TextInput.AlignVCenter
                            font.family: index === 1 ? "JetBrainsMono Nerd Font" : "Inter"
                            font.pixelSize: 12
                            color: Palette.text
                            selectByMouse: true
                            clip: true
                            Component.onCompleted: { if (index === 0) root.nameInput = field; else root.commandInput = field; }
                        }
                    }
                }
            }

            RowLayout {
                spacing: 12
                Text { text: "Keys"; font.family: "Inter"; font.pixelSize: 12; color: Palette.muted; Layout.preferredWidth: 70 }
                Rectangle {
                    id: newChip
                    height: 28
                    implicitWidth: newChipText.implicitWidth + 18
                    radius: 6
                    color: root.recordingNew ? Palette.accent : Palette.page
                    border.width: 1
                    border.color: root.recordingNew ? Palette.accent : Palette.borderStrong
                    focus: root.recordingNew
                    Text {
                        id: newChipText
                        anchors.centerIn: parent
                        text: root.recordingNew ? "Press keys… (Esc cancels)" : (root.newKeys || "Click, then press keys")
                        font.family: "JetBrainsMono Nerd Font"
                        font.pixelSize: 11
                        color: root.recordingNew ? Palette.accentText : (root.newKeys ? Palette.text : Palette.dim)
                    }
                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: { root.recordingNew = true; newChip.forceActiveFocus(); }
                    }
                    Keys.onPressed: function(event) {
                        if (!root.recordingNew) return;
                        event.accepted = true;
                        if (event.key === Qt.Key_Escape) { root.recordingNew = false; return; }
                        const combo = root.comboFor(event);
                        if (combo === "") return;
                        root.newKeys = combo;
                        root.recordingNew = false;
                    }
                }
                Item { Layout.fillWidth: true }
                Rectangle {
                    implicitWidth: cancelText.implicitWidth + 24
                    implicitHeight: 32
                    radius: 10
                    color: cancelMouse.containsMouse ? Palette.cardHover : Palette.card
                    border.width: 1
                    border.color: Palette.borderStrong
                    Text { id: cancelText; anchors.centerIn: parent; text: "Cancel"; font.family: "Inter"; font.pixelSize: 12; color: Palette.text }
                    MouseArea { id: cancelMouse; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: root.adding = false }
                }
                Rectangle {
                    readonly property bool ok: root.newKeys !== "" && root.nameInput && root.nameInput.text.trim() !== "" && root.commandInput && root.commandInput.text.trim() !== ""
                    implicitWidth: saveNewText.implicitWidth + 28
                    implicitHeight: 32
                    radius: 10
                    opacity: ok ? 1 : 0.4
                    color: saveNewMouse.containsMouse && ok ? Palette.buttonHover : Palette.accent
                    Text { id: saveNewText; anchors.centerIn: parent; text: "Add"; font.family: "Inter"; font.pixelSize: 12; font.weight: Font.DemiBold; color: Palette.accentText }
                    MouseArea {
                        id: saveNewMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        enabled: parent.ok
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            setter.forBind = "__new__";
                            setter.command = ["python3", root.script, "add", root.nameInput.text, root.newKeys, root.commandInput.text];
                            setter.running = true;
                        }
                    }
                }
            }

            Text {
                visible: root.messageFor === "__new__" && root.message !== ""
                text: "⚠ " + root.message
                font.family: "Inter"; font.pixelSize: 12; color: Palette.muted
            }
        }
    }

    // ── Groups (from the live config) ──────────
    Repeater {
        model: root.groups

        ColumnLayout {
            id: groupCol
            required property string modelData
            required property int index
            Layout.fillWidth: true
            spacing: 8

            SectionLabel {
                text: groupCol.modelData
                Layout.topMargin: 4
            }

            Card {
                Repeater {
                    model: root.shown.filter(b => b.group === groupCol.modelData)

                    SettingRow {
                        required property var modelData
                        required property int index
                        icon: root.icons[groupCol.modelData] || "keyboard_command_key"
                        title: modelData.label
                        description: root.messageFor === modelData.bind && root.message !== "" ? "⚠ " + root.message
                                   : (modelData.editable ? "" : "Cannot be changed here")
                        showDivider: index > 0

                        Rectangle {
                            id: chip
                            readonly property bool rec: root.recording !== "" && root.recording === modelData.bind
                            height: 24
                            implicitWidth: keyText.implicitWidth + 14
                            radius: 6
                            color: rec ? Palette.accent : (chipMouse.containsMouse && modelData.editable ? Palette.cardHover : Palette.page)
                            border.width: 1
                            border.color: rec ? Palette.accent : Palette.borderStrong
                            focus: rec
                            Text {
                                id: keyText
                                anchors.centerIn: parent
                                text: chip.rec ? "Press new keys… (Esc cancels)" : modelData.keys
                                font.family: "JetBrainsMono Nerd Font"
                                font.pixelSize: 11
                                color: chip.rec ? Palette.accentText : Palette.text
                            }
                            MouseArea {
                                id: chipMouse
                                anchors.fill: parent
                                hoverEnabled: true
                                enabled: modelData.editable
                                cursorShape: modelData.editable ? Qt.PointingHandCursor : Qt.ArrowCursor
                                onClicked: {
                                    root.message = "";
                                    root.recording = modelData.bind;
                                    chip.forceActiveFocus();
                                }
                            }
                            Keys.onPressed: function(event) {
                                if (!chip.rec) return;
                                event.accepted = true;
                                if (event.key === Qt.Key_Escape) { root.recording = ""; return; }
                                const combo = root.comboFor(event);
                                if (combo === "") return;   // wait for a real key with a modifier
                                root.recording = "";
                                setter.forBind = modelData.bind;
                                setter.command = ["python3", Quickshell.env("HOME") + "/.config/quickshell/sunbird/scripts/keybinds.py", "set", modelData.bind, combo];
                                setter.running = true;
                            }
                        }

                        Rectangle {
                            visible: modelData.custom === true
                            width: 24
                            height: 24
                            radius: 6
                            color: delMouse.containsMouse ? Palette.cardHover : Palette.card
                            border.width: 1
                            border.color: Palette.border
                            Icon {
                                anchors.centerIn: parent
                                name: "delete"
                                size: 14
                                color: delMouse.containsMouse ? Palette.text : Palette.muted
                            }
                            MouseArea {
                                id: delMouse
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    setter.forBind = modelData.bind;
                                    setter.command = ["python3", root.script, "remove", modelData.bind];
                                    setter.running = true;
                                }
                            }
                        }
                    }
                }
            }
        }
    }

    Text {
        visible: root.binds.length > 0 && root.shown.length === 0
        text: "No shortcut matches \"" + keybindSearchInput.text + "\""
        font.family: "Inter"
        font.pixelSize: 12
        color: Palette.muted
    }
}
