import QtQuick 2.15
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import Quickshell.Networking as QsNet
import qs.services
import qs.config
import "../components"

ColumnLayout {
    id: root
    spacing: 16
    Layout.fillWidth: true

    property var settings: null

    readonly property string enterpriseScript: Qt.resolvedUrl("../../../scripts/wifi-enterprise.py").toString().replace("file://", "")

    // VPN / WireGuard connections known to NetworkManager.
    property var vpns: []
    Process {
        id: vpnReader
        running: true
        command: ["nmcli", "-t", "-f", "NAME,TYPE,ACTIVE", "connection", "show"]
        stdout: StdioCollector {
            onStreamFinished: {
                root.vpns = text.split("\n").map(l => l.split(":"))
                    .filter(f => f.length >= 3 && (f[1] === "vpn" || f[1] === "wireguard"))
                    .map(f => ({ name: f[0], active: f[2] === "yes" }));
            }
        }
    }
    Process {
        id: vpnSetter
        onExited: vpnReader.running = true
    }

    // Enterprise Wi-Fi state (saved 802.1X profiles + visible 802.1X SSIDs).
    property var enterpriseProfilesList: []
    property var enterpriseProfiles: ({})
    property var enterpriseSsids: ({})
    Process {
        id: enterpriseReader
        running: true
        command: ["python3", root.enterpriseScript, "list-enterprise"]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const data = JSON.parse(text);
                    const list = data.profiles || [];
                    const profMap = {};
                    for (let i = 0; i < list.length; i++) {
                        const p = list[i];
                        profMap[p.profile] = p;
                        if (p.ssid && !profMap[p.ssid])
                            profMap[p.ssid] = p;
                    }
                    const ssidMap = {};
                    const ssids = data.enterpriseSsids || [];
                    for (let i = 0; i < ssids.length; i++)
                        ssidMap[ssids[i]] = true;
                    root.enterpriseProfilesList = list;
                    root.enterpriseProfiles = profMap;
                    root.enterpriseSsids = ssidMap;
                } catch (e) {
                    // Keep previous state if nmcli is unavailable.
                }
            }
        }
    }

    Connections {
        target: Network
        function onWifiConnectedChanged() {
            enterpriseReader.running = true;
        }
    }

    // Connecting: the network being joined from this page, and the result shown under the list
    // (from NetworkManager itself: connected, or failed with its reason)
    property string connectTarget: ""
    property string connectMsg: ""
    property bool connectOk: false
    function startConnect(ssid: string): void {
        root.connectTarget = ssid;
        root.connectMsg = "";
        connectTimeout.restart();
    }
    function failText(reason: string): string {
        return ({
            NoSecrets: "wrong or missing password",
            WifiClientDisconnected: "the network dropped the connection",
            WifiClientFailed: "the network refused it",
            WifiAuthTimeout: "the password check took too long (wrong password?)",
            WifiNetworkLost: "the network went out of range"
        })[reason] ?? "unknown reason";
    }
    Connections {
        target: Network
        function onConnectionFailed(name, reason) {
            root.connectOk = false;
            root.connectMsg = "Could not connect to " + name + ": " + root.failText(reason);
            root.connectTarget = "";
            connectTimeout.stop();
        }
        function onWifiNetworkChanged() {
            if (root.connectTarget !== "" && Network.wifiNetwork?.name === root.connectTarget) {
                root.connectOk = true;
                root.connectMsg = "Connected to " + root.connectTarget;
                root.connectTarget = "";
                connectTimeout.stop();
                connectMsgHide.restart();
            }
        }
    }
    // No answer from NetworkManager in time: say so instead of "Connecting…" forever
    Timer {
        id: connectTimeout
        interval: 45000
        onTriggered: {
            if (root.connectTarget === "")
                return;
            root.connectOk = false;
            root.connectMsg = "Could not connect to " + root.connectTarget + ": no answer from the network";
            root.connectTarget = "";
        }
    }
    Timer {
        id: connectMsgHide
        interval: 6000
        onTriggered: if (root.connectOk) root.connectMsg = ""
    }

    property string activePasswordSsid: ""
    property string passwordText: ""

    // Enterprise join form state.
    property string activeEnterpriseSsid: ""
    property string entUser: ""
    property string entPassword: ""
    property bool entAdvancedOpen: false
    property string entEap: "peap"
    property string entPhase2: "mschapv2"
    property string entAnon: ""
    property string entDomain: ""
    property bool entBusy: false
    property string entError: ""

    // Trust confirmation state (used for both new join discovery and Fix).
    property string trustMode: ""     // "" | "join" | "fix"
    property string trustTarget: ""   // ssid (join) or profile name (fix)
    property string trustDomain: ""

    property string _probeErr: ""
    Process {
        id: enterpriseProbe
        stdout: StdioCollector {
            onStreamFinished: {
                const discovered = text.trim();
                if (discovered !== "") {
                    root.trustDomain = discovered;
                    root.entError = "";
                }
            }
        }
        stderr: StdioCollector {
            onStreamFinished: root._probeErr = text.trim()
        }
        onExited: function(code) {
            root.entBusy = false;
            if (code !== 0 || root.trustDomain === "") {
                root.trustMode = "";
                root.entError = root._probeErr !== "" ? root._probeErr : "Could not discover server certificate domain.";
            }
        }
    }

    property string _runnerErr: ""
    property string _pendingStdinPassword: ""
    Process {
        id: enterpriseRunner
        stdinEnabled: true
        onStarted: {
            if (root._pendingStdinPassword !== "") {
                enterpriseRunner.write(root._pendingStdinPassword + "\n");
                root._pendingStdinPassword = "";
            }
        }
        stderr: StdioCollector {
            onStreamFinished: root._runnerErr = text.trim()
        }
        onExited: function(code) {
            root.entBusy = false;
            if (code === 0) {
                if (root.trustMode === "join" || root.activeEnterpriseSsid !== "")
                    root.resetEnterpriseForm();
                root.trustMode = "";
                root.trustTarget = "";
                root.trustDomain = "";
                root.entError = "";
                enterpriseReader.running = true;
            } else {
                root.entError = root._runnerErr !== "" ? root._runnerErr : "Enterprise Wi-Fi operation failed.";
            }
        }
    }

    // Airplane mode = every radio soft-blocked (rfkill; the user may change it, no sudo).
    property bool airplane: false
    Process {
        id: rfkillRead
        running: true
        command: ["rfkill", "-n", "-o", "SOFT"]
        stdout: StdioCollector {
            onStreamFinished: {
                const rows = text.split("\n").map(l => l.trim()).filter(l => l !== "");
                root.airplane = rows.length > 0 && rows.every(l => l === "blocked");
            }
        }
    }
    Process {
        id: rfkillSet
        onExited: rfkillRead.running = true
    }

    function isEnterprise(net): bool {
        if (!net)
            return false;
        return net.security === QsNet.WifiSecurityType.Wpa2Eap
            || net.security === QsNet.WifiSecurityType.WpaEap
            || net.security === QsNet.WifiSecurityType.Wpa3SuiteB192
            || !!root.enterpriseSsids[net.name];
    }

    function enterpriseProfileFor(name): var {
        if (!name)
            return null;
        return root.enterpriseProfiles[name] ?? null;
    }

    function resetEnterpriseForm(): void {
        root.activeEnterpriseSsid = "";
        root.entUser = "";
        root.entPassword = "";
        root.entAdvancedOpen = false;
        root.entEap = "peap";
        root.entPhase2 = "mschapv2";
        root.entAnon = "";
        root.entDomain = "";
        root.entError = "";
    }

    function join(): void {
        if (root.activePasswordSsid === "" || root.passwordText === "")
            return;
        root.startConnect(root.activePasswordSsid);
        Network.connectByName(root.activePasswordSsid, root.passwordText);
        root.activePasswordSsid = "";
        root.passwordText = "";
    }

    function startEnterpriseJoin(): void {
        if (root.entBusy || root.activeEnterpriseSsid === "")
            return;
        if (root.entUser.trim() === "" || root.entPassword === "") {
            root.entError = "Username and password are required.";
            return;
        }
        root.entError = "";
        const manualDomain = root.entDomain.trim();
        if (manualDomain !== "") {
            saveAndConnectEnterprise(root.activeEnterpriseSsid, manualDomain);
            return;
        }
        // Auto-discover server domain before saving the profile.
        root.entBusy = true;
        root.trustMode = "join";
        root.trustTarget = root.activeEnterpriseSsid;
        root.trustDomain = "";
        root._probeErr = "";
        const args = [
            "python3", root.enterpriseScript, "probe", root.activeEnterpriseSsid,
            "--eap", root.entEap,
            "--phase2", root.entPhase2,
            "--user", root.entUser.trim()
        ];
        if (root.entAnon.trim() !== "")
            args.push("--anon", root.entAnon.trim());
        enterpriseProbe.command = args;
        enterpriseProbe.running = true;
    }

    function saveAndConnectEnterprise(ssid: string, domain: string): void {
        root.entBusy = true;
        root.entError = "";
        root._runnerErr = "";
        root._pendingStdinPassword = root.entPassword;
        const args = [
            "python3", root.enterpriseScript, "add",
            ssid, root.entUser.trim(), "-",
            "--eap", root.entEap,
            "--phase2", root.entPhase2,
            "--domain", domain,
            "--up"
        ];
        if (root.entAnon.trim() !== "")
            args.push("--anon", root.entAnon.trim());
        enterpriseRunner.command = args;
        enterpriseRunner.running = true;
    }

    function startFix(profile: string, ssid: string): void {
        if (root.entBusy)
            return;
        root.entBusy = true;
        root.entError = "";
        root.trustMode = "fix";
        root.trustTarget = profile;
        root.trustDomain = "";
        root._probeErr = "";
        enterpriseProbe.command = ["python3", root.enterpriseScript, "probe", ssid || profile];
        enterpriseProbe.running = true;
    }

    function confirmTrust(): void {
        if (root.entBusy || root.trustDomain === "")
            return;
        if (root.trustMode === "join") {
            saveAndConnectEnterprise(root.trustTarget, root.trustDomain);
        } else if (root.trustMode === "fix") {
            root.entBusy = true;
            root._runnerErr = "";
            root._pendingStdinPassword = "";
            enterpriseRunner.command = ["python3", root.enterpriseScript, "fix", root.trustTarget, root.trustDomain];
            enterpriseRunner.running = true;
        }
    }

    function cancelTrust(): void {
        root.trustMode = "";
        root.trustTarget = "";
        root.trustDomain = "";
    }

    Component.onCompleted: Network.requestScan()

    // Refresh button: asks NetworkManager for a fresh Wi-Fi scan now; the list updates by itself
    property bool rescanning: false
    Process {
        id: rescanProc
        command: ["nmcli", "device", "wifi", "rescan"]
        onExited: rescanDone.restart()
    }
    // nmcli returns before the scan results arrive: keep "Refreshing…" a moment longer
    Timer {
        id: rescanDone
        interval: 2500
        onTriggered: root.rescanning = false
    }
    Component.onDestruction: Network.releaseScan()

    Text {
        text: "Network"
        font.family: "Inter"
        font.pixelSize: 16
        font.weight: Font.DemiBold
        color: Palette.text
        Layout.bottomMargin: 4
    }

    // ── Wireless Controls ───────────────────────
    SectionLabel {
        text: "Wireless controls"
    }

    Card {
        SettingRow {
            icon: "flight"
            title: "Airplane mode"
            description: "Turn off all wireless radios"
            Toggle {
                checked: root.airplane
                onClicked: {
                    rfkillSet.command = ["rfkill", root.airplane ? "unblock" : "block", "all"];
                    rfkillSet.running = true;
                }
            }
        }

        SettingRow {
            icon: "wifi"
            title: "Wi-Fi"
            description: "Connect to wireless networks"
            showDivider: true
            Toggle {
                checked: Network.wifiEnabled
                onClicked: Network.toggleWifi()
            }
        }

        // Wi-Fi power saving, per saved Wi-Fi network (NetworkManager: 2 = off, 3 = on); off by Sunbird's advice:
        // with it on the connection paused and jumped (delays up to hundreds of ms)
        SettingRow {
            id: psRow
            property bool on: false
            icon: "battery_saver"
            title: "Wi-Fi sleep between messages"
            description: "System setting for each saved network. On saves battery but Wi-Fi can lag; off is smoother. Applies at once."
            showDivider: true
            Component.onCompleted: psRead.running = true
            Process {
                id: psRead
                // The connected Wi-Fi network's value; when not connected, the most common one.
                command: ["sh", "-c", "a=$(nmcli -t -f UUID,TYPE connection show --active | awk -F: '$2==\"802-11-wireless\"{print $1; exit}'); if [ -n \"$a\" ]; then nmcli -g 802-11-wireless.powersave connection show $a; else for c in $(nmcli -t -f UUID,TYPE connection show | awk -F: '$2==\"802-11-wireless\"{print $1}'); do nmcli -g 802-11-wireless.powersave connection show $c; done | sort | uniq -c | sort -rn | head -1; fi"]
                stdout: StdioCollector {
                    onStreamFinished: psRow.on = !/disable/.test(this.text)
                }
            }
            Process {
                id: psSet
                onExited: psRead.running = true
            }
            Toggle {
                checked: psRow.on
                onClicked: {
                    const v = psRow.on ? "2" : "3";
                    psSet.command = ["sh", "-c", "for c in $(nmcli -t -f UUID,TYPE connection show | awk -F: '$2==\"802-11-wireless\"{print $1}'); do nmcli connection modify $c 802-11-wireless.powersave " + v + "; done; for d in $(nmcli -t -f DEVICE,TYPE device | awk -F: '$2==\"wifi\"{print $1}'); do nmcli device reapply $d; done; true"];
                    psSet.running = true;
                }
            }
        }

        // While a cable is plugged in, Wi-Fi's connection is dropped (both on the same network made it jump)
        SettingRow {
            icon: "cable"
            title: "Prefer Ethernet"
            description: "Wi-Fi turns off while a cable is plugged in"
            showDivider: true
            Process { id: wifiBack }
            Toggle {
                checked: Config.services.preferCable !== false
                onClicked: {
                    const on = Config.services.preferCable === false;
                    Config.set("services.preferCable", on);
                    if (!on) {                  // off: Wi-Fi back at once
                        wifiBack.command = ["sh", "-c", "for d in $(nmcli -t -f DEVICE,TYPE,STATE device | awk -F: '$2==\"wifi\" && $3==\"disconnected\"{print $1}'); do nmcli device connect $d; done; true"];
                        wifiBack.running = true;
                    }
                }
            }
        }

        // Power saving inside the Wi-Fi card (its driver): several Linux drivers save so eagerly that Wi-Fi pauses and
        // lags; scripts/wifi-card-power.sh knows the option for each (rtw89, rtw88, iwlwifi, mt7921/7925, ath9k, rtlwifi)
        SettingRow {
            id: cardRow
            property var st: ({ driver: "", supported: false, off: false })
            visible: st.supported
            icon: "memory"
            title: "Wi-Fi card deep power saving"
            description: cardSet.running ? "Waiting for your password…"
                : note !== "" ? note
                : "Inside the card's driver (" + st.driver + "): the card itself sleeps deeper."
                  + " On saves battery but Wi-Fi can lag. Asks for your password; works after a restart."
            showDivider: true
            Component.onCompleted: cardCheck.running = true
            Process {
                id: cardCheck
                command: ["bash", Quickshell.shellDir + "/scripts/wifi-card-power.sh", "status"]
                stdout: StdioCollector {
                    onStreamFinished: { try { cardRow.st = JSON.parse(this.text.trim()); } catch (e) {} }
                }
            }
            // asks in Sunbird's password window; the row then says how it went
            property string note: ""
            Process {
                id: cardSet
                property string to: "off"
                command: ["bash", Quickshell.shellDir + "/scripts/wifi-card-power.sh", to]
                onExited: code => {
                    cardRow.note = code === 0 ? "Changed. Restart the computer for it to take effect."
                        : code === 126 ? "Cancelled: nothing was changed." : "It did not work: nothing was changed.";
                    cardCheck.running = true;
                }
            }
            Toggle {
                // the switch shows power saving being ON (like the Wi-Fi power saving row above)
                checked: !cardRow.st.off
                onClicked: if (!cardSet.running) {
                    cardSet.to = cardRow.st.off ? "on" : "off";
                    cardSet.running = true;
                }
            }
        }
    }

    // ── Connected Network ──────────────────────
    SectionLabel {
        text: "Connected network"
        Layout.topMargin: 4
    }

    Card {
        SettingRow {
            icon: "wifi"
            title: Network.wifiConnected && Network.wifiNetwork ? Network.wifiNetwork.name : "Not connected"
            description: {
                if (!Network.wifiConnected || !Network.wifiNetwork)
                    return Network.wifiEnabled ? "Select a network below to connect" : "Wi-Fi is turned off";
                let desc = "Connected · Signal " + Math.round((Network.wifiNetwork.signalStrength || 0) * 100) + "%";
                const prof = root.enterpriseProfileFor(Network.wifiNetwork.name);
                if (prof) {
                    desc += prof.verified
                        ? (" · Verified: " + prof.domain)
                        : " · Not verified — anyone can fake this network";
                }
                return desc;
            }

            RowLayout {
                spacing: 8
                visible: Network.wifiConnected && Network.wifiNetwork !== null

                Chip {
                    readonly property var prof: Network.wifiNetwork ? root.enterpriseProfileFor(Network.wifiNetwork.name) : null
                    text: "Fix"
                    visible: prof !== null && !prof.verified
                    onClicked: root.startFix(prof.profile, prof.ssid)
                }

                Chip {
                    text: "Disconnect"
                    onClicked: Network.disconnectWifi()
                }

                Chip {
                    text: "Forget"
                    onClicked: if (Network.wifiNetwork) Network.forget(Network.wifiNetwork)
                }
            }
        }

        SettingRow {
            icon: "numbers"
            title: "Network interface"
            description: "The network card in use"
            showDivider: true
            Text {
                text: Network.interfaceName !== "" ? Network.interfaceName : "—"
                font.family: "JetBrainsMono Nerd Font"
                font.pixelSize: 12
                color: Palette.text
            }
        }

        SettingRow {
            icon: "dns"
            title: "Connectivity"
            description: "Internet connection status"
            showDivider: true
            Text {
                text: Network.connectivity
                font.family: "JetBrainsMono Nerd Font"
                font.pixelSize: 12
                color: Palette.text
            }
        }
    }

    // ── Available Networks ─────────────────────
    RowLayout {
        Layout.fillWidth: true
        Layout.topMargin: 4
        visible: Network.wifiEnabled

        SectionLabel {
            text: Network.scanning ? "Available networks (scanning…)" : "Available networks"
            Layout.fillWidth: true
        }

        Rectangle {
            implicitWidth: refreshRow.implicitWidth + 18
            implicitHeight: 26
            radius: 9
            opacity: root.rescanning ? 0.5 : 1.0
            color: refreshArea.containsMouse && !root.rescanning ? Palette.cardHover : Palette.page
            border.width: 1
            border.color: Palette.borderStrong

            RowLayout {
                id: refreshRow
                anchors.centerIn: parent
                spacing: 5

                Icon {
                    name: "refresh"
                    size: 14
                    color: Palette.text
                }

                Text {
                    text: root.rescanning ? "Refreshing…" : "Refresh"
                    font.family: "Inter"
                    font.pixelSize: 12
                    color: Palette.text
                }
            }

            MouseArea {
                id: refreshArea
                anchors.fill: parent
                hoverEnabled: true
                enabled: !root.rescanning
                cursorShape: Qt.PointingHandCursor
                onClicked: {
                    root.rescanning = true;
                    rescanProc.running = true;
                }
            }
        }
    }

    Text {
        visible: Network.wifiEnabled && root.connectMsg !== ""
        text: root.connectMsg
        font.family: "Inter"
        font.pixelSize: 12
        color: root.connectOk ? "#4ade80" : "#f87171"
        wrapMode: Text.Wrap
        Layout.fillWidth: true
    }

    Card {
        visible: Network.wifiEnabled

        Item {
            visible: Network.networks.filter(n => !n.connected).length === 0
            Layout.fillWidth: true
            implicitHeight: 48
            Text {
                anchors.centerIn: parent
                text: Network.scanning ? "Scanning for nearby networks…" : "No wireless networks found"
                font.family: "Inter"
                font.pixelSize: 13
                color: Palette.muted
            }
        }

        Repeater {
            model: Network.networks.filter(n => !n.connected)

            ColumnLayout {
                id: netItem
                required property var modelData
                required property int index
                readonly property var entProfile: root.enterpriseProfileFor(netItem.modelData.name)
                // NetworkManager's own state, or a connect from this page still waiting for it
                readonly property bool connecting: netItem.modelData.state === QsNet.ConnectionState.Connecting
                    || (root.connectTarget !== "" && root.connectTarget === netItem.modelData.name)
                Layout.fillWidth: true
                spacing: 0

                SettingRow {
                    icon: "wifi"
                    title: netItem.modelData.name || "Hidden network"
                    description: {
                        if (netItem.connecting)
                            return "Connecting…";
                        let d = "Signal " + Math.round((netItem.modelData.signalStrength || 0) * 100) + "%" + (netItem.modelData.known ? " · Saved" : "");
                        if (netItem.entProfile) {
                            d += netItem.entProfile.verified
                                ? (" · Verified: " + netItem.entProfile.domain)
                                : " · Not verified — anyone can fake this network";
                        }
                        return d;
                    }
                    showDivider: netItem.index > 0

                    RowLayout {
                        spacing: 8

                        Icon {
                            name: "lock"
                            size: 14
                            color: Palette.dim
                            visible: netItem.modelData.security !== 0
                        }

                        Chip {
                            text: "Fix"
                            visible: netItem.entProfile !== null && !netItem.entProfile.verified
                            onClicked: root.startFix(netItem.entProfile.profile, netItem.entProfile.ssid)
                        }

                        Chip {
                            text: netItem.connecting ? "Connecting…" : "Connect"
                            checked: netItem.connecting || root.activePasswordSsid === netItem.modelData.name || root.activeEnterpriseSsid === netItem.modelData.name
                            onClicked: {
                                if (netItem.connecting)
                                    return;
                                if (netItem.modelData.known || netItem.modelData.security === 0) {
                                    root.startConnect(netItem.modelData.name);
                                    Network.connect(netItem.modelData, "");
                                } else if (root.isEnterprise(netItem.modelData)) {
                                    root.activePasswordSsid = "";
                                    if (root.activeEnterpriseSsid === netItem.modelData.name) {
                                        root.resetEnterpriseForm();
                                    } else {
                                        root.resetEnterpriseForm();
                                        root.activeEnterpriseSsid = netItem.modelData.name;
                                    }
                                } else {
                                    root.resetEnterpriseForm();
                                    if (root.activePasswordSsid === netItem.modelData.name) {
                                        root.activePasswordSsid = "";
                                    } else {
                                        root.activePasswordSsid = netItem.modelData.name;
                                        root.passwordText = "";
                                    }
                                }
                            }
                        }

                        Chip {
                            text: "Forget"
                            visible: netItem.modelData.known
                            onClicked: Network.forget(netItem.modelData)
                        }
                    }
                }
            }
        }

        // Password box: outside the list, so networks appearing or vanishing
        // never rebuild it or take the focus away while typing.
        Rectangle {
            visible: root.activePasswordSsid !== ""
            Layout.fillWidth: true
            implicitHeight: 56
            color: Palette.page
            onVisibleChanged: if (visible) pskInput.forceActiveFocus()

            RowLayout {
                anchors.fill: parent
                anchors.leftMargin: 20
                anchors.rightMargin: 16
                spacing: 12

                Text {
                    text: "Password for " + root.activePasswordSsid + ":"
                    font.family: "Inter"
                    font.pixelSize: 12
                    color: Palette.muted
                }

                Rectangle {
                    Layout.fillWidth: true
                    Layout.preferredHeight: 32
                    radius: 8
                    color: Palette.cardHover
                    border.width: 1
                    border.color: pskInput.activeFocus ? Palette.borderFocus : Palette.border

                    TextInput {
                        id: pskInput
                        property bool reveal: false
                        anchors.fill: parent
                        anchors.leftMargin: 8
                        anchors.rightMargin: 34
                        verticalAlignment: TextInput.AlignVCenter
                        font.family: "JetBrainsMono Nerd Font"
                        font.pixelSize: 12
                        color: Palette.text
                        echoMode: reveal ? TextInput.Normal : TextInput.Password
                        selectByMouse: true
                        clip: true
                        text: root.passwordText
                        onTextChanged: root.passwordText = text
                        onAccepted: root.join()
                    }

                    // Show / hide the password.
                    Icon {
                        anchors.right: parent.right
                        anchors.rightMargin: 8
                        anchors.verticalCenter: parent.verticalCenter
                        name: pskInput.reveal ? "visibility_off" : "visibility"
                        size: 16
                        color: eyeMouse.containsMouse ? Palette.text : Palette.muted
                        MouseArea {
                            id: eyeMouse
                            anchors.fill: parent
                            anchors.margins: -6
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: pskInput.reveal = !pskInput.reveal
                        }
                    }
                }

                Chip {
                    text: "Join"
                    checked: true
                    onClicked: root.join()
                }

                Chip {
                    text: "Cancel"
                    onClicked: root.activePasswordSsid = ""
                }
            }
        }

        // Enterprise 802.1X form: outside the list so scans never steal focus.
        Rectangle {
            visible: root.activeEnterpriseSsid !== ""
            Layout.fillWidth: true
            implicitHeight: entCol.implicitHeight + 28
            color: Palette.page
            onVisibleChanged: if (visible) entUserInput.forceActiveFocus()

            ColumnLayout {
                id: entCol
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.top: parent.top
                anchors.margins: 16
                spacing: 10

                Text {
                    text: "Enterprise Wi-Fi · " + root.activeEnterpriseSsid
                    font.family: "Inter"
                    font.pixelSize: 13
                    font.weight: Font.Medium
                    color: Palette.text
                }

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 12

                    Text {
                        text: "Username"
                        font.family: "Inter"
                        font.pixelSize: 12
                        color: Palette.muted
                        Layout.preferredWidth: 110
                    }

                    Rectangle {
                        Layout.fillWidth: true
                        Layout.preferredHeight: 32
                        radius: 8
                        color: Palette.cardHover
                        border.width: 1
                        border.color: entUserInput.activeFocus ? Palette.borderFocus : Palette.border

                        TextInput {
                            id: entUserInput
                            anchors.fill: parent
                            anchors.leftMargin: 8
                            anchors.rightMargin: 8
                            verticalAlignment: TextInput.AlignVCenter
                            font.family: "JetBrainsMono Nerd Font"
                            font.pixelSize: 12
                            color: Palette.text
                            selectByMouse: true
                            clip: true
                            text: root.entUser
                            onTextChanged: root.entUser = text
                            onAccepted: entPasswordInput.forceActiveFocus()
                        }
                    }
                }

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 12

                    Text {
                        text: "Password"
                        font.family: "Inter"
                        font.pixelSize: 12
                        color: Palette.muted
                        Layout.preferredWidth: 110
                    }

                    Rectangle {
                        Layout.fillWidth: true
                        Layout.preferredHeight: 32
                        radius: 8
                        color: Palette.cardHover
                        border.width: 1
                        border.color: entPasswordInput.activeFocus ? Palette.borderFocus : Palette.border

                        TextInput {
                            id: entPasswordInput
                            property bool reveal: false
                            anchors.fill: parent
                            anchors.leftMargin: 8
                            anchors.rightMargin: 34
                            verticalAlignment: TextInput.AlignVCenter
                            font.family: "JetBrainsMono Nerd Font"
                            font.pixelSize: 12
                            color: Palette.text
                            echoMode: reveal ? TextInput.Normal : TextInput.Password
                            selectByMouse: true
                            clip: true
                            text: root.entPassword
                            onTextChanged: root.entPassword = text
                            onAccepted: root.startEnterpriseJoin()
                        }

                        Icon {
                            anchors.right: parent.right
                            anchors.rightMargin: 8
                            anchors.verticalCenter: parent.verticalCenter
                            name: entPasswordInput.reveal ? "visibility_off" : "visibility"
                            size: 16
                            color: entEyeMouse.containsMouse ? Palette.text : Palette.muted
                            MouseArea {
                                id: entEyeMouse
                                anchors.fill: parent
                                anchors.margins: -6
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: entPasswordInput.reveal = !entPasswordInput.reveal
                            }
                        }
                    }
                }

                // Collapsible Advanced section
                Item {
                    Layout.topMargin: 2
                    implicitWidth: advRow.implicitWidth
                    implicitHeight: advRow.implicitHeight

                    RowLayout {
                        id: advRow
                        spacing: 6

                        Icon {
                            name: root.entAdvancedOpen ? "expand_less" : "expand_more"
                            size: 16
                            color: Palette.muted
                        }

                        Text {
                            text: "Advanced"
                            font.family: "Inter"
                            font.pixelSize: 12
                            font.weight: Font.Medium
                            color: advMouse.containsMouse ? Palette.text : Palette.muted
                        }
                    }

                    MouseArea {
                        id: advMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.entAdvancedOpen = !root.entAdvancedOpen
                    }
                }

                ColumnLayout {
                    visible: root.entAdvancedOpen
                    Layout.fillWidth: true
                    spacing: 8

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 12

                        Text {
                            text: "EAP method"
                            font.family: "Inter"
                            font.pixelSize: 12
                            color: Palette.muted
                            Layout.preferredWidth: 110
                        }

                        Segmented {
                            options: ["PEAP", "TTLS"]
                            currentIndex: root.entEap === "ttls" ? 1 : 0
                            onSelected: function(idx) {
                                root.entEap = idx === 1 ? "ttls" : "peap";
                            }
                        }

                        Text {
                            text: "EAP-TLS not supported yet"
                            font.family: "Inter"
                            font.pixelSize: 11
                            color: Palette.dim
                        }
                    }

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 12

                        Text {
                            text: "Inner authentication"
                            font.family: "Inter"
                            font.pixelSize: 12
                            color: Palette.muted
                            Layout.preferredWidth: 110
                        }

                        Segmented {
                            options: ["MSCHAPv2", "PAP"]
                            currentIndex: root.entPhase2 === "pap" ? 1 : 0
                            onSelected: function(idx) {
                                root.entPhase2 = idx === 1 ? "pap" : "mschapv2";
                            }
                        }
                    }

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 12

                        Text {
                            text: "Anonymous identity"
                            font.family: "Inter"
                            font.pixelSize: 12
                            color: Palette.muted
                            Layout.preferredWidth: 110
                        }

                        Rectangle {
                            Layout.fillWidth: true
                            Layout.preferredHeight: 32
                            radius: 8
                            color: Palette.cardHover
                            border.width: 1
                            border.color: entAnonInput.activeFocus ? Palette.borderFocus : Palette.border

                            TextInput {
                                id: entAnonInput
                                anchors.fill: parent
                                anchors.leftMargin: 8
                                anchors.rightMargin: 8
                                verticalAlignment: TextInput.AlignVCenter
                                font.family: "JetBrainsMono Nerd Font"
                                font.pixelSize: 12
                                color: Palette.text
                                selectByMouse: true
                                clip: true
                                text: root.entAnon
                                onTextChanged: root.entAnon = text
                            }

                            Text {
                                anchors.fill: parent
                                anchors.leftMargin: 8
                                verticalAlignment: Text.AlignVCenter
                                text: "Optional"
                                font.family: "Inter"
                                font.pixelSize: 12
                                color: Palette.dim
                                visible: root.entAnon === ""
                            }
                        }
                    }

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 12

                        Text {
                            text: "Server domain"
                            font.family: "Inter"
                            font.pixelSize: 12
                            color: Palette.muted
                            Layout.preferredWidth: 110
                        }

                        Rectangle {
                            Layout.fillWidth: true
                            Layout.preferredHeight: 32
                            radius: 8
                            color: Palette.cardHover
                            border.width: 1
                            border.color: entDomainInput.activeFocus ? Palette.borderFocus : Palette.border

                            TextInput {
                                id: entDomainInput
                                anchors.fill: parent
                                anchors.leftMargin: 8
                                anchors.rightMargin: 8
                                verticalAlignment: TextInput.AlignVCenter
                                font.family: "JetBrainsMono Nerd Font"
                                font.pixelSize: 12
                                color: Palette.text
                                selectByMouse: true
                                clip: true
                                text: root.entDomain
                                onTextChanged: root.entDomain = text
                            }

                            Text {
                                anchors.fill: parent
                                anchors.leftMargin: 8
                                verticalAlignment: Text.AlignVCenter
                                text: "Leave blank to auto-detect"
                                font.family: "Inter"
                                font.pixelSize: 12
                                color: Palette.dim
                                visible: root.entDomain === ""
                            }
                        }
                    }
                }

                // Trust confirmation prompt (join discovery)
                Rectangle {
                    visible: root.trustMode === "join" && root.trustDomain !== ""
                    Layout.fillWidth: true
                    implicitHeight: trustJoinRow.implicitHeight + 16
                    radius: 8
                    color: Palette.cardHover
                    border.width: 1
                    border.color: Palette.borderStrong

                    RowLayout {
                        id: trustJoinRow
                        anchors.fill: parent
                        anchors.margins: 8
                        spacing: 8

                        Icon {
                            name: "verified_user"
                            size: 16
                            color: Palette.text
                        }

                        Text {
                            Layout.fillWidth: true
                            text: "This network's server is " + root.trustDomain + " — trust it?"
                            font.family: "Inter"
                            font.pixelSize: 12
                            color: Palette.text
                            wrapMode: Text.Wrap
                        }

                        Chip {
                            text: "Trust"
                            checked: true
                            onClicked: root.confirmTrust()
                        }

                        Chip {
                            text: "Cancel"
                            onClicked: root.cancelTrust()
                        }
                    }
                }

                Text {
                    visible: root.entError !== ""
                    text: root.entError
                    font.family: "Inter"
                    font.pixelSize: 12
                    color: "#f87171"
                    wrapMode: Text.Wrap
                    Layout.fillWidth: true
                }

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 8

                    Item { Layout.fillWidth: true }

                    Chip {
                        text: root.entBusy ? "Working…" : "Join"
                        checked: true
                        opacity: root.entBusy ? 0.5 : 1.0
                        onClicked: root.startEnterpriseJoin()
                    }

                    Chip {
                        text: "Cancel"
                        onClicked: {
                            root.cancelTrust();
                            root.resetEnterpriseForm();
                        }
                    }
                }
            }
        }
    }

    // ── Saved Enterprise Profiles ──────────────
    SectionLabel {
        text: "Enterprise profiles"
        Layout.topMargin: 4
        visible: root.enterpriseProfilesList.length > 0
    }

    Card {
        visible: root.enterpriseProfilesList.length > 0

        Repeater {
            model: root.enterpriseProfilesList

            SettingRow {
                required property var modelData
                required property int index
                icon: modelData.verified ? "verified_user" : "warning"
                title: modelData.profile
                description: modelData.verified
                    ? ("Verified: " + modelData.domain)
                    : "Not verified — anyone can fake this network"
                showDivider: index > 0

                Chip {
                    text: "Fix"
                    visible: !modelData.verified
                    onClicked: root.startFix(modelData.profile, modelData.ssid)
                }
            }
        }

        // Trust confirmation prompt (Fix existing unverified profile)
        Rectangle {
            visible: root.trustMode === "fix" && root.trustDomain !== ""
            Layout.fillWidth: true
            implicitHeight: trustFixRow.implicitHeight + 16
            color: Palette.page

            RowLayout {
                id: trustFixRow
                anchors.fill: parent
                anchors.margins: 12
                spacing: 8

                Icon {
                    name: "verified_user"
                    size: 16
                    color: Palette.text
                }

                Text {
                    Layout.fillWidth: true
                    text: "This network's server is " + root.trustDomain + " — trust it?"
                    font.family: "Inter"
                    font.pixelSize: 12
                    color: Palette.text
                    wrapMode: Text.Wrap
                }

                Chip {
                    text: "Trust"
                    checked: true
                    onClicked: root.confirmTrust()
                }

                Chip {
                    text: "Cancel"
                    onClicked: root.cancelTrust()
                }
            }
        }

        Text {
            visible: root.trustMode === "fix" && root.entError !== ""
            text: root.entError
            font.family: "Inter"
            font.pixelSize: 12
            color: "#f87171"
            wrapMode: Text.Wrap
            Layout.fillWidth: true
            Layout.leftMargin: 16
            Layout.rightMargin: 16
            Layout.bottomMargin: 12
        }
    }

    // ── Wired & VPN ────────────────────────────
    SectionLabel {
        text: "Wired & VPN"
        Layout.topMargin: 4
    }

    Card {
        SettingRow {
            icon: "lan"
            title: "Ethernet"
            description: Network.wiredConnected
                         ? ("Connected (" + (Network.connectionName || "Wired") + ")")
                         : (Network.wiredDevice ? ("Cable unplugged (" + Network.wiredDevice.name + ")") : "No Ethernet adapter found")
            Chip {
                text: Network.wiredConnected ? "Connected" : "Disconnected"
                checked: Network.wiredConnected
            }
        }

        SettingRow {
            icon: "vpn_lock"
            title: "VPN"
            description: root.vpns.length ? "Click a VPN to connect or disconnect" : "No VPN configured (add one in NetworkManager)"
            showDivider: true
            RowLayout {
                spacing: 8
                Repeater {
                    model: root.vpns
                    Chip {
                        required property var modelData
                        text: modelData.name + (modelData.active ? " · On" : "")
                        checked: modelData.active
                        onClicked: {
                            vpnSetter.command = ["nmcli", "connection", modelData.active ? "down" : "up", modelData.name];
                            vpnSetter.running = true;
                        }
                    }
                }
            }
        }
    }
}
