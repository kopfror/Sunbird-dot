pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import qs.config
import qs.theme
import qs.services

// Sunbird's welcome page: a few first steps and the shortcuts of this desktop.
// Opens by itself at the first login (and at every login while "Show at login" stays on).
// IPC: qs -c sunbird ipc call welcome toggle | open | close
Scope {
    id: root

    property bool open: false
    property string monitor: ""
    // "Show at login": Settings > Shortcuts too (general.welcomeAtLogin)
    readonly property bool atLogin: Config.general.welcomeAtLogin !== false
    readonly property string _file: Paths.stateDir + "/welcome.json"

    function show(): void {
        if (open)
            return;
        monitor = Hypr.focusedMonitor?.name ?? (Quickshell.screens[0]?.name ?? "");
        closing.stop();
        open = true;
    }
    function hide(): void {
        if (!open)
            return;
        open = false;
        closing.restart();
    }
    function toggle(): void {
        open ? hide() : show();
    }
    function setAtLogin(on: bool): void {
        Config.set("general.welcomeAtLogin", on);
    }

    Timer {
        id: closing
        interval: Tokens.anim.duration.normal + 30
    }
    Process {
        id: saver
    }

    // First login: no file yet -> show it (and remember it was seen). After that: only while "Show at login" is on.
    FileView {
        path: root._file
        onLoaded: {
            let off = false;
            try {                               // the choice used to live here: carried over to the settings once
                off = JSON.parse(text()).atLogin === false;
            } catch (e) {}
            if (off) {
                if (Config.general.welcomeAtLogin !== false)
                    root.setAtLogin(false);
                saver.command = ["sh", "-c", "printf '%s' '{\"seen\":true}' > \"$1\"", "sh", root._file];
                saver.running = true;           // carried over: the file no longer decides
            }
            if (!off && root.atLogin)
                startTimer.start();
        }
        onLoadFailed: {                         // the first login: shown, and remembered as seen
            saver.command = ["sh", "-c", "mkdir -p \"$1\" && printf '%s' '{\"seen\":true}' > \"$2\"", "sh",
                             Paths.stateDir, root._file];
            saver.running = true;
            if (root.atLogin)
                startTimer.start();
        }
    }
    Timer {
        id: startTimer
        interval: 2500                          // after the desktop has settled
        onTriggered: if (Quickshell.env("SUNBIRD_NO_WELCOME") !== "1") onceProc.running = true
    }
    // once per login, not after every shell restart (Super+R): a mark in the runtime folder, emptied at log-out
    Process {
        id: onceProc
        command: ["sh", "-c", "f=\"${XDG_RUNTIME_DIR:-/tmp}/sunbird-welcome-shown\"; [ -e \"$f\" ] || { : > \"$f\"; echo show; }"]
        stdout: SplitParser {
            onRead: data => { if (data.trim() === "show") root.show(); }
        }
    }

    LazyLoader {
        active: root.open || closing.running

        WelcomeWindow {
            panel: root
            screen: Quickshell.screens.find(s => s.name === root.monitor) ?? Quickshell.screens[0]
        }
    }

    IpcHandler {
        target: "welcome"

        function toggle(): void { root.toggle() }
        function open(): void { root.show() }
        function close(): void { root.hide() }
        function dontShowAgain(): void { root.setAtLogin(false); root.hide() }
        function showAtLogin(): bool { return root.atLogin }
    }
}
