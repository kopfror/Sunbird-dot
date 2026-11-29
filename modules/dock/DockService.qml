pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Hyprland
import qs.config
import qs.services
import "lib/dock.js" as DockList

Singleton {
    id: root

    // ── Pinned Apps ──────────────────────────────────────────────────────────
    readonly property var starterPins: ["kitty", "firefox", "org.gnome.Nautilus"]

    function normalizedPins(values) {
        const out = [];
        for (const value of Array.from(values ?? [])) {
            const id = root.canonicalId(value?.desktop_id ?? value?.id ?? value);
            if (id.length > 0 && !out.includes(id))
                out.push(id);
        }
        return out;
    }

    function pinnedOrStarter() {
        const p = root.normalizedPins(Config.dock.pinned);
        if (p.length > 0)
            return p;
        const available = [];
        for (const id of root.starterPins) {
            if (Apps.byId(id) || Apps.guess(id) || DesktopEntries.heuristicLookup(id))
                available.push(id);
        }
        return available.length > 0 ? available : ["kitty"];
    }

    function setPinned(array) {
        Config.set("dock.pinned", root.normalizedPins(array));
    }

    function pin(className) {
        const pins = root.pinnedOrStarter();
        const id = root.canonicalId(className);
        if (id.length > 0 && !pins.includes(id)) {
            root.setPinned(pins.concat([id]));
        }
    }

    function unpin(className) {
        const id = root.canonicalId(className);
        const pins = root.pinnedOrStarter().filter(p => p !== id);
        root.setPinned(pins);
    }

    function togglePin(className) {
        const pins = root.pinnedOrStarter();
        const id = root.canonicalId(className);
        if (pins.includes(id))
            root.unpin(id);
        else
            root.pin(id);
    }

    // ── Canonical Application Resolution ─────────────────────────────────────
    property var _canonicalIds: new Map()

    function plainId(value) {
        return String(value ?? "").trim().replace(/\.desktop$/i, "");
    }

    function entryFor(value) {
        const id = root.plainId(value);
        return Apps.byId(id) || Apps.guess(id) || DesktopEntries.heuristicLookup(id);
    }

    function canonicalId(value) {
        const id = root.plainId(value);
        if (id.length === 0)
            return "";
        const key = id.toLowerCase();
        if (root._canonicalIds.has(key))
            return root._canonicalIds.get(key);
        const entry = root.entryFor(id);
        const canonical = entry?.id ? root.plainId(entry.id) : key;
        root._canonicalIds.set(key, canonical);
        return canonical;
    }

    function sameApp(a, b) {
        const left = root.canonicalId(a);
        return left.length > 0 && left === root.canonicalId(b);
    }

    function iconFor(className) {
        const id = root.canonicalId(className);
        const entry = root.entryFor(id);
        const iconName = (entry && entry.icon) ? entry.icon : id;
        return Quickshell.iconPath(iconName)
            || Quickshell.iconPath(id)
            || Quickshell.iconPath(className)
            || Quickshell.iconPath("application-x-executable")
            || "";
    }

    function nameFor(className) {
        const id = root.canonicalId(className);
        const entry = root.entryFor(id);
        return (entry && entry.name) ? entry.name : className;
    }

    // ── Clients / Windows tracking from Hyprland ─────────────────────────────
    readonly property var toplevels: Hypr.toplevelsModel?.values ?? []

    readonly property var clients: {
        const list = root.toplevels;
        const result = [];
        for (let i = 0; i < list.length; ++i) {
            const t = list[i];
            const cls = t.lastIpcObject?.class || "";
            const cid = root.canonicalId(cls);
            if (cid.length > 0) {
                result.push({
                    className: cid,
                    rawClass: cls,
                    address: t.address,
                    title: t.title || "",
                    toplevel: t
                });
            }
        }
        return result;
    }

    readonly property string activeClass: {
        const win = Hypr.activeWindow;
        if (!win) return "";
        const cls = win.lastIpcObject?.class || "";
        return root.canonicalId(cls);
    }

    function countFor(className) {
        const cid = root.canonicalId(className);
        let n = 0;
        const list = root.clients;
        for (let i = 0; i < list.length; ++i) {
            if (list[i].className === cid)
                n++;
        }
        return n;
    }

    function resolve(pinned, activeClients) {
        const canonicalPins = root.normalizedPins(pinned);
        const source = activeClients === undefined ? root.clients : activeClients;
        const canonicalClients = Array.from(source ?? []).map(client => ({
            className: root.canonicalId(client.className),
            address: client.address
        })).filter(client => client.className.length > 0);
        return DockList.resolve(canonicalPins, canonicalClients);
    }

    // ── Application Activation & Launching ───────────────────────────────────
    function launch(className) {
        const entry = root.entryFor(className);
        if (entry) {
            Apps.launch(entry);
        } else {
            Quickshell.execDetached([className]);
        }
    }

    function activate(className) {
        const cid = root.canonicalId(className);
        const matches = root.clients.filter(c => c.className === cid);
        if (matches.length === 0) {
            root.launch(cid);
            return;
        }

        const activeWin = Hypr.activeWindow;
        const activeAddr = activeWin?.address ?? "";
        const idx = matches.findIndex(m => m.address === activeAddr);
        let target;
        if (idx >= 0) {
            target = matches[(idx + 1) % matches.length];
        } else {
            const focusedWsId = Hypr.focusedWorkspaceId;
            target = matches.find(m => m.toplevel?.lastIpcObject?.workspace?.id === focusedWsId) || matches[0];
        }

        if (target) {
            if (typeof target.toplevel?.focus === "function") {
                target.toplevel.focus();
            } else {
                Hypr.dispatch("focuswindow address:" + target.address);
            }
        }
    }

    function closeAll(className) {
        const cid = root.canonicalId(className);
        const matches = root.clients.filter(c => c.className === cid);
        for (const m of matches) {
            if (typeof m.toplevel?.close === "function") {
                m.toplevel.close();
            } else {
                Hypr.dispatch("closewindow address:" + m.address);
            }
        }
    }

    // ── Right-Click Context Menu State ───────────────────────────────────────
    property string menuClass: ""
    property bool menuPinned: false
    property int menuCount: 0
    property real menuGx: 0
    property real menuGy: 0
    property string menuScreen: ""
    property string menuEdge: "bottom"
    property real menuEdgeClear: 54
    readonly property bool menuOpen: root.menuClass !== ""

    function openMenu(className, pinned, count, gx, gy, screenName, edge, edgeClear) {
        root.menuClass = className;
        root.menuPinned = pinned;
        root.menuCount = count;
        root.menuGx = gx;
        root.menuGy = gy;
        root.menuScreen = screenName;
        root.menuEdge = edge;
        root.menuEdgeClear = edgeClear;
    }

    function closeMenu() {
        root.menuClass = "";
    }

    function menuActOpen() {
        if (root.menuCount > 0)
            root.launch(root.menuClass);
        else
            root.activate(root.menuClass);
        root.closeMenu();
    }

    function menuActPin() {
        root.togglePin(root.menuClass);
        root.closeMenu();
    }

    function menuActClose() {
        root.closeAll(root.menuClass);
        root.closeMenu();
    }
}
