pragma Singleton

import QtQuick
import Quickshell

Singleton {
    id: root

    readonly property bool refreshing: false
    readonly property var toolIds: ["claude", "codex", "opencode"]

    function tool(name) {
        return {
            has: false,
            fresh: false,
            pct5h: 0,
            pct7d: 0,
            blocked: false,
            tokens: "",
            rate: "",
            reset5h: 0,
            reset7d: 0,
            today: 0,
            recent: [],
            plan: "",
            buckets: [],
            windows: [],
            primaryPct: 0,
            primaryLabel: "",
            primaryReset: 0,
            quotaPct: 0,
            quotaLabel: "",
            status: "",
            limitReachedType: "",
            model: "",
            models: []
        };
    }

    function reload(tools) {}
    function refresh() {}
}
