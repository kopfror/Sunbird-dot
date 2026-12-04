import QtQuick 2.15
import QtQuick.Layouts
import QtQuick.Dialogs
import Quickshell
import Quickshell.Io
import qs.config
import qs.services
import "../components"
import "../../assistant/markdown.js" as Md

ColumnLayout {
    id: root
    spacing: 16
    Layout.fillWidth: true

    property var settings: null
    property bool confirmDeleteChats: false
    property bool confirmForgetAll: false

    readonly property var providerIds: ["ollama", "openai", "anthropic", "claude"]
    readonly property var providerLabels: [
        "On this computer (Ollama)",
        "OpenAI-compatible",
        "Claude (API key)",
        "Claude (your subscription)"
    ]
    readonly property var learnProviderIds: ["", "ollama", "openai", "anthropic", "claude"]
    readonly property var learnProviderLabels: [
        "Same as chat",
        "On this computer (Ollama)",
        "OpenAI-compatible",
        "Claude (API key)",
        "Claude (your subscription)"
    ]
    readonly property var blackboxDayValues: [7, 14, 30, 90, 0]   // 0 = never delete
    readonly property var blackboxDayLabels: ["7 days", "14 days", "30 days", "90 days", "Never"]
    // 0 = "Auto": the biggest size that keeps the model fully on the graphics card
    // with 300 MB spare, at most 5.7 GB used (scripts/assistant.py calibrate; saved as the real number)
    readonly property var contextSizeValues: [0, 16384, 32768, 49152, 65536, 131072]
    readonly property var contextSizeLabels: ["Auto", "16k", "32k", "48k", "64k", "128k"]
    readonly property var keepLoadedValues: [0, 5, 30, 120]
    readonly property var keepLoadedLabels: ["Off", "5 min", "30 min", "2 hr"]

    function commitBaseUrl(rawUrl) {
        const clean = (rawUrl || "").trim().replace(/\/+$/, "");
        const current = (Assistant.baseUrl || "").trim().replace(/\/+$/, "");
        if (clean === current && clean !== "")
            return;
        Assistant.setBaseUrl(rawUrl);
        if (!Assistant.modelsLoading)
            Assistant.refreshModels();
    }

    function commitManualModel(rawModel) {
        const clean = (rawModel || "").trim();
        if (clean === Assistant.model)
            return;
        Assistant.setModel(clean);
    }

    function commitLearnModel(rawModel) {
        const clean = (rawModel || "").trim();
        if (clean === (Config.assistant.learnModel || ""))
            return;
        Config.set("assistant.learnModel", clean);
    }

    function expandHome(path) {
        const clean = (path || "~/Notes").trim() || "~/Notes";
        if (clean === "~")
            return Paths.home;
        if (clean.startsWith("~/"))
            return Paths.home + clean.slice(1);
        return clean;
    }

    function shortenHome(path) {
        const clean = (path || "").trim().replace(/\/+$/, "");
        if (!clean)
            return "~/Notes";
        if (Paths.home && clean === Paths.home)
            return "~";
        if (Paths.home && clean.startsWith(Paths.home + "/"))
            return "~" + clean.slice(Paths.home.length);
        return clean;
    }

    function commitNotesVaultDir(rawDir) {
        const clean = root.shortenHome(rawDir);
        if (clean === (Config.notes.vaultDir || "~/Notes"))
            return;
        Config.set("notes.vaultDir", clean);
    }

    FolderDialog {
        id: notesFolderDialog
        title: "Choose notes folder"
        currentFolder: "file://" + root.expandHome(Config.notes.vaultDir)
        onAccepted: root.commitNotesVaultDir(Paths.toLocal(selectedFolder.toString()))
    }

    function submitKey() {
        const k = keyInput.text.trim();
        if (!k)
            return;
        Assistant.saveKey(k);
        keyInput.text = "";
        keyInput.focus = false;
    }

    Component.onCompleted: {
        Assistant.refreshTeamModels();
        Assistant.mcpStatus();
        Assistant.claudeStatus();
        Assistant.claudeAccountsRefresh();
        Assistant.refreshChats();
        Assistant.refreshMemory();
        if (!Assistant.modelsLoading && (Assistant.provider === "ollama" || Assistant.models.length === 0))
            Assistant.refreshModels();
    }

    Text {
        text: "Blue Line"
        font.family: "Inter"
        font.pixelSize: 16
        font.weight: Font.DemiBold
        color: Palette.text
        Layout.bottomMargin: 4
    }

    // ── General ──────────────────────────────────────────────────────────────
    SectionLabel {
        text: "General"
    }

    Card {
        SettingRow {
            icon: "auto_awesome"
            title: "Enable the assistant"
            description: "Turn on Blue Line, the AI assistant: the chat panel and the Blue Line app"
            Toggle {
                checked: Assistant.enabled
                onToggled: function(c) {
                    Assistant.setEnabled(c);
                }
            }
        }

        SettingRow {
            icon: "handyman"
            title: "Let the assistant act on this computer"
            description: "It always asks before changing anything."
            showDivider: true
            Toggle {
                checked: Config.assistant.tools
                onToggled: function(c) {
                    Config.set("assistant.tools", c);
                }
            }
        }

        SettingRow {
            icon: "hub"
            title: "Provider"
            description: "Where answers come from"
            showDivider: true

            Dropdown {
                options: root.providerLabels
                currentIndex: Math.max(0, root.providerIds.indexOf(Assistant.provider))
                onSelected: function(idx) {
                    if (idx >= 0 && idx < root.providerIds.length)
                        Assistant.setProvider(root.providerIds[idx]);
                }
            }
        }

        SettingRow {
            visible: Assistant.provider === "claude"
            icon: Assistant.claudeState.loggedIn ? "verified_user" : "login"
            title: "Claude subscription"
            description: !Assistant.claudeState.installed
                ? "The Claude program was not found: install the Claude app first."
                : Assistant.claudeState.loggedIn
                ? "Signed in" + (Assistant.claudeState.account ? " as " + Assistant.claudeState.account : "") + ". Answers use your Claude plan, no key needed. Pictures are not seen in this mode yet."
                : "Uses your Claude plan instead of a key. Press Sign in: a window opens, sign in with your Claude account in the browser, then come back."
            showDivider: true

            SmallButton {
                visible: Assistant.claudeState.installed && !Assistant.claudeState.loggedIn
                label: "Sign in"
                primary: true
                onClicked: Assistant.claudeLogin()
            }

            SmallButton {
                visible: Assistant.claudeState.loggedIn
                label: "Check again"
                onClicked: { Assistant.claudeStatus(); Assistant.claudeAccountsRefresh(); }
            }
        }

        // More than one Claude subscription: each one here, the one in use marked; Use switches Blue Line to it
        Repeater {
            model: Assistant.provider === "claude" && Assistant.claudeState.installed ? Assistant.claudeAccounts : []

            SettingRow {
                id: accRow
                required property var modelData
                readonly property bool inUse: (Config.assistant.claudeAccount || "") === modelData.id
                icon: inUse ? "radio_button_checked" : "radio_button_unchecked"
                title: modelData.loggedIn ? (modelData.account || "Claude account") : "Not signed in yet"
                description: (modelData.id === "" ? "This computer's usual Claude sign-in" : "Another subscription")
                    + (modelData.plan ? " · " + modelData.plan + " plan" : "")
                    + (inUse ? " · Blue Line uses this one" : "")
                showDivider: true

                RowLayout {
                    spacing: 8

                    SmallButton {
                        visible: !accRow.inUse && accRow.modelData.loggedIn
                        label: "Use"
                        primary: true
                        onClicked: Assistant.claudeUse(accRow.modelData.id)
                    }

                    SmallButton {
                        visible: !accRow.modelData.loggedIn
                        label: "Sign in"
                        primary: true
                        onClicked: Assistant.claudeLogin(accRow.modelData.id)
                    }

                    SmallButton {
                        visible: accRow.modelData.id !== ""
                        label: "Remove"
                        onClicked: Assistant.claudeRemove(accRow.modelData.id)
                    }
                }
            }
        }

        SettingRow {
            visible: Assistant.provider === "claude" && Assistant.claudeState.installed
            icon: "person_add"
            title: "Add another Claude subscription"
            description: "A window opens: sign in with the other Claude account in the browser. Then press Use next to it to switch Blue Line to that subscription, and back whenever you like."
            showDivider: true

            SmallButton {
                label: "Add"
                onClicked: Assistant.claudeLogin("new")
            }
        }

        SettingRow {
            visible: Assistant.provider === "ollama" || Assistant.provider === "openai"
            icon: "dns"
            title: "Server URL"
            description: Assistant.provider === "ollama"
                ? "Address of the Ollama server on this computer or network"
                : "Base address ending in /v1 (OpenAI, OpenRouter, Groq, LM Studio, …)"
            showDivider: true

            Rectangle {
                Layout.preferredWidth: 260
                implicitHeight: 32
                radius: 10
                color: urlInput.activeFocus ? Palette.cardHover : Palette.page
                border.width: 1
                border.color: urlInput.activeFocus ? Palette.borderFocus : Palette.borderStrong

                Text {
                    anchors.left: parent.left
                    anchors.leftMargin: 10
                    anchors.verticalCenter: parent.verticalCenter
                    visible: urlInput.text === ""
                    text: Assistant.provider === "ollama" ? "http://localhost:11434" : "https://api.openai.com/v1"
                    font.family: "JetBrainsMono Nerd Font"
                    font.pixelSize: 11
                    color: Palette.dim
                }

                TextInput {
                    id: urlInput
                    anchors.fill: parent
                    anchors.leftMargin: 10
                    anchors.rightMargin: 10
                    verticalAlignment: TextInput.AlignVCenter
                    font.family: "JetBrainsMono Nerd Font"
                    font.pixelSize: 11
                    color: Palette.text
                    selectionColor: Palette.accent
                    selectedTextColor: Palette.accentText
                    selectByMouse: true
                    clip: true

                    Component.onCompleted: text = Assistant.baseUrl

                    Binding on text {
                        value: Assistant.baseUrl
                        when: !urlInput.activeFocus
                    }

                    onAccepted: {
                        root.commitBaseUrl(urlInput.text);
                        urlInput.focus = false;
                    }
                    onActiveFocusChanged: {
                        if (!activeFocus)
                            root.commitBaseUrl(urlInput.text);
                    }
                    Keys.onEscapePressed: function(event) {
                        urlInput.text = Assistant.baseUrl;
                        urlInput.focus = false;
                        event.accepted = true;
                    }
                }
            }
        }
    }

    // ── On the screen (modules/assistant/Companion.qml) ──────────────────────
    SectionLabel {
        text: "On the screen"
        Layout.topMargin: 4
    }

    Card {
        SettingRow {
            icon: "smart_toy"
            title: "Blue Line by the pointer"
            description: "A small character that lives by the mouse pointer and answers in bubbles; it shows what it is doing and asks before it changes anything. Super+B opens a box beside the pointer to ask it."
            showDivider: true

            Segmented {
                options: ["On", "Off"]
                currentIndex: Config.assistant.companion === "off" ? 1 : 0
                onSelected: function(idx) {
                    Config.set("assistant.companion", idx === 1 ? "off" : "always");
                }
            }
        }

        SettingRow {
            visible: Config.assistant.companion !== "off"
            icon: "aspect_ratio"
            title: "Size"
            description: "Cursor makes it a tiny figure that rides with the pointer."
            showDivider: true

            Segmented {
                options: ["Default", "Small", "Cursor"]
                currentIndex: Math.max(0, ["default", "small", "cursor"].indexOf(Config.assistant.companionSize))
                onSelected: function(idx) {
                    Config.set("assistant.companionSize", ["default", "small", "cursor"][idx]);
                }
            }
        }

        SettingRow {
            visible: Config.assistant.companion !== "off"
            icon: "volume_up"
            title: "Little sounds"
            description: "Soft blips while it types, works and finishes."
            showDivider: true

            Toggle {
                checked: Config.assistant.companionSound !== false
                onToggled: function(c) {
                    Config.set("assistant.companionSound", c);
                }
            }
        }

        SettingRow {
            visible: Config.assistant.companion !== "off"
            icon: "hearing"
            title: "Call it by name"
            description: "Say \u201cBlue Line\u201d and it listens (or press Super+Alt+B), then answers. Hearing stays on this computer. Needs a one-time setup: scripts/blueline-hearing-setup.sh"
            showDivider: true

            Toggle {
                checked: Config.assistant.wakeWord === true
                onToggled: function(c) {
                    Config.set("assistant.wakeWord", c);
                }
            }
        }

        SettingRow {
            visible: Config.assistant.companion !== "off"
            icon: "record_voice_over"
            title: "Speak answers"
            description: Config.assistant.voiceEngine === "voxtral"
                ? "Its voice: Voxtral by Mistral, on your graphics card (about 3 to 4.3 GB while it talks), Arabic and English. Free for personal use only (CC BY-NC). Needs a one-time setup: scripts/blueline-voice-setup.sh"
                : "Its voice comes from VoiceStudio, a separate free app you install and open yourself (github.com/debpalash/VoiceStudio). Its voice models have their own licences, which you accept inside VoiceStudio."
            showDivider: true

            Toggle {
                checked: Config.assistant.companionVoice === true
                onToggled: function(c) {
                    Config.set("assistant.companionVoice", c);
                }
            }
        }

        SettingRow {
            visible: Config.assistant.companion !== "off" && Config.assistant.companionVoice === true
            icon: "graphic_eq"
            title: "Spoken by"
            description: "VoiceStudio: any voice you made in it (cloned or designed). Voxtral: Sunbird's own, needs its setup script."
            showDivider: true

            Segmented {
                options: ["VoiceStudio", "Voxtral"]
                currentIndex: Config.assistant.voiceEngine === "voxtral" ? 1 : 0
                onSelected: function(idx) {
                    Config.set("assistant.voiceEngine", idx === 1 ? "voxtral" : "voicestudio");
                }
            }
        }

        SettingRow {
            id: vsVoiceRow
            visible: Config.assistant.companion !== "off" && Config.assistant.companionVoice === true
                && Config.assistant.voiceEngine !== "voxtral"
            icon: "voice_selection"
            title: "VoiceStudio voice"
            property var voices: []
            property bool reachable: true
            description: !reachable ? "VoiceStudio isn't open. Open it, then press Check again."
                : voices.length === 0 ? "No voices yet: make one in VoiceStudio (Clone or Design), then press Check again."
                : "The voices you made in VoiceStudio."
            showDivider: true
            onVisibleChanged: if (visible) vsVoicesProc.running = true

            Process {
                id: vsVoicesProc
                command: ["python3", Quickshell.shellDir + "/scripts/blueline-voicestudio.py", "voices"]
                stdout: StdioCollector {
                    onStreamFinished: {
                        try {
                            const d = JSON.parse(this.text.trim());
                            vsVoiceRow.reachable = !!d.ok;
                            vsVoiceRow.voices = d.list || [];
                        } catch (e) {}
                    }
                }
            }

            RowLayout {
                spacing: 8

                Dropdown {
                    visible: vsVoiceRow.voices.length > 0
                    options: vsVoiceRow.voices.map(v => v.name)
                    currentIndex: Math.max(0, vsVoiceRow.voices.findIndex(v => v.id === Config.assistant.voiceStudioVoice))
                    onSelected: function(idx) {
                        Config.set("assistant.voiceStudioVoice", vsVoiceRow.voices[idx].id);
                    }
                }

                SmallButton {
                    label: "Check again"
                    onClicked: vsVoicesProc.running = true
                }
            }
        }

        SettingRow {
            visible: Config.assistant.companion !== "off" && Config.assistant.companionVoice === true
                && Config.assistant.voiceEngine === "voxtral"
            icon: "high_quality"
            title: "Voice quality"
            description: "Best: compressed only half way, about 4.3 GB of graphics memory while it talks. Lighter: about 2.9 GB, a little hiss. Best switches to Lighter by itself when there is no room."
            showDivider: true

            Segmented {
                options: ["Best", "Lighter"]
                currentIndex: Config.assistant.voiceQuality === "standard" ? 1 : 0
                onSelected: function(idx) {
                    Config.set("assistant.voiceQuality", idx === 1 ? "standard" : "high");
                }
            }
        }

        SettingRow {
            visible: Config.assistant.companion !== "off" && Config.assistant.companionVoice === true
                && Config.assistant.voiceEngine === "voxtral"
            icon: "voice_selection"
            title: "English voice"
            description: "Arabic answers use the Arabic voice."
            showDivider: true

            Dropdown {
                readonly property var ids: ["neutral_female", "neutral_male", "casual_female", "casual_male", "cheerful_female"]
                options: ["Calm woman", "Calm man", "Relaxed woman", "Relaxed man", "Cheerful woman"]
                currentIndex: Math.max(0, ids.indexOf(Config.assistant.voiceEn))
                onSelected: function(idx) {
                    Config.set("assistant.voiceEn", ids[idx]);
                }
            }
        }
    }

    // ── Ollama Status (only when provider is ollama) ─────────────────────────
    SectionLabel {
        visible: Assistant.provider === "ollama"
        text: "Ollama on this computer"
        Layout.topMargin: 4
    }

    Card {
        visible: Assistant.provider === "ollama"

        SettingRow {
            icon: "memory"
            title: "Local server status"
            description: Assistant.ollamaRunning
                ? "Ollama is running and ready"
                : "Ollama is not answering yet"

            RowLayout {
                spacing: 10

                RowLayout {
                    spacing: 6

                    Rectangle {
                        implicitWidth: 8
                        implicitHeight: 8
                        radius: 4
                        color: Assistant.ollamaRunning ? "#8fd694" : "#f2c56b"
                    }

                    Text {
                        text: Assistant.ollamaRunning ? "Running" : "Not running"
                        font.family: "Inter"
                        font.pixelSize: 12
                        font.weight: Font.Medium
                        color: Assistant.ollamaRunning ? "#8fd694" : Palette.muted
                    }
                }

                Rectangle {
                    implicitWidth: checkOllamaRow.implicitWidth + 18
                    implicitHeight: 30
                    radius: 10
                    opacity: Assistant.modelsLoading ? 0.5 : 1.0
                    color: checkOllamaArea.containsMouse && !Assistant.modelsLoading
                        ? Palette.cardHover
                        : Palette.page
                    border.width: 1
                    border.color: Palette.borderStrong

                    RowLayout {
                        id: checkOllamaRow
                        anchors.centerIn: parent
                        spacing: 5

                        Icon {
                            name: "refresh"
                            size: 14
                            color: Palette.text
                        }

                        Text {
                            text: Assistant.modelsLoading ? "Checking…" : "Check"
                            font.family: "Inter"
                            font.pixelSize: 12
                            color: Palette.text
                        }
                    }

                    MouseArea {
                        id: checkOllamaArea
                        anchors.fill: parent
                        hoverEnabled: true
                        enabled: !Assistant.modelsLoading
                        cursorShape: Qt.PointingHandCursor
                        onClicked: Assistant.refreshModels()
                    }
                }
            }
        }

        Rectangle {
            Layout.fillWidth: true
            implicitHeight: 1
            color: Palette.border
        }

        ColumnLayout {
            Layout.fillWidth: true
            Layout.margins: 16
            spacing: 6

            Text {
                Layout.fillWidth: true
                wrapMode: Text.Wrap
                text: "Start it with: systemctl enable --now ollama"
                font.family: "JetBrainsMono Nerd Font"
                font.pixelSize: 11
                color: Palette.muted
            }

            Text {
                Layout.fillWidth: true
                wrapMode: Text.Wrap
                text: "Get a model with: ollama pull <name>"
                font.family: "JetBrainsMono Nerd Font"
                font.pixelSize: 11
                color: Palette.muted
            }
        }
    }

    // ── API Key (only when needsKey) ─────────────────────────────────────────
    SectionLabel {
        visible: Assistant.needsKey
        text: "API key"
        Layout.topMargin: 4
    }

    Card {
        visible: Assistant.needsKey

        SettingRow {
            icon: "key"
            title: Assistant.provider === "anthropic" ? "Claude API key" : "API key"
            description: Assistant.hasKey
                ? "Stored privately in ~/.local/share/sunbird/keys"
                : "Kept private on disk and never shown again"

            // When hasKey is true: show "Key saved" + Remove button
            RowLayout {
                visible: Assistant.hasKey
                spacing: 10

                Rectangle {
                    implicitWidth: savedRow.implicitWidth + 18
                    implicitHeight: 28
                    radius: 8
                    color: Palette.badgeBg
                    border.width: 1
                    border.color: Palette.borderStrong

                    RowLayout {
                        id: savedRow
                        anchors.centerIn: parent
                        spacing: 6

                        Icon {
                            name: "check_circle"
                            size: 14
                            color: "#8fd694"
                        }

                        Text {
                            text: "Key saved"
                            font.family: "Inter"
                            font.pixelSize: 12
                            font.weight: Font.Medium
                            color: Palette.text
                        }
                    }
                }

                Rectangle {
                    implicitWidth: removeKeyText.implicitWidth + 22
                    implicitHeight: 30
                    radius: 10
                    color: removeKeyArea.containsMouse ? Palette.cardHover : Palette.page
                    border.width: 1
                    border.color: Palette.borderStrong

                    Text {
                        id: removeKeyText
                        anchors.centerIn: parent
                        text: "Remove"
                        font.family: "Inter"
                        font.pixelSize: 12
                        color: Palette.text
                    }

                    MouseArea {
                        id: removeKeyArea
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: Assistant.removeKey()
                    }
                }
            }

            // When hasKey is false: write-only password field + Save button
            RowLayout {
                visible: !Assistant.hasKey
                spacing: 8

                Rectangle {
                    Layout.preferredWidth: 220
                    implicitHeight: 32
                    radius: 10
                    color: keyInput.activeFocus ? Palette.cardHover : Palette.page
                    border.width: 1
                    border.color: keyInput.activeFocus ? Palette.borderFocus : Palette.borderStrong

                    Text {
                        anchors.left: parent.left
                        anchors.leftMargin: 10
                        anchors.verticalCenter: parent.verticalCenter
                        visible: keyInput.text === ""
                        text: "Paste API key…"
                        font.family: "Inter"
                        font.pixelSize: 12
                        color: Palette.dim
                    }

                    TextInput {
                        id: keyInput
                        anchors.fill: parent
                        anchors.leftMargin: 10
                        anchors.rightMargin: 10
                        verticalAlignment: TextInput.AlignVCenter
                        echoMode: TextInput.Password
                        passwordCharacter: "•"
                        font.family: "JetBrainsMono Nerd Font"
                        font.pixelSize: 12
                        color: Palette.text
                        selectionColor: Palette.accent
                        selectedTextColor: Palette.accentText
                        selectByMouse: true
                        clip: true

                        onAccepted: root.submitKey()
                        Keys.onEscapePressed: function(event) {
                            keyInput.text = "";
                            keyInput.focus = false;
                            event.accepted = true;
                        }
                    }
                }

                Rectangle {
                    readonly property bool canSaveKey: keyInput.text.trim().length > 0
                    implicitWidth: saveKeyText.implicitWidth + 24
                    implicitHeight: 32
                    radius: 10
                    opacity: canSaveKey ? 1.0 : 0.4
                    color: saveKeyArea.containsMouse && canSaveKey ? Palette.buttonHover : Palette.accent

                    Text {
                        id: saveKeyText
                        anchors.centerIn: parent
                        text: "Save"
                        font.family: "Inter"
                        font.pixelSize: 12
                        font.weight: Font.DemiBold
                        color: Palette.accentText
                    }

                    MouseArea {
                        id: saveKeyArea
                        anchors.fill: parent
                        hoverEnabled: true
                        enabled: parent.canSaveKey
                        cursorShape: parent.canSaveKey ? Qt.PointingHandCursor : Qt.ArrowCursor
                        onClicked: root.submitKey()
                    }
                }
            }
        }
    }

    // ── Model ────────────────────────────────────────────────────────────────
    SectionLabel {
        text: "Model"
        Layout.topMargin: 4
    }

    Card {
        SettingRow {
            icon: "psychology"
            title: "Model"
            description: "Pick from available models reported by the provider"

            RowLayout {
                spacing: 8

                Dropdown {
                    id: modelDropdown
                    readonly property var list: Assistant.models || []
                    readonly property bool hasList: list.length > 0
                    readonly property bool currentInList: hasList && list.indexOf(Assistant.model) >= 0

                    enabled: hasList
                    opacity: hasList ? 1.0 : 0.55
                    options: {
                        if (!hasList)
                            return [Assistant.modelsLoading ? "Loading models…" : "No models found"];
                        if (currentInList)
                            return list;
                        const head = Assistant.model ? Assistant.model : "Choose a model…";
                        return [head].concat(list);
                    }
                    currentIndex: {
                        if (!hasList)
                            return 0;
                        if (currentInList)
                            return list.indexOf(Assistant.model);
                        return 0;
                    }
                    onSelected: function(idx) {
                        if (!hasList)
                            return;
                        if (currentInList) {
                            Assistant.setModel(list[idx]);
                        } else if (idx > 0) {
                            Assistant.setModel(list[idx - 1]);
                        }
                    }
                }

                Rectangle {
                    implicitWidth: 32
                    implicitHeight: 32
                    radius: 10
                    opacity: Assistant.modelsLoading ? 0.5 : 1.0
                    color: refreshModelsArea.containsMouse && !Assistant.modelsLoading
                        ? Palette.cardHover
                        : Palette.page
                    border.width: 1
                    border.color: Palette.borderStrong

                    Icon {
                        anchors.centerIn: parent
                        name: "refresh"
                        size: 16
                        color: Palette.text
                    }

                    MouseArea {
                        id: refreshModelsArea
                        anchors.fill: parent
                        hoverEnabled: true
                        enabled: !Assistant.modelsLoading
                        cursorShape: Qt.PointingHandCursor
                        onClicked: Assistant.refreshModels()
                    }
                }
            }
        }

        SettingRow {
            icon: "edit"
            title: "Type model name"
            description: "Enter any model name directly and press Enter"
            showDivider: true

            Rectangle {
                Layout.preferredWidth: 240
                implicitHeight: 32
                radius: 10
                color: manualModelInput.activeFocus ? Palette.cardHover : Palette.page
                border.width: 1
                border.color: manualModelInput.activeFocus ? Palette.borderFocus : Palette.borderStrong

                Text {
                    anchors.left: parent.left
                    anchors.leftMargin: 10
                    anchors.verticalCenter: parent.verticalCenter
                    visible: manualModelInput.text === ""
                    text: Assistant.provider === "ollama"
                        ? "e.g. llama3.2"
                        : Assistant.provider === "anthropic"
                            ? "e.g. claude-sonnet-4-5"
                            : "e.g. gpt-4o-mini"
                    font.family: "JetBrainsMono Nerd Font"
                    font.pixelSize: 11
                    color: Palette.dim
                }

                TextInput {
                    id: manualModelInput
                    anchors.fill: parent
                    anchors.leftMargin: 10
                    anchors.rightMargin: 10
                    verticalAlignment: TextInput.AlignVCenter
                    font.family: "JetBrainsMono Nerd Font"
                    font.pixelSize: 11
                    color: Palette.text
                    selectionColor: Palette.accent
                    selectedTextColor: Palette.accentText
                    selectByMouse: true
                    clip: true

                    Component.onCompleted: text = Assistant.model

                    Binding on text {
                        value: Assistant.model
                        when: !manualModelInput.activeFocus
                    }

                    onAccepted: {
                        root.commitManualModel(manualModelInput.text);
                        manualModelInput.focus = false;
                    }
                    onActiveFocusChanged: {
                        if (!activeFocus)
                            root.commitManualModel(manualModelInput.text);
                    }
                    Keys.onEscapePressed: function(event) {
                        manualModelInput.text = Assistant.model;
                        manualModelInput.focus = false;
                        event.accepted = true;
                    }
                }
            }
        }
    }

    // ── Tasks ────────────────────────────────────────────────────────────────
    // Things Blue Line does on its own: every morning, every day at a time, or
    // once. Shown in a see-through box under the bar (modules/assistant/Tasks.qml).
    readonly property var taskWhenIds: ["daily", "once"]
    readonly property var taskWhenLabels: ["Every day at", "Once at"]
    property int newTaskWhen: 0

    function _todayStr() {
        const d = new Date();
        return d.getFullYear() + "-" + String(d.getMonth() + 1).padStart(2, "0") + "-" + String(d.getDate()).padStart(2, "0");
    }

    function taskWhenText(t) {
        if (t.when === "morning")
            return "Every morning (the first time you use the computer)";
        if (t.when === "daily")
            return "Every day at " + t.time;
        return "Once: " + t.date + " at " + t.time + " (removed after it runs)";
    }

    function addTask() {
        const prompt = newTaskPrompt.text.trim();
        const when = root.taskWhenIds[root.newTaskWhen];
        const time = newTaskTime.text.trim();
        const date = newTaskDate.text.trim() || root._todayStr();
        if (!prompt)
            return;
        if (!/^\d{1,2}:\d{2}$/.test(time))
            return;
        if (when === "once" && !/^\d{4}-\d{2}-\d{2}$/.test(date))
            return;
        const list = (Config.assistant.tasks || []).slice();
        list.push({ id: "t" + Date.now(), prompt: prompt, when: when, time: time,
                    date: when === "once" ? date : "", enabled: true, lastRun: "", lastAsked: "", done: false });
        Config.set("assistant.tasks", list);
        newTaskPrompt.text = "";
    }

    function setTask(id, fields) {
        Config.set("assistant.tasks", (Config.assistant.tasks || []).map(t => t.id === id ? Object.assign({}, t, fields) : t));
    }

    function removeTask(id) {
        Config.set("assistant.tasks", (Config.assistant.tasks || []).filter(t => t.id !== id));
    }

    SectionLabel {
        text: "Tasks"
        Layout.topMargin: 4
    }

    Card {
        SettingRow {
            icon: "schedule"
            title: "Blue Line's tasks"
            description: "Things it does on its own: every day at a time, or once at a date and time (a one-time task is removed after it runs). The answer shows in a see-through box under the bar. If the computer was off or locked at that time, it asks whether to do it now. You can also just ask it: \"every day at 9 pm, summarise my notes\"."
        }

        Repeater {
            model: Config.assistant.tasks || []

            SettingRow {
                id: taskRow
                required property var modelData
                icon: modelData.when === "morning" ? "wb_twilight" : "schedule"
                title: modelData.prompt
                description: root.taskWhenText(modelData)
                showDivider: true

                RowLayout {
                    spacing: 10

                    Toggle {
                        checked: taskRow.modelData.enabled !== false
                        onToggled: function(c) {
                            root.setTask(taskRow.modelData.id, { enabled: c });
                        }
                    }

                    Rectangle {
                        implicitWidth: delTaskText.implicitWidth + 22
                        implicitHeight: 30
                        radius: 10
                        color: delTaskArea.containsMouse ? Palette.cardHover : Palette.page
                        border.width: 1
                        border.color: Palette.borderStrong

                        Text {
                            id: delTaskText
                            anchors.centerIn: parent
                            text: "Remove"
                            font.family: "Inter"
                            font.pixelSize: 12
                            color: Palette.text
                        }

                        MouseArea {
                            id: delTaskArea
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: root.removeTask(taskRow.modelData.id)
                        }
                    }
                }
            }
        }

        // Add a task
        ColumnLayout {
            Layout.fillWidth: true
            Layout.leftMargin: 16
            Layout.rightMargin: 16
            Layout.topMargin: 6
            Layout.bottomMargin: 14
            spacing: 8

            Text {
                text: "New task"
                font.family: "Inter"
                font.pixelSize: 13
                font.weight: Font.Medium
                color: Palette.text
            }

            Rectangle {
                Layout.fillWidth: true
                implicitHeight: Math.max(56, newTaskPrompt.contentHeight + 20)
                radius: 10
                color: newTaskPrompt.activeFocus ? Palette.cardHover : Palette.page
                border.width: 1
                border.color: newTaskPrompt.activeFocus ? Palette.borderFocus : Palette.borderStrong

                Text {
                    anchors.fill: parent
                    anchors.margins: 10
                    visible: newTaskPrompt.text === "" && !newTaskPrompt.activeFocus
                    text: "What should Blue Line do? For example: tell me the weather in Bethlehem, my reminders for today, and one short hadith."
                    wrapMode: Text.Wrap
                    font.family: "Inter"
                    font.pixelSize: 12
                    color: Palette.dim
                }

                TextEdit {
                    id: newTaskPrompt
                    anchors.fill: parent
                    anchors.margins: 10
                    wrapMode: TextEdit.Wrap
                    selectByMouse: true
                    font.family: "Inter"
                    font.pixelSize: 12
                    color: Palette.text
                    selectionColor: Palette.accent
                    selectedTextColor: Palette.accentText
                }
            }

            RowLayout {
                spacing: 8

                Dropdown {
                    options: root.taskWhenLabels
                    currentIndex: root.newTaskWhen
                    onSelected: function(idx) {
                        root.newTaskWhen = idx;
                    }
                }

                Rectangle {
                    visible: root.newTaskWhen === 1
                    Layout.preferredWidth: 110
                    implicitHeight: 32
                    radius: 10
                    color: Palette.page
                    border.width: 1
                    border.color: newTaskDate.activeFocus ? Palette.borderFocus : Palette.borderStrong

                    TextInput {
                        id: newTaskDate
                        anchors.fill: parent
                        anchors.leftMargin: 10
                        verticalAlignment: TextInput.AlignVCenter
                        font.family: "JetBrainsMono Nerd Font"
                        font.pixelSize: 12
                        color: Palette.text
                        selectByMouse: true
                        Component.onCompleted: text = root._todayStr()
                    }
                }

                Rectangle {
                    Layout.preferredWidth: 70
                    implicitHeight: 32
                    radius: 10
                    color: Palette.page
                    border.width: 1
                    border.color: newTaskTime.activeFocus ? Palette.borderFocus : Palette.borderStrong

                    TextInput {
                        id: newTaskTime
                        anchors.fill: parent
                        anchors.leftMargin: 10
                        verticalAlignment: TextInput.AlignVCenter
                        font.family: "JetBrainsMono Nerd Font"
                        font.pixelSize: 12
                        color: Palette.text
                        selectByMouse: true
                        text: "09:00"
                        inputMask: "99:99"
                    }
                }

                Item { Layout.fillWidth: true }

                Rectangle {
                    readonly property bool canAdd: newTaskPrompt.text.trim().length > 0
                    implicitWidth: addTaskText.implicitWidth + 24
                    implicitHeight: 32
                    radius: 10
                    opacity: canAdd ? 1 : 0.4
                    color: addTaskArea.containsMouse && canAdd ? Palette.buttonHover : Palette.accent

                    Text {
                        id: addTaskText
                        anchors.centerIn: parent
                        text: "Add task"
                        font.family: "Inter"
                        font.pixelSize: 12
                        font.weight: Font.DemiBold
                        color: Palette.accentText
                    }

                    MouseArea {
                        id: addTaskArea
                        anchors.fill: parent
                        hoverEnabled: true
                        enabled: parent.canAdd
                        cursorShape: parent.canAdd ? Qt.PointingHandCursor : Qt.ArrowCursor
                        onClicked: root.addTask()
                    }
                }
            }
        }
    }

    // ── Team ─────────────────────────────────────────────────────────────────
    // Other models you already have; Blue Line (the manager) hands each task to
    // the one whose strengths fit it best. Nothing is downloaded.
    readonly property var teamChoices: (Assistant.teamModels || []).filter(t =>
        t.model !== Assistant.model && !(Assistant.team || []).some(m => m.model === t.model && m.provider === t.provider))
    property int teamPick: 0
    readonly property var useIds: ["", "screen", "code", "web", "reasoning", "writing"]
    readonly property var useLabels: ["Only when asked", "Using the screen", "Coding", "Web research", "Maths and logic", "Writing"]

    SectionLabel {
        text: "Team"
        Layout.topMargin: 4
    }

    Card {
        SettingRow {
            icon: "groups"
            title: "Blue Line's team"
            description: (Assistant.team || []).length
                ? "Blue Line hands each task to the model whose strengths fit it best, then answers you."
                : "Add models you already have (on this computer, or from a provider whose key is saved). Blue Line hands each task to the one best at it."
        }

        Repeater {
            model: Assistant.team || []

            SettingRow {
                id: memberRow
                required property var modelData
                required property int index
                icon: modelData.provider === "ollama" ? "computer" : "cloud"
                title: modelData.model
                description: "Good at (edit), and what it always does:"
                showDivider: true

                RowLayout {
                    spacing: 8

                    Dropdown {
                        options: root.useLabels
                        currentIndex: Math.max(0, root.useIds.indexOf(((memberRow.modelData.use || [])[0]) || ""))
                        onSelected: function(idx) {
                            Assistant.setTeammateUse(memberRow.index, root.useIds[idx]);
                        }
                    }

                    Rectangle {
                        Layout.preferredWidth: 170
                        implicitHeight: 32
                        radius: 10
                        color: strengthsInput.activeFocus ? Palette.cardHover : Palette.page
                        border.width: 1
                        border.color: strengthsInput.activeFocus ? Palette.borderFocus : Palette.borderStrong

                        TextInput {
                            id: strengthsInput
                            anchors.fill: parent
                            anchors.leftMargin: 10
                            anchors.rightMargin: 10
                            verticalAlignment: TextInput.AlignVCenter
                            font.family: "Inter"
                            font.pixelSize: 12
                            color: Palette.text
                            selectByMouse: true
                            clip: true
                            text: memberRow.modelData.strengths || ""
                            onEditingFinished: Assistant.setTeammateStrengths(memberRow.index, text)
                        }
                    }

                    Rectangle {
                        implicitWidth: removeMemberText.implicitWidth + 22
                        implicitHeight: 30
                        radius: 10
                        color: removeMemberArea.containsMouse ? Palette.cardHover : Palette.page
                        border.width: 1
                        border.color: Palette.borderStrong

                        Text {
                            id: removeMemberText
                            anchors.centerIn: parent
                            text: "Remove"
                            font.family: "Inter"
                            font.pixelSize: 12
                            color: Palette.text
                        }

                        MouseArea {
                            id: removeMemberArea
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: Assistant.removeTeammate(memberRow.index)
                        }
                    }
                }
            }
        }

        SettingRow {
            id: backupRow
            readonly property var choices: (Assistant.teamModels || []).filter(t => t.model !== Assistant.model)
            icon: "swap_horiz"
            title: "If it fails, try"
            description: "When the chat model cannot answer (offline, out of credit, a wrong name), this one answers instead."
            showDivider: true

            Dropdown {
                options: ["Nothing"].concat(backupRow.choices.map(t => t.label || t.model))
                currentIndex: {
                    const b = (Assistant.backup || [])[0];
                    if (!b)
                        return 0;
                    const i = backupRow.choices.findIndex(t => t.model === b.model && t.provider === b.provider);
                    return i + 1;
                }
                onSelected: function(idx) {
                    Assistant.setBackup(idx > 0 ? backupRow.choices[idx - 1] : null);
                }
            }
        }

        SettingRow {
            icon: "person_add"
            title: "Add a model"
            description: root.teamChoices.length
                ? "Its strengths are guessed from its name; you can change them."
                : "No other models yet: pull one with Ollama, or save a key for OpenAI or Claude above."
            showDivider: true

            RowLayout {
                visible: root.teamChoices.length > 0
                spacing: 8

                Dropdown {
                    options: root.teamChoices.map(t => t.model + (t.provider === "ollama" ? "" : t.provider === "anthropic" ? " · Claude" : t.provider === "claude" ? " · Claude plan" : " · API"))
                    currentIndex: Math.min(root.teamPick, Math.max(0, root.teamChoices.length - 1))
                    onSelected: function(idx) {
                        root.teamPick = idx;
                    }
                }

                Rectangle {
                    implicitWidth: addMemberText.implicitWidth + 24
                    implicitHeight: 32
                    radius: 10
                    color: addMemberArea.containsMouse ? Palette.buttonHover : Palette.accent

                    Text {
                        id: addMemberText
                        anchors.centerIn: parent
                        text: "Add"
                        font.family: "Inter"
                        font.pixelSize: 12
                        font.weight: Font.DemiBold
                        color: Palette.accentText
                    }

                    MouseArea {
                        id: addMemberArea
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            const c = root.teamChoices[Math.min(root.teamPick, root.teamChoices.length - 1)];
                            if (c) {
                                Assistant.addTeammate(c);
                                root.teamPick = 0;
                            }
                        }
                    }
                }
            }
        }
    }

    // ── Tool servers (MCP) ───────────────────────────────────────────────────
    // Ready-made tool servers: a command that starts one on this computer, or a
    // link to one online. Blue Line gets their tools (each call asks first
    // unless set to Auto).
    property string mcpError: ""

    component SmallButton: Rectangle {
        id: sb
        property string label: ""
        property bool primary: false
        signal clicked()
        implicitWidth: sbText.implicitWidth + 22
        implicitHeight: 30
        radius: 10
        color: primary ? (sbArea.containsMouse ? Palette.buttonHover : Palette.accent)
                       : (sbArea.containsMouse ? Palette.cardHover : Palette.page)
        border.width: primary ? 0 : 1
        border.color: Palette.borderStrong

        Text {
            id: sbText
            anchors.centerIn: parent
            text: sb.label
            font.family: "Inter"
            font.pixelSize: 12
            font.weight: sb.primary ? Font.DemiBold : Font.Normal
            color: sb.primary ? Palette.accentText : Palette.text
        }

        MouseArea {
            id: sbArea
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: sb.clicked()
        }
    }

    component FieldBox: Rectangle {
        property alias text: fbInput.text
        property string placeholder: ""
        property alias input: fbInput
        Layout.fillWidth: true
        implicitHeight: 32
        radius: 10
        color: fbInput.activeFocus ? Palette.cardHover : Palette.page
        border.width: 1
        border.color: fbInput.activeFocus ? Palette.borderFocus : Palette.borderStrong

        TextInput {
            id: fbInput
            anchors.fill: parent
            anchors.leftMargin: 10
            anchors.rightMargin: 10
            verticalAlignment: TextInput.AlignVCenter
            font.family: "Inter"
            font.pixelSize: 12
            color: Palette.text
            selectByMouse: true
            clip: true
        }

        Text {
            anchors.fill: parent
            anchors.leftMargin: 10
            verticalAlignment: Text.AlignVCenter
            visible: !fbInput.text && !fbInput.activeFocus
            text: parent.placeholder
            font.family: "Inter"
            font.pixelSize: 12
            color: Palette.muted
            elide: Text.ElideRight
        }
    }

    SectionLabel {
        text: "Tool servers"
        Layout.topMargin: 4
    }

    Card {
        SettingRow {
            icon: "extension"
            title: "Tool servers (MCP)"
            description: "Ready-made tools for Blue Line, made by others: a command that runs one on this computer, or a link to one online. Only add servers you trust."
        }

        Repeater {
            model: Assistant.mcpServers

            SettingRow {
                id: mcpRow
                required property var modelData
                required property int index
                readonly property var st: Assistant.mcpState[modelData.name]
                readonly property bool busy: Assistant.mcpBusy === modelData.name || Assistant.mcpBusy === "*"
                icon: modelData.url ? "cloud" : "terminal"
                title: modelData.name
                description: busy ? "Checking… (the first time can take a minute)"
                    : !st ? (modelData.url || modelData.command)
                    : st.unchecked ? "Not checked yet: press Check"
                    : st.ok ? st.tools.length + " tools: " + st.tools.slice(0, 6).join(", ") + (st.tools.length > 6 ? "…" : "")
                    : "Not working: " + st.error
                showDivider: true

                RowLayout {
                    spacing: 8

                    Segmented {
                        options: ["Ask first", "Auto"]
                        currentIndex: mcpRow.modelData.trust === "auto" ? 1 : 0
                        onSelected: function(idx) {
                            Assistant.setMcpServer(mcpRow.index, "trust", idx === 1 ? "auto" : "ask");
                        }
                    }

                    Toggle {
                        checked: mcpRow.modelData.enabled !== false
                        onToggled: function(c) {
                            Assistant.setMcpServer(mcpRow.index, "enabled", c);
                        }
                    }

                    SmallButton {
                        label: "Check"
                        onClicked: Assistant.refreshMcp(mcpRow.modelData.name)
                    }

                    SmallButton {
                        label: "Remove"
                        onClicked: Assistant.removeMcpServer(mcpRow.index)
                    }
                }
            }
        }

        SettingRow {
            icon: "add_circle"
            title: "Add a server"
            description: root.mcpError || "Name, then a command (e.g. npx -y @modelcontextprotocol/server-memory) or a link (https://…). Keys: NAME=value for a command, Header: value for a link (several: separate with ;)."
            showDivider: true
        }

        ColumnLayout {
            Layout.fillWidth: true
            Layout.leftMargin: 16
            Layout.rightMargin: 16
            Layout.bottomMargin: 14
            spacing: 8

            RowLayout {
                spacing: 8
                FieldBox {
                    id: mcpName
                    Layout.fillWidth: false
                    Layout.preferredWidth: 140
                    placeholder: "Name"
                }
                FieldBox {
                    id: mcpTarget
                    placeholder: "Command or link"
                }
            }

            RowLayout {
                spacing: 8
                FieldBox {
                    id: mcpExtra
                    placeholder: "Keys (optional), e.g. GITHUB_TOKEN=…"
                    input.echoMode: TextInput.PasswordEchoOnEdit
                }
                SmallButton {
                    label: "Add"
                    primary: true
                    onClicked: {
                        root.mcpError = Assistant.addMcpServer(mcpName.text, mcpTarget.text, mcpExtra.text.split(/\s*;\s*/).join("\n"));
                        if (!root.mcpError) {
                            mcpName.text = "";
                            mcpTarget.text = "";
                            mcpExtra.text = "";
                        }
                    }
                }
            }
        }
    }

    // ── Permissions ──────────────────────────────────────────────────────────
    SectionLabel {
        text: "Permissions"
        Layout.topMargin: 4
    }

    Card {
        ColumnLayout {
            Layout.fillWidth: true
            Layout.margins: 16
            spacing: 10

            RowLayout {
                Layout.fillWidth: true
                spacing: 10

                Icon {
                    name: "verified_user"
                    size: 18
                    color: Palette.muted
                }

                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 2

                    Text {
                        text: "Always allowed actions"
                        font.family: "Inter"
                        font.pixelSize: 14
                        font.weight: Font.Medium
                        color: Palette.text
                    }

                    Text {
                        text: "Actions you allowed to run without asking each time"
                        font.family: "Inter"
                        font.pixelSize: 12
                        color: Palette.muted
                        wrapMode: Text.Wrap
                        Layout.fillWidth: true
                    }
                }
            }

            Text {
                visible: Assistant.alwaysAllowedTools.length === 0
                Layout.fillWidth: true
                wrapMode: Text.Wrap
                text: "None yet. When the assistant asks to do something, you can choose \"Always allow\" in the chat."
                font.family: "Inter"
                font.pixelSize: 12
                color: Palette.dim
            }

            ColumnLayout {
                visible: Assistant.alwaysAllowedTools.length > 0
                Layout.fillWidth: true
                spacing: 6

                Repeater {
                    model: Assistant.alwaysAllowedTools

                    Rectangle {
                        id: permItem
                        required property string modelData

                        Layout.fillWidth: true
                        implicitHeight: permRow.implicitHeight + 12
                        radius: 8
                        color: Palette.page
                        border.width: 1
                        border.color: Palette.border

                        RowLayout {
                            id: permRow
                            anchors.left: parent.left
                            anchors.right: parent.right
                            anchors.verticalCenter: parent.verticalCenter
                            anchors.leftMargin: 10
                            anchors.rightMargin: 6
                            spacing: 8

                            Text {
                                Layout.fillWidth: true
                                Layout.minimumWidth: 0
                                text: Assistant.toolLabel(permItem.modelData)
                                textFormat: Text.PlainText
                                wrapMode: Text.Wrap
                                font.family: "Inter"
                                font.pixelSize: 12
                                color: Palette.text
                            }

                            Rectangle {
                                implicitWidth: 22
                                implicitHeight: 22
                                radius: 11
                                color: delPermArea.containsMouse ? Palette.cardHover : "transparent"

                                Icon {
                                    anchors.centerIn: parent
                                    name: "close"
                                    size: 14
                                    color: delPermArea.containsMouse ? "#e57373" : Palette.muted
                                }

                                MouseArea {
                                    id: delPermArea
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: Assistant.removeAlwaysAllow(permItem.modelData)
                                }
                            }
                        }
                    }
                }
            }
        }

        Rectangle {
            Layout.fillWidth: true
            implicitHeight: 1
            color: Palette.border
        }

        RowLayout {
            Layout.fillWidth: true
            Layout.margins: 14
            spacing: 10

            Icon {
                name: "shield"
                size: 16
                color: Palette.muted
                Layout.alignment: Qt.AlignTop
            }

            Text {
                Layout.fillWidth: true
                wrapMode: Text.Wrap
                text: "Commands and file or note changes always ask for your permission first."
                font.family: "Inter"
                font.pixelSize: 12
                color: Palette.muted
            }
        }
    }

    // ── Memory ───────────────────────────────────────────────────────────────
    SectionLabel {
        text: "Memory"
        Layout.topMargin: 4
    }

    Card {
        SettingRow {
            icon: "history"
            title: "Save chats"
            description: "Keep conversations on disk so you can reopen or search them later"

            Toggle {
                checked: Assistant.saveChats
                onToggled: function(c) {
                    Assistant.setSaveChats(c);
                }
            }
        }

        // Tools requirement note
        Rectangle {
            Layout.fillWidth: true
            implicitHeight: 1
            color: Palette.border
        }

        RowLayout {
            Layout.fillWidth: true
            Layout.leftMargin: 16
            Layout.rightMargin: 16
            Layout.topMargin: 10
            Layout.bottomMargin: 10
            spacing: 10

            Icon {
                name: Config.assistant.tools ? "info" : "warning"
                size: 16
                color: Config.assistant.tools ? Palette.muted : "#f2c56b"
                Layout.alignment: Qt.AlignTop
            }

            Text {
                Layout.fillWidth: true
                wrapMode: Text.Wrap
                text: Config.assistant.tools
                    ? "Memory and chat search work only while \"Let the assistant act on this computer\" is enabled."
                    : "Memory and chat search are currently inactive — turn on \"Let the assistant act on this computer\" above to use them."
                font.family: "Inter"
                font.pixelSize: 12
                color: Config.assistant.tools ? Palette.muted : "#f2c56b"
            }
        }

        // About you (USER.md)
        Rectangle {
            Layout.fillWidth: true
            implicitHeight: 1
            color: Palette.border
        }

        ColumnLayout {
            Layout.fillWidth: true
            Layout.margins: 16
            spacing: 10

            RowLayout {
                Layout.fillWidth: true
                spacing: 10

                Icon {
                    name: "person"
                    size: 18
                    color: Palette.muted
                }

                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 2

                    Text {
                        text: "About you"
                        font.family: "Inter"
                        font.pixelSize: 14
                        font.weight: Font.Medium
                        color: Palette.text
                    }

                    Text {
                        text: "Facts the assistant remembers about you (USER.md)"
                        font.family: "Inter"
                        font.pixelSize: 12
                        color: Palette.muted
                        wrapMode: Text.Wrap
                        Layout.fillWidth: true
                    }
                }

                Rectangle {
                    implicitWidth: userCountText.implicitWidth + 14
                    implicitHeight: 24
                    radius: 6
                    color: Palette.badgeBg
                    border.width: 1
                    border.color: Palette.borderStrong

                    Text {
                        id: userCountText
                        anchors.centerIn: parent
                        text: Assistant.userMemoryChars + "/" + Assistant.userMemoryLimit
                        font.family: "JetBrainsMono Nerd Font"
                        font.pixelSize: 11
                        color: Assistant.userMemoryChars > Assistant.userMemoryLimit * 0.9 ? "#f2c56b" : Palette.muted
                    }
                }

                Rectangle {
                    implicitWidth: editUserRow.implicitWidth + 18
                    implicitHeight: 28
                    radius: 8
                    color: editUserArea.containsMouse ? Palette.cardHover : Palette.page
                    border.width: 1
                    border.color: Palette.borderStrong

                    RowLayout {
                        id: editUserRow
                        anchors.centerIn: parent
                        spacing: 5

                        Icon {
                            name: "edit"
                            size: 13
                            color: Palette.text
                        }

                        Text {
                            text: "Edit"
                            font.family: "Inter"
                            font.pixelSize: 12
                            color: Palette.text
                        }
                    }

                    MouseArea {
                        id: editUserArea
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: Assistant.editMemoryFile("user")
                    }
                }
            }

            Text {
                visible: Assistant.userMemoryLines.length === 0
                Layout.fillWidth: true
                text: "Nothing remembered about you yet."
                font.family: "Inter"
                font.pixelSize: 12
                color: Palette.dim
            }

            ColumnLayout {
                visible: Assistant.userMemoryLines.length > 0
                Layout.fillWidth: true
                spacing: 6

                Repeater {
                    model: Assistant.userMemoryLines

                    Rectangle {
                        id: userLineItem
                        required property string modelData
                        required property int index
                        readonly property string cleanText: String(modelData || "").trim().replace(/^[-*•]\s+/, "")
                        readonly property bool rtl: Md.isRtl(cleanText)

                        Layout.fillWidth: true
                        implicitHeight: userLineRow.implicitHeight + 12
                        radius: 8
                        color: Palette.page
                        border.width: 1
                        border.color: Palette.border

                        RowLayout {
                            id: userLineRow
                            anchors.left: parent.left
                            anchors.right: parent.right
                            anchors.verticalCenter: parent.verticalCenter
                            anchors.leftMargin: 10
                            anchors.rightMargin: 6
                            spacing: 8

                            Text {
                                Layout.fillWidth: true
                                Layout.minimumWidth: 0
                                text: userLineItem.cleanText
                                textFormat: Text.PlainText
                                wrapMode: Text.Wrap
                                horizontalAlignment: userLineItem.rtl ? Text.AlignRight : Text.AlignLeft
                                font.family: "Inter"
                                font.pixelSize: 12
                                color: Palette.text
                            }

                            Rectangle {
                                implicitWidth: 22
                                implicitHeight: 22
                                radius: 11
                                color: delUserLineArea.containsMouse ? Palette.cardHover : "transparent"

                                Icon {
                                    anchors.centerIn: parent
                                    name: "close"
                                    size: 14
                                    color: delUserLineArea.containsMouse ? "#e57373" : Palette.muted
                                }

                                MouseArea {
                                    id: delUserLineArea
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: Assistant.removeMemoryLine("user", userLineItem.index)
                                }
                            }
                        }
                    }
                }
            }
        }

        // Assistant's notes (NOTES.md)
        Rectangle {
            Layout.fillWidth: true
            implicitHeight: 1
            color: Palette.border
        }

        ColumnLayout {
            Layout.fillWidth: true
            Layout.margins: 16
            spacing: 10

            RowLayout {
                Layout.fillWidth: true
                spacing: 10

                Icon {
                    name: "sticky_note_2"
                    size: 18
                    color: Palette.muted
                }

                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 2

                    Text {
                        text: "Blue Line's notes"
                        font.family: "Inter"
                        font.pixelSize: 14
                        font.weight: Font.Medium
                        color: Palette.text
                    }

                    Text {
                        text: "Things learned about this computer and how you like things done (NOTES.md)"
                        font.family: "Inter"
                        font.pixelSize: 12
                        color: Palette.muted
                        wrapMode: Text.Wrap
                        Layout.fillWidth: true
                    }
                }

                Rectangle {
                    implicitWidth: notesCountText.implicitWidth + 14
                    implicitHeight: 24
                    radius: 6
                    color: Palette.badgeBg
                    border.width: 1
                    border.color: Palette.borderStrong

                    Text {
                        id: notesCountText
                        anchors.centerIn: parent
                        text: Assistant.notesMemoryChars + "/" + Assistant.notesMemoryLimit
                        font.family: "JetBrainsMono Nerd Font"
                        font.pixelSize: 11
                        color: Assistant.notesMemoryChars > Assistant.notesMemoryLimit * 0.9 ? "#f2c56b" : Palette.muted
                    }
                }

                Rectangle {
                    implicitWidth: editNotesRow.implicitWidth + 18
                    implicitHeight: 28
                    radius: 8
                    color: editNotesArea.containsMouse ? Palette.cardHover : Palette.page
                    border.width: 1
                    border.color: Palette.borderStrong

                    RowLayout {
                        id: editNotesRow
                        anchors.centerIn: parent
                        spacing: 5

                        Icon {
                            name: "edit"
                            size: 13
                            color: Palette.text
                        }

                        Text {
                            text: "Edit"
                            font.family: "Inter"
                            font.pixelSize: 12
                            color: Palette.text
                        }
                    }

                    MouseArea {
                        id: editNotesArea
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: Assistant.editMemoryFile("notes")
                    }
                }
            }

            Text {
                visible: Assistant.notesMemoryLines.length === 0
                Layout.fillWidth: true
                text: "No notes saved yet."
                font.family: "Inter"
                font.pixelSize: 12
                color: Palette.dim
            }

            ColumnLayout {
                visible: Assistant.notesMemoryLines.length > 0
                Layout.fillWidth: true
                spacing: 6

                Repeater {
                    model: Assistant.notesMemoryLines

                    Rectangle {
                        id: notesLineItem
                        required property string modelData
                        required property int index
                        readonly property string cleanText: String(modelData || "").trim().replace(/^[-*•]\s+/, "")
                        readonly property bool rtl: Md.isRtl(cleanText)

                        Layout.fillWidth: true
                        implicitHeight: notesLineRow.implicitHeight + 12
                        radius: 8
                        color: Palette.page
                        border.width: 1
                        border.color: Palette.border

                        RowLayout {
                            id: notesLineRow
                            anchors.left: parent.left
                            anchors.right: parent.right
                            anchors.verticalCenter: parent.verticalCenter
                            anchors.leftMargin: 10
                            anchors.rightMargin: 6
                            spacing: 8

                            Text {
                                Layout.fillWidth: true
                                Layout.minimumWidth: 0
                                text: notesLineItem.cleanText
                                textFormat: Text.PlainText
                                wrapMode: Text.Wrap
                                horizontalAlignment: notesLineItem.rtl ? Text.AlignRight : Text.AlignLeft
                                font.family: "Inter"
                                font.pixelSize: 12
                                color: Palette.text
                            }

                            Rectangle {
                                implicitWidth: 22
                                implicitHeight: 22
                                radius: 11
                                color: delNotesLineArea.containsMouse ? Palette.cardHover : "transparent"

                                Icon {
                                    anchors.centerIn: parent
                                    name: "close"
                                    size: 14
                                    color: delNotesLineArea.containsMouse ? "#e57373" : Palette.muted
                                }

                                MouseArea {
                                    id: delNotesLineArea
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: Assistant.removeMemoryLine("notes", notesLineItem.index)
                                }
                            }
                        }
                    }
                }
            }
        }

        // Delete all chats (with confirmation)
        SettingRow {
            icon: "delete_sweep"
            title: "Delete all chats"
            description: {
                const n = (Assistant.chats || []).length;
                if (n === 0)
                    return "No saved chats";
                return n + (n === 1 ? " saved chat" : " saved chats") + " and their attached pictures";
            }
            showDivider: true

            RowLayout {
                spacing: 8

                Rectangle {
                    visible: !root.confirmDeleteChats
                    readonly property bool hasAny: (Assistant.chats || []).length > 0
                    implicitWidth: delAllText.implicitWidth + 22
                    implicitHeight: 30
                    radius: 10
                    opacity: hasAny ? 1.0 : 0.4
                    color: delAllArea.containsMouse && hasAny ? Palette.cardHover : Palette.page
                    border.width: 1
                    border.color: Palette.borderStrong

                    Text {
                        id: delAllText
                        anchors.centerIn: parent
                        text: "Delete all chats"
                        font.family: "Inter"
                        font.pixelSize: 12
                        color: Palette.text
                    }

                    MouseArea {
                        id: delAllArea
                        anchors.fill: parent
                        hoverEnabled: true
                        enabled: parent.hasAny
                        cursorShape: parent.hasAny ? Qt.PointingHandCursor : Qt.ArrowCursor
                        onClicked: {
                            root.confirmForgetAll = false;
                            root.confirmDeleteChats = true;
                        }
                    }
                }

                Rectangle {
                    visible: root.confirmDeleteChats
                    implicitWidth: confirmDelChatsText.implicitWidth + 20
                    implicitHeight: 30
                    radius: 10
                    color: confirmDelChatsArea.containsMouse ? "#d35454" : "#b84242"

                    Text {
                        id: confirmDelChatsText
                        anchors.centerIn: parent
                        text: "Confirm delete"
                        font.family: "Inter"
                        font.pixelSize: 12
                        font.weight: Font.DemiBold
                        color: "#ffffff"
                    }

                    MouseArea {
                        id: confirmDelChatsArea
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            root.confirmDeleteChats = false;
                            Assistant.deleteAllChats();
                        }
                    }
                }

                Rectangle {
                    visible: root.confirmDeleteChats
                    implicitWidth: cancelDelChatsText.implicitWidth + 18
                    implicitHeight: 30
                    radius: 10
                    color: cancelDelChatsArea.containsMouse ? Palette.cardHover : Palette.page
                    border.width: 1
                    border.color: Palette.borderStrong

                    Text {
                        id: cancelDelChatsText
                        anchors.centerIn: parent
                        text: "Cancel"
                        font.family: "Inter"
                        font.pixelSize: 12
                        color: Palette.text
                    }

                    MouseArea {
                        id: cancelDelChatsArea
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.confirmDeleteChats = false
                    }
                }
            }
        }

        // Forget everything (with confirmation)
        SettingRow {
            icon: "delete_forever"
            title: "Forget everything"
            description: "Clear all lines from About you and Assistant's notes"
            showDivider: true

            RowLayout {
                spacing: 8

                Rectangle {
                    visible: !root.confirmForgetAll
                    readonly property bool hasAny: Assistant.userMemoryLines.length > 0 || Assistant.notesMemoryLines.length > 0
                    implicitWidth: forgetAllText.implicitWidth + 22
                    implicitHeight: 30
                    radius: 10
                    opacity: hasAny ? 1.0 : 0.4
                    color: forgetAllArea.containsMouse && hasAny ? Palette.cardHover : Palette.page
                    border.width: 1
                    border.color: Palette.borderStrong

                    Text {
                        id: forgetAllText
                        anchors.centerIn: parent
                        text: "Forget everything"
                        font.family: "Inter"
                        font.pixelSize: 12
                        color: Palette.text
                    }

                    MouseArea {
                        id: forgetAllArea
                        anchors.fill: parent
                        hoverEnabled: true
                        enabled: parent.hasAny
                        cursorShape: parent.hasAny ? Qt.PointingHandCursor : Qt.ArrowCursor
                        onClicked: {
                            root.confirmDeleteChats = false;
                            root.confirmForgetAll = true;
                        }
                    }
                }

                Rectangle {
                    visible: root.confirmForgetAll
                    implicitWidth: confirmForgetText.implicitWidth + 20
                    implicitHeight: 30
                    radius: 10
                    color: confirmForgetArea.containsMouse ? "#d35454" : "#b84242"

                    Text {
                        id: confirmForgetText
                        anchors.centerIn: parent
                        text: "Confirm forget"
                        font.family: "Inter"
                        font.pixelSize: 12
                        font.weight: Font.DemiBold
                        color: "#ffffff"
                    }

                    MouseArea {
                        id: confirmForgetArea
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            root.confirmForgetAll = false;
                            Assistant.forgetEverything();
                        }
                    }
                }

                Rectangle {
                    visible: root.confirmForgetAll
                    implicitWidth: cancelForgetText.implicitWidth + 18
                    implicitHeight: 30
                    radius: 10
                    color: cancelForgetArea.containsMouse ? Palette.cardHover : Palette.page
                    border.width: 1
                    border.color: Palette.borderStrong

                    Text {
                        id: cancelForgetText
                        anchors.centerIn: parent
                        text: "Cancel"
                        font.family: "Inter"
                        font.pixelSize: 12
                        color: Palette.text
                    }

                    MouseArea {
                        id: cancelForgetArea
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.confirmForgetAll = false
                    }
                }
            }
        }

        // Online provider memory note
        Rectangle {
            Layout.fillWidth: true
            implicitHeight: 1
            color: Palette.border
        }

        RowLayout {
            Layout.fillWidth: true
            Layout.margins: 14
            spacing: 10

            Icon {
                name: Assistant.provider === "ollama" ? "shield_lock" : "public"
                size: 16
                color: Palette.muted
                Layout.alignment: Qt.AlignTop
            }

            Text {
                Layout.fillWidth: true
                wrapMode: Text.Wrap
                text: "With an online provider, your memory is sent with each message."
                font.family: "Inter"
                font.pixelSize: 12
                color: Palette.muted
            }
        }
    }

    // ── Learning ─────────────────────────────────────────────────────────────
    SectionLabel {
        text: "Learning"
        Layout.topMargin: 4
    }

    Card {
        SettingRow {
            icon: "receipt_long"
            title: "Keep a private record (black box)"
            description: "Saves a private record of requests and steps on this computer so the assistant can learn from them. Passwords and keys are hidden."

            Toggle {
                checked: Config.assistant.blackbox
                onToggled: function(c) {
                    Config.set("assistant.blackbox", c);
                }
            }
        }

        SettingRow {
            icon: "auto_delete"
            title: "Delete records after"
            description: Config.assistant.blackboxDays === 0 ? "Records are kept until you delete them" : "Older records are removed automatically"
            showDivider: true

            Segmented {
                options: root.blackboxDayLabels
                currentIndex: root.blackboxDayValues.indexOf(Config.assistant.blackboxDays)
                onSelected: function(idx) {
                    if (idx >= 0 && idx < root.blackboxDayValues.length)
                        Config.set("assistant.blackboxDays", root.blackboxDayValues[idx]);
                }
            }
        }

        SettingRow {
            icon: "folder_open"
            title: "Records folder"
            description: "~/.local/share/sunbird/assistant/blackbox"
            showDivider: true

            Rectangle {
                implicitWidth: openRecordsRow.implicitWidth + 20
                implicitHeight: 30
                radius: 10
                color: openRecordsArea.containsMouse ? Palette.cardHover : Palette.page
                border.width: 1
                border.color: Palette.borderStrong

                RowLayout {
                    id: openRecordsRow
                    anchors.centerIn: parent
                    spacing: 6

                    Icon {
                        name: "open_in_new"
                        size: 14
                        color: Palette.text
                    }

                    Text {
                        text: "Open records folder"
                        font.family: "Inter"
                        font.pixelSize: 12
                        color: Palette.text
                    }
                }

                MouseArea {
                    id: openRecordsArea
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: Assistant.openBlackboxFolder()
                }
            }
        }

        SettingRow {
            icon: "school"
            title: "Learning provider"
            description: "Which provider reviews your records — use the strongest model you have"
            showDivider: true

            Dropdown {
                options: root.learnProviderLabels
                currentIndex: Math.max(0, root.learnProviderIds.indexOf(Config.assistant.learnProvider || ""))
                onSelected: function(idx) {
                    if (idx >= 0 && idx < root.learnProviderIds.length)
                        Config.set("assistant.learnProvider", root.learnProviderIds[idx]);
                }
            }
        }

        SettingRow {
            icon: "psychology"
            title: "Learning model"
            description: "Leave empty to use the chat model — use the strongest model you have"
            showDivider: true

            Rectangle {
                Layout.preferredWidth: 240
                implicitHeight: 32
                radius: 10
                color: learnModelInput.activeFocus ? Palette.cardHover : Palette.page
                border.width: 1
                border.color: learnModelInput.activeFocus ? Palette.borderFocus : Palette.borderStrong

                Text {
                    anchors.left: parent.left
                    anchors.leftMargin: 10
                    anchors.verticalCenter: parent.verticalCenter
                    visible: learnModelInput.text === ""
                    text: "Same as chat model"
                    font.family: "Inter"
                    font.pixelSize: 12
                    color: Palette.dim
                }

                TextInput {
                    id: learnModelInput
                    anchors.fill: parent
                    anchors.leftMargin: 10
                    anchors.rightMargin: 10
                    verticalAlignment: TextInput.AlignVCenter
                    font.family: "JetBrainsMono Nerd Font"
                    font.pixelSize: 11
                    color: Palette.text
                    selectionColor: Palette.accent
                    selectedTextColor: Palette.accentText
                    selectByMouse: true
                    clip: true

                    Component.onCompleted: text = Config.assistant.learnModel || ""

                    Binding on text {
                        value: Config.assistant.learnModel || ""
                        when: !learnModelInput.activeFocus
                    }

                    onAccepted: {
                        root.commitLearnModel(learnModelInput.text);
                        learnModelInput.focus = false;
                    }
                    onActiveFocusChanged: {
                        if (!activeFocus)
                            root.commitLearnModel(learnModelInput.text);
                    }
                    Keys.onEscapePressed: function(event) {
                        learnModelInput.text = Config.assistant.learnModel || "";
                        learnModelInput.focus = false;
                        event.accepted = true;
                    }
                }
            }
        }

        Rectangle {
            Layout.fillWidth: true
            implicitHeight: 1
            color: Palette.border
        }

        RowLayout {
            Layout.fillWidth: true
            Layout.margins: 14
            spacing: 10

            Icon {
                name: "lightbulb"
                size: 16
                color: Palette.muted
                Layout.alignment: Qt.AlignTop
            }

            Text {
                Layout.fillWidth: true
                wrapMode: Text.Wrap
                text: "Type /learn in the chat: the assistant reviews what went wrong and suggests lessons; you approve each one."
                font.family: "Inter"
                font.pixelSize: 12
                color: Palette.muted
            }
        }
    }

    // ── Notes ────────────────────────────────────────────────────────────────
    SectionLabel {
        text: "Notes"
        Layout.topMargin: 4
    }

    Card {
        SettingRow {
            icon: "folder"
            title: "Notes folder"
            description: "Where your notes and learned lessons are kept"

            RowLayout {
                spacing: 8

                Rectangle {
                    Layout.preferredWidth: 210
                    implicitHeight: 32
                    radius: 10
                    color: notesDirInput.activeFocus ? Palette.cardHover : Palette.page
                    border.width: 1
                    border.color: notesDirInput.activeFocus ? Palette.borderFocus : Palette.borderStrong

                    Text {
                        anchors.left: parent.left
                        anchors.leftMargin: 10
                        anchors.verticalCenter: parent.verticalCenter
                        visible: notesDirInput.text === ""
                        text: "~/Notes"
                        font.family: "JetBrainsMono Nerd Font"
                        font.pixelSize: 11
                        color: Palette.dim
                    }

                    TextInput {
                        id: notesDirInput
                        anchors.fill: parent
                        anchors.leftMargin: 10
                        anchors.rightMargin: 10
                        verticalAlignment: TextInput.AlignVCenter
                        font.family: "JetBrainsMono Nerd Font"
                        font.pixelSize: 11
                        color: Palette.text
                        selectionColor: Palette.accent
                        selectedTextColor: Palette.accentText
                        selectByMouse: true
                        clip: true

                        Component.onCompleted: text = Config.notes.vaultDir || "~/Notes"

                        Binding on text {
                            value: Config.notes.vaultDir || "~/Notes"
                            when: !notesDirInput.activeFocus
                        }

                        onAccepted: {
                            root.commitNotesVaultDir(notesDirInput.text);
                            notesDirInput.focus = false;
                        }
                        onActiveFocusChanged: {
                            if (!activeFocus)
                                root.commitNotesVaultDir(notesDirInput.text);
                        }
                        Keys.onEscapePressed: function(event) {
                            notesDirInput.text = Config.notes.vaultDir || "~/Notes";
                            notesDirInput.focus = false;
                            event.accepted = true;
                        }
                    }
                }

                Rectangle {
                    implicitWidth: pickNotesDirRow.implicitWidth + 18
                    implicitHeight: 32
                    radius: 10
                    color: pickNotesDirArea.containsMouse ? Palette.cardHover : Palette.page
                    border.width: 1
                    border.color: Palette.borderStrong

                    RowLayout {
                        id: pickNotesDirRow
                        anchors.centerIn: parent
                        spacing: 5

                        Icon {
                            name: "folder_open"
                            size: 14
                            color: Palette.text
                        }

                        Text {
                            text: "Choose…"
                            font.family: "Inter"
                            font.pixelSize: 12
                            color: Palette.text
                        }
                    }

                    MouseArea {
                        id: pickNotesDirArea
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: notesFolderDialog.open()
                    }
                }
            }
        }

        SettingRow {
            icon: "hub"
            title: "View your notes"
            description: "Open the interactive notes map or browse the folder directly"
            showDivider: true

            RowLayout {
                spacing: 8

                Rectangle {
                    implicitWidth: openGraphRow.implicitWidth + 20
                    implicitHeight: 30
                    radius: 10
                    color: openGraphArea.containsMouse ? Palette.cardHover : Palette.page
                    border.width: 1
                    border.color: Palette.borderStrong

                    RowLayout {
                        id: openGraphRow
                        anchors.centerIn: parent
                        spacing: 6

                        Icon {
                            name: "hub"
                            size: 14
                            color: Palette.text
                        }

                        Text {
                            text: "Open notes graph"
                            font.family: "Inter"
                            font.pixelSize: 12
                            color: Palette.text
                        }
                    }

                    MouseArea {
                        id: openGraphArea
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: Assistant.openNotesGraph()
                    }
                }

                Rectangle {
                    implicitWidth: openNotesRow.implicitWidth + 20
                    implicitHeight: 30
                    radius: 10
                    color: openNotesArea.containsMouse ? Palette.cardHover : Palette.page
                    border.width: 1
                    border.color: Palette.borderStrong

                    RowLayout {
                        id: openNotesRow
                        anchors.centerIn: parent
                        spacing: 6

                        Icon {
                            name: "open_in_new"
                            size: 14
                            color: Palette.text
                        }

                        Text {
                            text: "Open folder"
                            font.family: "Inter"
                            font.pixelSize: 12
                            color: Palette.text
                        }
                    }

                    MouseArea {
                        id: openNotesArea
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: Assistant.openNotesFolder()
                    }
                }
            }
        }
    }

    // ── Performance (Ollama) ─────────────────────────────────────────────────
    SectionLabel {
        text: "Performance (Ollama)"
        Layout.topMargin: 4
    }

    Card {
        SettingRow {
            icon: "bolt"
            title: "Light mode"
            description: "For small models on this computer: it gets only the tools each request needs, so it answers faster and mixes them up less. It can still ask for more tools. Auto = on for small models only."
            showDivider: true

            Segmented {
                options: ["Auto", "On", "Off"]
                currentIndex: Math.max(0, ["auto", "on", "off"].indexOf(Config.assistant.lite))
                onSelected: function(idx) {
                    Config.set("assistant.lite", ["auto", "on", "off"][idx]);
                }
            }
        }

        SettingRow {
            icon: "menu_book"
            title: "How much it can read at once"
            description: Assistant.calibrating
                ? "Finding the best size for your graphics card…"
                : (Config.assistant.contextAuto ? "Auto: " : "Now ") + Math.round(Config.assistant.contextSize / 1024) + "k. Bigger remembers more of long chats and files, but uses more graphics memory and answers a little slower. Auto picks the biggest that fits."

            Segmented {
                options: root.contextSizeLabels
                currentIndex: Config.assistant.contextAuto ? 0
                    : Math.max(0, root.contextSizeValues.indexOf(Config.assistant.contextSize))
                onSelected: function(idx) {
                    if (idx === 0) {
                        Config.set("assistant.contextAuto", true);
                        Assistant.calibrate();
                    } else if (idx > 0 && idx < root.contextSizeValues.length) {
                        Config.set("assistant.contextAuto", false);
                        Config.set("assistant.contextSize", root.contextSizeValues[idx]);
                    }
                }
            }
        }

        SettingRow {
            icon: "timer"
            title: "Keep the model loaded"
            description: "How long to stay ready in graphics memory after an answer so replies start faster"
            showDivider: true

            Segmented {
                options: root.keepLoadedLabels
                currentIndex: root.keepLoadedValues.indexOf(Config.assistant.keepLoadedMin)
                onSelected: function(idx) {
                    if (idx >= 0 && idx < root.keepLoadedValues.length)
                        Config.set("assistant.keepLoadedMin", root.keepLoadedValues[idx]);
                }
            }
        }
    }

    // ── Privacy Note ─────────────────────────────────────────────────────────
    SectionLabel {
        text: "Privacy"
        Layout.topMargin: 4
    }

    Card {
        RowLayout {
            Layout.fillWidth: true
            Layout.margins: 16
            spacing: 12

            Icon {
                name: Assistant.provider === "ollama" ? "shield_lock" : "public"
                size: 18
                color: Palette.muted
                Layout.alignment: Qt.AlignTop
            }

            Text {
                Layout.fillWidth: true
                wrapMode: Text.Wrap
                text: "With Ollama, everything stays on this computer. With an online provider, your messages and memory are sent to that company."
                font.family: "Inter"
                font.pixelSize: 12
                color: Palette.muted
            }
        }
    }
}
