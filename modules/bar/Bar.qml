import QtQuick
import Quickshell
import qs.config
import "styles/styles.js" as StylesRegistry

// Sunbird bar switcher: instantiates the selected bar style per-screen.
//
// Each style lives under styles/<id>/Style.qml with `required property ShellScreen screen`.
// Unknown or broken style ids fall back to "sunbird" and log a warning.
//
// Switches are debounced and double-buffered across two asynchronous Loaders
// per screen so the previous bar stays visible while the new style incubates
// off the synchronous frame, then unloads cleanly once the new style is Ready.
Scope {
    id: root

    // Resolved style: if unknown in the registry, warn once and fall back to "sunbird".
    readonly property string requestedStyle: Config.bar.style ?? "sunbird"
    readonly property bool isValidStyle: StylesRegistry.hasStyle(requestedStyle)
    readonly property string resolvedStyle: {
        if (!isValidStyle) {
            console.warn(`Bar: unknown style "${requestedStyle}", falling back to "sunbird"`);
            return "sunbird";
        }
        return requestedStyle;
    }

    // Debounced style committed to per-screen loaders. Initial startup commits
    // immediately once Config.ready is true; rapid subsequent switches coalesce.
    property string committedStyle: ""

    Timer {
        id: switchDebounce
        interval: 250
        repeat: false
        onTriggered: {
            if (root.committedStyle !== root.resolvedStyle)
                root.committedStyle = root.resolvedStyle;
        }
    }

    function _scheduleCommit() {
        if (!Config.ready)
            return;
        if (root.committedStyle === "") {
            switchDebounce.stop();
            root.committedStyle = root.resolvedStyle;
            return;
        }
        if (root.committedStyle === root.resolvedStyle) {
            switchDebounce.stop();
            return;
        }
        switchDebounce.restart();
    }

    Connections {
        target: Config
        function onReadyChanged() {
            root._scheduleCommit();
        }
    }

    onResolvedStyleChanged: _scheduleCommit()
    Component.onCompleted: _scheduleCommit()

    // Reclaim QML/JS objects from unloaded bar styles once a switch settles.
    Timer {
        id: gcTimer
        interval: 600
        repeat: false
        onTriggered: gc()
    }

    Variants {
        // Settings > Bars > Show on monitors: all screens, or only the main one
        // (Settings > Display > Main screen; by default the laptop's own, else the first).
        // Wait for config.json, or the default style flashes before the chosen one.
        model: !Config.ready ? []
               : Config.bar.monitors === "primary"
               ? [(Quickshell.screens.find(s => s.name === Config.display.primary) ?? Quickshell.screens.find(s => /^(eDP|LVDS|DSI)/.test(s.name)) ?? Quickshell.screens[0])]
               : Quickshell.screens

        Scope {
            id: perScreen

            required property ShellScreen modelData
            readonly property ShellScreen targetScreen: perScreen.modelData
            readonly property string targetStyle: root.committedStyle

            property int activeSlot: -1
            property int stagingSlot: -1
            property string activeStyleName: ""
            property string stagingStyleName: ""
            property bool fallingBack: false

            function _loaderAt(idx) {
                return idx === 0 ? slot0 : slot1;
            }

            function _unloadSlot(idx) {
                if (idx !== 0 && idx !== 1)
                    return;
                const ldr = _loaderAt(idx);
                if (ldr.source !== "" || ldr.item !== null)
                    ldr.setSource("");
            }

            // Defer old-slot teardown by one event-loop turn so the newly
            // ready bar paints its first frame without teardown work stacked
            // on the same frame.
            property int pendingUnloadSlot: -1
            Timer {
                id: unloadTimer
                interval: 16
                repeat: false
                onTriggered: {
                    const idx = perScreen.pendingUnloadSlot;
                    perScreen.pendingUnloadSlot = -1;
                    if (idx !== -1 && idx !== perScreen.activeSlot && idx !== perScreen.stagingSlot) {
                        perScreen._unloadSlot(idx);
                        gcTimer.restart();
                    }
                }
            }

            function loadStyle(target) {
                if (!target || !targetScreen)
                    return;

                // Already showing this style; cancel any in-flight staging load.
                if (activeStyleName === target && activeSlot !== -1) {
                    if (stagingSlot !== -1) {
                        _unloadSlot(stagingSlot);
                        stagingSlot = -1;
                        stagingStyleName = "";
                    }
                    return;
                }

                // Already incubating this exact style in the staging slot.
                if (stagingSlot !== -1 && stagingStyleName === target)
                    return;

                const nextSlot = (activeSlot === 0) ? 1 : 0;

                // Cancel any pending teardown or previous staging load on nextSlot.
                if (pendingUnloadSlot === nextSlot) {
                    unloadTimer.stop();
                    pendingUnloadSlot = -1;
                }
                _unloadSlot(nextSlot);

                fallingBack = false;
                stagingSlot = nextSlot;
                stagingStyleName = target;
                _loaderAt(nextSlot).setSource(Qt.resolvedUrl(`styles/${target}/Style.qml`), {
                    screen: targetScreen
                });
            }

            function _handleSlotStatus(idx, status) {
                if (idx !== stagingSlot)
                    return;

                if (status === Loader.Ready) {
                    const prevSlot = activeSlot;
                    activeSlot = idx;
                    activeStyleName = stagingStyleName;
                    stagingSlot = -1;
                    stagingStyleName = "";

                    if (prevSlot !== -1 && prevSlot !== idx) {
                        pendingUnloadSlot = prevSlot;
                        unloadTimer.restart();
                    }
                } else if (status === Loader.Error) {
                    const failedStyle = stagingStyleName;
                    console.warn(`Bar: failed to load style "${failedStyle}" on screen ${targetScreen.name}`);
                    _unloadSlot(idx);
                    stagingSlot = -1;
                    stagingStyleName = "";

                    if (failedStyle !== "sunbird" && !fallingBack && activeStyleName !== "sunbird") {
                        console.warn(`Bar: falling back to "sunbird"`);
                        fallingBack = true;
                        stagingSlot = idx;
                        stagingStyleName = "sunbird";
                        _loaderAt(idx).setSource(Qt.resolvedUrl("styles/sunbird/Style.qml"), {
                            screen: targetScreen
                        });
                    }
                }
            }

            onTargetStyleChanged: loadStyle(targetStyle)
            Component.onCompleted: loadStyle(targetStyle)

            Component.onDestruction: {
                unloadTimer.stop();
                pendingUnloadSlot = -1;
                stagingSlot = -1;
                activeSlot = -1;
                slot0.setSource("");
                slot1.setSource("");
            }

            Loader {
                id: slot0
                asynchronous: true
                onStatusChanged: perScreen._handleSlotStatus(0, status)
            }

            Loader {
                id: slot1
                asynchronous: true
                onStatusChanged: perScreen._handleSlotStatus(1, status)
            }
        }
    }
}
