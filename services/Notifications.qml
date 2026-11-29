pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Services.Notifications
import qs.config

// Desktop notification server (org.freedesktop.Notifications, native module).
//
// Starting this service claims the notification bus name; if another daemon
// (dunst, mako, swaync) already owns it, Quickshell logs a warning and no
// notifications arrive here.
//
// - `active`: live Notification objects still open (ObjectModel). Use these
//   for popups/action buttons; call dismiss()/expire() on them or via id.
// - `history`: ListModel of plain copies, newest first, kept after the
//   notification closes. Roles: notifId, appName, appIcon, image, summary,
//   body, urgency ("Low"|"Normal"|"Critical"), time (ms since epoch).
// - `popup(notification)` fires for each new notification unless
//   do-not-disturb is on (critical ones always pop).
Singleton {
    id: root

    readonly property ObjectModel active: server.trackedNotifications
    readonly property int count: server.trackedNotifications.values.length
    readonly property ListModel history: historyModel
    readonly property int historyCount: historyModel.count

    // Persisted in config.json (notifications.doNotDisturb).
    readonly property bool doNotDisturb: Config.notifications.doNotDisturb
    readonly property int timeoutMs: Config.notifications.timeoutMs

    // Whether this process currently owns org.freedesktop.Notifications.
    // Checked shortly after startup and on checkBusOwner(); null = unknown.
    readonly property var ownsBus: _ownerPid < 0 ? null : _ownerPid === Quickshell.processId
    readonly property int busOwnerPid: _ownerPid

    signal popup(Notification notification)

    function checkBusOwner(): void {
        ownerProc.running = true;
    }

    function setDoNotDisturb(on: bool): void {
        Config.set("notifications.doNotDisturb", on);
    }
    function toggleDoNotDisturb(): void {
        setDoNotDisturb(!doNotDisturb);
    }

    function byId(id: int): Notification {
        return server.trackedNotifications.values.find(n => n.id === id) ?? null;
    }
    // Closes an open notification (reason: Dismissed).
    function dismiss(id: int): void {
        byId(id)?.dismiss();
    }
    function dismissAll(): void {
        for (const n of server.trackedNotifications.values.slice())
            n.dismiss();
    }
    // Runs an action by its identifier (e.g. "default").
    function invokeAction(id: int, actionId: string): bool {
        const a = byId(id)?.actions.find(x => x.identifier === actionId);
        if (!a)
            return false;
        a.invoke();
        return true;
    }
    function removeHistory(index: int): void {
        if (index >= 0 && index < historyModel.count)
            historyModel.remove(index);
    }
    function clearHistory(): void {
        historyModel.clear();
    }

    function snapshot(): var {
        return {
            ownsBus: ownsBus,
            busOwnerPid: busOwnerPid,
            active: count,
            history: historyModel.count,
            doNotDisturb: doNotDisturb
        };
    }

    ListModel {
        id: historyModel
    }

    property int _ownerPid: -1

    Process {
        id: ownerProc

        command: ["busctl", "--user", "call", "org.freedesktop.DBus", "/org/freedesktop/DBus", "org.freedesktop.DBus", "GetConnectionUnixProcessID", "s", "org.freedesktop.Notifications"]
        // Output: "u <pid>"; fails when nobody owns the name.
        stdout: StdioCollector {
            onStreamFinished: {
                const m = text.match(/u (\d+)/);
                root._ownerPid = m ? parseInt(m[1]) : 0;
            }
        }
        stderr: StdioCollector {}
    }

    Timer {
        interval: 1500
        running: true
        onTriggered: ownerProc.running = true
    }

    NotificationServer {
        id: server

        keepOnReload: true
        persistenceSupported: true
        bodySupported: true
        bodyMarkupSupported: true
        bodyHyperlinksSupported: true
        bodyImagesSupported: false
        actionsSupported: true
        actionIconsSupported: true
        imageSupported: true

        onNotification: n => {
            n.tracked = true;
            historyModel.insert(0, {
                notifId: n.id,
                appName: n.appName,
                appIcon: n.appIcon,
                image: n.image,
                summary: n.summary,
                body: n.body,
                urgency: NotificationUrgency.toString(n.urgency),
                time: Date.now()
            });
            const limit = Config.notifications.historyLimit;
            while (historyModel.count > limit)
                historyModel.remove(historyModel.count - 1);
            if (!root.doNotDisturb || n.urgency === NotificationUrgency.Critical)
                root.popup(n);
        }
    }
}
