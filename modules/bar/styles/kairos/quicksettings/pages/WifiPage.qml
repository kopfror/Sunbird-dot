pragma ComponentBehavior: Bound

import QtQuick
import qs.theme
import qs.services
import "../../barkit" as Pill
import "../kit" as K
import "../../.." as Kairos

Column {
    id: page

    property var host

    spacing: 12

    readonly property color fill: Theme.shadow
    readonly property color ink: Theme.isDark ? "#ffffff" : Theme.onSurface
    readonly property color accent: Theme.primary
    function dim(a) { return Qt.rgba(page.ink.r, page.ink.g, page.ink.b, a) }

    property var selectedNetwork: null
    property string password: ""

    Component.onCompleted: Network.requestScan()
    Component.onDestruction: Network.releaseScan()

    function isOpen(ap) {
        if (!ap) return true;
        var s = String(ap.security || "").toLowerCase();
        return s === "" || s === "none" || s === "open";
    }

    function connectTo(ap) {
        if (!ap) return;
        if (ap.known || page.isOpen(ap)) {
            Network.connect(ap, "");
            page.cancelPassword();
            return;
        }
        page.selectedNetwork = ap;
        page.password = "";
        Qt.callLater(function () { if (pwField) pwField.forceActiveFocus(); });
    }

    function submitPassword() {
        if (!page.selectedNetwork) return;
        Network.connect(page.selectedNetwork, page.password);
        page.cancelPassword();
    }

    function cancelPassword() {
        page.selectedNetwork = null;
        page.password = "";
    }

    Item {
        width: parent.width
        height: 36

        K.QsBack {
            id: back
            anchors { left: parent.left; verticalCenter: parent.verticalCenter }
            onClicked: page.host.back()
        }
        Text {
            anchors { left: back.right; leftMargin: 12; verticalCenter: parent.verticalCenter }
            text: Kairos.I18n.tr("Wi-Fi")
            color: page.ink
            font.family: Tokens.font.family.sans
            font.pixelSize: 18
            font.weight: Font.DemiBold
        }
    }

    Rectangle {
        width: parent.width
        height: 60
        radius: 18
        color: page.dim(0.06)

        Row {
            anchors { left: parent.left; leftMargin: 16; verticalCenter: parent.verticalCenter }
            spacing: 12
            Pill.MaterialIcon {
                anchors.verticalCenter: parent.verticalCenter
                text: "wifi"
                color: Network.wifiEnabled ? page.accent : page.dim(0.6)
                font.pixelSize: 22
            }
            Text {
                anchors.verticalCenter: parent.verticalCenter
                text: Kairos.I18n.tr("Wi-Fi")
                color: page.ink
                font.family: Tokens.font.family.sans
                font.pixelSize: 14
                font.weight: Font.DemiBold
            }
        }

        K.QsSwitch {
            anchors { right: parent.right; rightMargin: 14; verticalCenter: parent.verticalCenter }
            value: Network.wifiEnabled
            onToggled: Network.toggleWifi()
        }
    }

    // Password input popup card when connecting to a secure network
    Rectangle {
        visible: page.selectedNetwork !== null
        width: parent.width
        height: 110
        radius: 18
        color: page.dim(0.09)

        Column {
            anchors.fill: parent
            anchors.margins: 14
            spacing: 10

            Text {
                text: page.selectedNetwork ? (Kairos.I18n.tr("Password for ") + page.selectedNetwork.name) : ""
                color: page.ink
                font.family: Tokens.font.family.sans
                font.pixelSize: 13
                font.weight: Font.DemiBold
            }

            Rectangle {
                width: parent.width
                height: 36
                radius: 10
                color: page.dim(0.12)

                TextInput {
                    id: pwField
                    anchors {
                        left: parent.left; right: parent.right
                        leftMargin: 10; rightMargin: 10
                        verticalCenter: parent.verticalCenter
                    }
                    echoMode: TextInput.Password
                    color: page.ink
                    font.family: Tokens.font.family.sans
                    font.pixelSize: 13
                    onAccepted: page.submitPassword()
                    onTextChanged: page.password = text
                }
            }

            Row {
                anchors.right: parent.right
                spacing: 8

                K.QsAction {
                    text: Kairos.I18n.tr("Cancel")
                    destructive: true
                    onClicked: page.cancelPassword()
                }
                K.QsAction {
                    text: Kairos.I18n.tr("Connect")
                    onClicked: page.submitPassword()
                }
            }
        }
    }

    Text {
        visible: Network.wifiEnabled
        text: Kairos.I18n.tr("Networks")
        color: page.dim(0.55)
        font.family: Tokens.font.family.sans
        font.pixelSize: 12
    }

    Column {
        width: parent.width
        spacing: 8
        visible: Network.wifiEnabled

        Repeater {
            model: Network.networks
            delegate: Rectangle {
                id: netRow
                required property var modelData
                readonly property bool active: netRow.modelData.connected
                width: parent.width
                height: 52
                radius: 16
                color: netRow.active
                    ? Qt.rgba(page.accent.r, page.accent.g, page.accent.b, 0.12)
                    : page.dim(0.05)

                Rectangle {
                    id: netDisc
                    anchors { left: parent.left; leftMargin: 9; verticalCenter: parent.verticalCenter }
                    width: 34
                    height: 34
                    radius: 17
                    color: page.dim(0.10)
                    Pill.MaterialIcon {
                        anchors.centerIn: parent
                        text: "wifi"
                        color: page.dim(0.85)
                        font.pixelSize: 18
                    }
                }

                Column {
                    anchors {
                        left: netDisc.right; leftMargin: 10
                        right: netActions.left; rightMargin: 8
                        verticalCenter: parent.verticalCenter
                    }
                    spacing: 2

                    Row {
                        spacing: 6
                        Text {
                            text: netRow.modelData.name || Kairos.I18n.tr("Hidden Network")
                            color: page.ink
                            font.family: Tokens.font.family.sans
                            font.pixelSize: 13
                            font.weight: Font.DemiBold
                            elide: Text.ElideRight
                        }
                        Pill.MaterialIcon {
                            visible: !page.isOpen(netRow.modelData)
                            anchors.verticalCenter: parent.verticalCenter
                            text: "lock"
                            color: page.dim(0.5)
                            font.pixelSize: 13
                        }
                    }

                    Text {
                        text: netRow.active ? Kairos.I18n.tr("Connected")
                            : (netRow.modelData.known ? Kairos.I18n.tr("Saved") : Math.round((netRow.modelData.signalStrength || 0) * 100) + "%")
                        color: page.dim(0.55)
                        font.family: Tokens.font.family.sans
                        font.pixelSize: 11
                    }
                }

                Row {
                    id: netActions
                    anchors { right: parent.right; rightMargin: 10; verticalCenter: parent.verticalCenter }
                    spacing: 8

                    K.QsAction {
                        visible: netRow.active
                        text: Kairos.I18n.tr("Disconnect")
                        onClicked: Network.disconnectWifi()
                    }

                    K.QsAction {
                        visible: !netRow.active
                        text: Kairos.I18n.tr("Connect")
                        onClicked: page.connectTo(netRow.modelData)
                    }

                    K.QsAction {
                        visible: netRow.modelData.known && !netRow.active
                        text: Kairos.I18n.tr("Forget")
                        destructive: true
                        onClicked: Network.forget(netRow.modelData)
                    }
                }
            }
        }
    }
}
