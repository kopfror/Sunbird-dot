pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import qs.config

// Desktop applications (native DesktopEntries) with search and launch
// counting. Launch counts persist to ~/.local/state/sunbird/app-usage.json
// (written only when something is launched).
//
// Entries are DesktopEntry objects: id, name, genericName, comment, icon,
// keywords, categories, runInTerminal, actions, execute().
Singleton {
    id: root

    // Visible applications sorted by name.
    readonly property list<DesktopEntry> list: DesktopEntries.applications.values.filter(a => !a.noDisplay).sort((a, b) => a.name.localeCompare(b.name))
    readonly property int count: list.length

    // Search by name (prefix > word prefix > substring > fuzzy subsequence),
    // then genericName/keywords/comment. Ties and empty queries are ordered by
    // launch count when Config.launcher.sortByUsage is on.
    // Returns at most `limit` entries (<= 0 for all).
    function search(query: string, limit: int): list<DesktopEntry> {
        const q = query.trim().toLowerCase();
        const byUsage = Config.launcher.sortByUsage;
        const scored = [];
        for (const app of list) {
            let s = q.length === 0 ? 1 : _score(app, q);
            if (s <= 0)
                continue;
            if (byUsage)
                s += 25 * Math.log2(1 + usageCount(app.id));
            scored.push({
                app: app,
                s: s
            });
        }
        scored.sort((a, b) => (b.s - a.s) || a.app.name.localeCompare(b.app.name));
        const out = scored.map(x => x.app);
        return limit > 0 ? out.slice(0, limit) : out;
    }

    // Launches an entry (or one of its DesktopAction objects via action.execute()).
    // Terminal apps are wrapped in Config.general.terminal.
    function launch(app: DesktopEntry): void {
        if (!app)
            return;
        _bump(app.id);
        if (app.runInTerminal)
            Quickshell.execDetached([Config.general.terminal, "-e", ...app.command]);
        else
            app.execute();
    }
    function launchById(id: string): bool {
        const app = DesktopEntries.byId(id);
        if (!app)
            return false;
        launch(app);
        return true;
    }
    function byId(id: string): DesktopEntry {
        return DesktopEntries.byId(id);
    }
    // Best-effort lookup from a window class / app id (for icons in bars).
    function guess(name: string): DesktopEntry {
        return DesktopEntries.heuristicLookup(name);
    }
    function usageCount(id: string): int {
        return _usage.counts?.[id] ?? 0;
    }

    function snapshot(): var {
        return {
            count: count,
            usageEntries: Object.keys(_usage.counts ?? {}).length,
            usageFileLoaded: usageFile.loaded,
            sample: search("", 3).map(a => a.id)
        };
    }

    // ---- internals ----------------------------------------------------------

    property var _usage: ({
            counts: {},
            last: {}
        })

    function _bump(id: string): void {
        const u = {
            counts: Object.assign({}, _usage.counts),
            last: Object.assign({}, _usage.last)
        };
        u.counts[id] = (u.counts[id] ?? 0) + 1;
        u.last[id] = Date.now();
        _usage = u;
        usageFile.setText(JSON.stringify(u, null, 2));
    }

    function _score(app: DesktopEntry, q: string): real {
        const name = app.name.toLowerCase();
        if (name === q)
            return 1000;
        if (name.startsWith(q))
            return 800 - name.length;
        if (name.split(/[\s\-_.]+/).some(w => w.startsWith(q)))
            return 600 - name.length;
        if (name.includes(q))
            return 400 - name.indexOf(q);
        const fz = _fuzzy(name, q);
        if (fz > 0)
            return 200 + fz;
        const extra = [app.genericName, app.comment, app.id, ...(app.keywords ?? [])].join(" ").toLowerCase();
        if (q.length > 1 && extra.includes(q))
            return 100;
        return 0;
    }

    // Subsequence match; returns 1..100 (tighter = higher) or 0.
    function _fuzzy(text: string, q: string): real {
        let ti = 0, first = -1, last = -1;
        for (const ch of q) {
            ti = text.indexOf(ch, ti);
            if (ti < 0)
                return 0;
            if (first < 0)
                first = ti;
            last = ti++;
        }
        const span = last - first + 1;
        return Math.max(1, 100 - (span - q.length) * 5 - first);
    }

    FileView {
        id: usageFile

        path: Paths.appUsageFile
        printErrors: false
        atomicWrites: true

        onLoaded: {
            try {
                const u = JSON.parse(text());
                root._usage = {
                    counts: u.counts ?? {},
                    last: u.last ?? {}
                };
            } catch (e) {
                console.warn(`Apps: ignoring malformed ${path}: ${e}`);
            }
        }
    }
}
