.pragma library

// Pure helpers for the Display page: parsing `hyprctl -j monitors`,
// geometry (logical size, snapping) and Lua generation for hl.monitor().
// No side effects here; DisplayPage.qml runs the commands.

// "1920x1080@144.00Hz" -> { w: 1920, h: 1080, r: 144.0 }
function parseMode(s) {
    const m = /^(\d+)x(\d+)@([\d.]+)/.exec(String(s));
    return m ? { w: +m[1], h: +m[2], r: +m[3] } : null;
}

// Refresh rate as written in the config and shown in the UI:
// 144.00 -> "144", 75.03 -> "75", 59.94 -> "59.94".
function fmtRate(r) {
    if (Math.abs(r - Math.round(r)) < 0.05)
        return String(Math.round(r));
    return String(Math.round(r * 100) / 100);
}

function fmtScale(s) {
    return String(Math.round(s * 1000) / 1000);
}

function isBuiltin(name) {
    return /^(eDP|LVDS|DSI)-/.test(String(name));
}

// Distinct resolutions of a monitor, biggest first: ["1920x1080", ...]
function resolutions(mon) {
    const out = [];
    for (const s of mon.availableModes || []) {
        const m = parseMode(s);
        if (!m)
            continue;
        const key = m.w + "x" + m.h;
        if (out.indexOf(key) < 0)
            out.push(key);
    }
    out.sort((a, b) => {
        const [aw, ah] = a.split("x").map(Number);
        const [bw, bh] = b.split("x").map(Number);
        return bw * bh - aw * ah || bw - aw;
    });
    if (out.length === 0 && mon.width)
        out.push(mon.width + "x" + mon.height);
    return out;
}

// Refresh rates (numbers, highest first) available for one resolution.
function rates(mon, res) {
    const out = [];
    for (const s of mon.availableModes || []) {
        const m = parseMode(s);
        if (m && m.w + "x" + m.h === res && !out.some(r => fmtRate(r) === fmtRate(m.r)))
            out.push(m.r);
    }
    out.sort((a, b) => b - a);
    return out;
}

function nearestRate(list, r) {
    let best = r;
    let d = Infinity;
    for (const x of list) {
        if (Math.abs(x - r) < d) {
            d = Math.abs(x - r);
            best = x;
        }
    }
    return best;
}

// Live hyprctl monitor object -> editable state.
function stateFrom(mon) {
    const res = mon.width + "x" + mon.height;
    return {
        name: mon.name,
        res: res,
        rate: nearestRate(rates(mon, res), mon.refreshRate),
        x: mon.x,
        y: mon.y,
        scale: mon.scale,
        transform: mon.transform || 0,
        mirror: (mon.mirrorOf && mon.mirrorOf !== "none") ? mon.mirrorOf : ""
    };
}

// Size in layout (logical) pixels: pixel size / scale, swapped when rotated
// by 90 or 270 degrees (transform 1, 3, 5, 7).
function logicalSize(st) {
    if (!st)
        return { w: 0, h: 0 };
    const [w, h] = st.res.split("x").map(Number);
    const lw = Math.round(w / st.scale);
    const lh = Math.round(h / st.scale);
    return (st.transform % 2 === 1) ? { w: lh, h: lw } : { w: lw, h: lh };
}

function rect(st) {
    if (!st)
        return { x: 0, y: 0, w: 0, h: 0 };
    const s = logicalSize(st);
    return { x: st.x, y: st.y, w: s.w, h: s.h };
}

function overlaps(a, b) {
    return a.x < b.x + b.w && b.x < a.x + a.w && a.y < b.y + b.h && b.y < a.y + a.h;
}

