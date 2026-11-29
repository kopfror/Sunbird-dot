pragma Singleton

import QtQuick
import Quickshell

Singleton {
    id: root

    readonly property bool available: false
    readonly property bool up: false
    readonly property bool signedOut: true
    readonly property bool busy: false
    readonly property bool exitNodeActive: false
    readonly property string exitNodeName: ""
    readonly property string hostName: ""
    readonly property string ip4: ""
    readonly property int peersOnline: 0
    readonly property int peersTotal: 0
    readonly property bool needsOperator: false
    readonly property var health: []
    readonly property var exitNodes: []
    readonly property bool prefsKnown: false
    readonly property bool allowLan: false
    readonly property bool advertisingExit: false
    readonly property string lastError: ""

    function setActive(client, active) {}
    function turnOn() {}
    function turnOff() {}
    function authorise() {}
    function copyIp() {}
    function openAdmin() {}
    function stopExitNode() {}
    function useExitNode(node) {}
    function setAllowLan(on) {}
    function setAdvertiseExit(on) {}
}