// Snap a dragged box (size w x h, wanted top-left rx, ry) so it touches one
// of the other boxes edge to edge, with no gap and no overlap. Along the
// touching edge it snaps to start/end/centre alignment when within `tol`
// layout pixels. Returns { x, y } (integers). `others` is an array of rects.
function snap(rx, ry, w, h, others, tol) {
    if (others.length === 0)
        return { x: Math.round(rx), y: Math.round(ry) };

    function along(v, size, start, len) {
        // keep at least some overlap with the neighbour's edge
        const lo = start - size + 1;
        const hi = start + len - 1;
        let p = Math.min(hi, Math.max(lo, v));
        const cands = [start, start + len - size, start + (len - size) / 2];
        let best = null;
        let bd = tol;
        for (const c of cands) {
            const d = Math.abs(c - p);
            if (d <= bd) {
                bd = d;
                best = c;
            }
        }
        if (best !== null)
            p = best;
        return Math.round(p);
    }

    let best = null;
    for (const o of others) {
        const places = [
            { x: o.x - w, y: along(ry, h, o.y, o.h) },        // left of o
            { x: o.x + o.w, y: along(ry, h, o.y, o.h) },      // right of o
            { x: along(rx, w, o.x, o.w), y: o.y - h },        // above o
            { x: along(rx, w, o.x, o.w), y: o.y + o.h }       // below o
        ];
        for (const p of places) {
            const r = { x: p.x, y: p.y, w: w, h: h };
            if (others.some(q => overlaps(r, q)))
                continue;
            const d = Math.hypot(p.x - rx, p.y - ry);
            if (!best || d < best.d)
                best = { x: p.x, y: p.y, d: d };
        }
    }
    return best ? { x: best.x, y: best.y } : { x: Math.round(rx), y: Math.round(ry) };
}

// Place `st` beside `ref` ("left" | "right" | "above" | "below"), centred.
function placeBeside(st, ref, side) {
    const a = logicalSize(st);
    const b = rect(ref);
    switch (side) {
    case "left":
        return { x: b.x - a.w, y: b.y + Math.round((b.h - a.h) / 2) };
    case "right":
        return { x: b.x + b.w, y: b.y + Math.round((b.h - a.h) / 2) };
    case "above":
        return { x: b.x + Math.round((b.w - a.w) / 2), y: b.y - a.h };
    default:
        return { x: b.x + Math.round((b.w - a.w) / 2), y: b.y + b.h };
    }
}

// Which side of `ref` is `st` on? "" when they overlap.
function sideOf(st, ref) {
    if (!st || !ref)
        return "";
    const a = rect(st);
    const b = rect(ref);
    if (a.x + a.w <= b.x)
        return "left";
    if (a.x >= b.x + b.w)
        return "right";
    if (a.y + a.h <= b.y)
        return "above";
    if (a.y >= b.y + b.h)
        return "below";
    return "";
}

function luaStr(s) {
    return '"' + String(s).replace(/\\/g, "\\\\").replace(/"/g, '\\"') + '"';
}

// One hl.monitor({...}) call for a monitor state.
function luaLine(st) {
    let s = "hl.monitor({ output = " + luaStr(st.name)
        + ", mode = " + luaStr(st.res + "@" + fmtRate(st.rate))
        + ", position = " + luaStr(st.x + "x" + st.y)
        + ", scale = " + fmtScale(st.scale);
    if (st.transform)
        s += ", transform = " + st.transform;
    if (st.mirror)
        s += ", mirror = " + luaStr(st.mirror);
    return s + " })";
}

// Built-in screen first, then by name, so the output is stable.
function sortedNames(states) {
    return Object.keys(states).sort((a, b) => (isBuiltin(b) - isBuiltin(a)) || (a < b ? -1 : a > b ? 1 : 0));
}

function luaAll(states) {
    return sortedNames(states).map(n => luaLine(states[n])).join("\n");
}

// Full text of ~/.config/sunbird/monitors.lua.
function monitorsFile(states) {
    return "-- Written by Sunbird Settings > Display. Loaded from hyprland.lua with dofile().\n"
        + "-- Edits here are overwritten the next time Apply is pressed.\n"
        + luaAll(states) + "\n";
}

function clone(o) {
    return JSON.parse(JSON.stringify(o));
}
