// BlueLineOrb.qml - Blue Line as a globe of LED points with a lit heart, rippled
// by its voice. Drawn on a grid of small LED dots (each cell lit by the brightest
// point that falls in it), with a soft glow on top.
//
// Ported from Roamies by Ken Kai (https://github.com/KenKaiii/Roamies, AGPL-3.0):
// showcase/roamies/jarvis.js (the globe, its heart, the thinking arc) and the LED
// matrix of showcase/roamies/10-dither.js + 12-sidekick.js (3x3 dots with a gap,
// a 5-level palette, the bloom). Renamed and recoloured for Sunbird; the film
// references of the original are removed. This file remains under the AGPL-3.0.
//
// mode: "idle" | "listen" | "think" | "talk"; voice: 0..1 (talking/hearing level,
// -1 = make one up); look: [x, y] in -1..1 (where it faces). appear() plays the
// sparks gathering into the globe.

import QtQuick
import QtQuick.Effects

Item {
    id: root

    property string mode: "idle"
    property real voice: -1
    property var look: [0, 0]
    property int cell: 4                  // screen pixels per LED cell
    property int radius: 18               // globe radius in cells
    property bool running: visible
    // Blue Line's palette: darkest (unlit dot) .. brightest
    property var palette: ["#06142a", "#0f3d82", "#2a7ee0", "#7cc4ff", "#e6f4ff"]
    property real glow: 0.55

    readonly property int gridW: radius * 2 + 10
    readonly property int gridH: radius * 2 + 12
    implicitWidth: gridW * cell
    implicitHeight: gridH * cell

    // ---- the globe's points: spread evenly over a sphere (golden spiral) ----
    function sphere(n) {
        const out = [];
        for (let i = 0; i < n; i++) {
            const y = 1 - (2 * (i + 0.5)) / n, r = Math.sqrt(1 - y * y), a = i * 2.39996;
            out.push([Math.cos(a) * r, y, Math.sin(a) * r]);
        }
        return out;
    }
    readonly property var dots: sphere(radius < 9 ? 260 : 520)
    // where each point starts when it appears (scattered sparks)
    property var sparks: []
    property real appearAt: -1            // seconds of the clock when appear() ran

    function appear() {
        const s = [];
        for (let i = 0; i < root.dots.length; i++) {
            const a = Math.random() * Math.PI * 2, d = 1.1 + Math.random() * 0.9;
            s.push([Math.cos(a) * d, Math.sin(a) * d * 0.8, Math.random() * 0.35]);
        }
        root.sparks = s;
        root.appearAt = root.t;
    }

    // ---- state the drawing reads ----
    property real t: 0
    property real spin: 0
    property real open: 1                 // the heart's blink (1 open, 0 closed)
    property real nextBlink: 3

    function clamp(v, a, b) { return v < a ? a : v > b ? b : v; }
    function smooth(x) { return x <= 0 ? 0 : x >= 1 ? 1 : x * x * (3 - 2 * x); }

    // Voice level: rises while it talks or hears, a slow breath otherwise.
    function level() {
        const t = root.t;
        if ((root.mode === "talk" || root.mode === "listen") && root.voice >= 0)
            return clamp(0.3 + root.voice * 0.9, 0, 1);
        if (root.mode === "talk")
            return clamp(0.45 + 0.35 * Math.abs(Math.sin(t * 11.3)) * Math.abs(Math.sin(t * 2.9 + 1)) + 0.2 * Math.sin(t * 23), 0, 1);
        if (root.mode === "listen")
            return clamp(0.35 + 0.3 * Math.abs(Math.sin(t * 4.1)), 0, 1);
        if (root.mode === "think")
            return 0.25;
        return 0.12 + 0.05 * Math.sin(t * 1.4);
    }

    Timer {
        interval: 33
        repeat: true
        running: root.running
        onTriggered: {
            const dt = interval / 1000;
            root.t += dt;
            root.spin += (root.mode === "think" ? 1.6 : 0.32) * dt;
            if (root.t > root.nextBlink) {             // blink now and then
                root.open = 0;
                root.nextBlink = root.t + 2.5 + Math.random() * 3;
            } else {
                root.open = Math.min(1, root.open + dt * 7);
            }
            canvas.requestPaint();
        }
    }

    Canvas {
        id: canvas
        anchors.fill: parent
        renderStrategy: Canvas.Cooperative

        onPaint: {
            const ctx = getContext("2d");
            ctx.reset();
            const L = root.palette.length - 1, P = root.cell, t = root.t;
            const buf = {};                            // cell -> brightest level
            const put = (x, y, l) => {
                const gx = Math.round(x), gy = Math.round(y);
                if (gx < 0 || gy < 0 || gx >= root.gridW || gy >= root.gridH)
                    return;
                const k = gy * 1024 + gx;
                if ((buf[k] === undefined ? -1 : buf[k]) < l)
                    buf[k] = l;
            };
            const cx = root.gridW / 2, cy = root.radius + 4, rad = root.radius;
            const v = root.level(), mode = root.mode;
            const look = root.look || [0, 0];
            // appearing: 0..1 over 0.7 s (1 = settled)
            const ap = root.appearAt < 0 ? 1 : root.clamp((t - root.appearAt) / 0.7, 0, 1);

            const yaw = root.spin + look[0] * 0.5, pitch = -0.42 + look[1] * 0.25;
            const cyw = Math.cos(yaw), syw = Math.sin(yaw), cp = Math.cos(pitch), sp = Math.sin(pitch);
            const breath = 1 + 0.015 * Math.sin(t * 1.4);
            const wavy = mode === "talk" || mode === "listen" ? v : 0.12;
            const dots = root.dots, sparks = root.sparks;
            for (let i = 0; i < dots.length; i++) {
                const p = dots[i];
                // ripples run over the surface: the voice raises them
                const band = Math.sin(p[1] * 7 - t * (mode === "talk" ? 9 : 3)) * 0.5
                           + Math.sin(Math.atan2(p[2], p[0]) * 5 + t * 4) * 0.5;
                const r = rad * breath * (1 + wavy * 0.16 * band);
                let x = p[0] * cyw + p[2] * syw, z = -p[0] * syw + p[2] * cyw;
                const y = p[1] * cp - z * sp;
                z = p[1] * sp + z * cp;
                let px = cx + x * r, py = cy + y * r;
                if (ap < 1 && sparks.length === dots.length) {   // a spark flying in
                    const s = sparks[i], k = root.smooth(root.clamp((ap - s[2]) / (1 - s[2]), 0, 1));
                    px = cx + s[0] * rad + (px - cx - s[0] * rad) * k;
                    py = cy + s[1] * rad + (py - cy - s[1] * rad) * k;
                    if (k < 1) {
                        put(px, py, k < 0.5 ? 3 : 2);
                        continue;
                    }
                }
                if (z < -0.15) {               // the back half: dim, every other cell
                    if (((Math.floor(px) + Math.floor(py)) & 1) === 0)
                        put(px, py, 1);
                    continue;
                }
                // lit from the top left, brighter toward the viewer and on a ripple crest
                const lam = root.clamp(-x * 0.45 - y * 0.6 + z * 0.66, 0, 1);
                const lv = 1 + lam * 1.6 + Math.max(0, band) * wavy * 1.4 + (z > 0.7 ? 0.4 : 0);
                put(px, py, root.clamp(Math.round(lv), 1, L - 1));
            }
            if (ap > 0.6) {
                // the heart: a bright core that swells with the voice and closes on a blink
                const hr = Math.max(1, Math.round(rad * (0.17 + v * 0.07)));
                const hx = Math.round(cx + look[0] * rad * 0.18), hy = Math.round(cy + look[1] * rad * 0.14);
                const hh = Math.max(0, Math.round(hr * Math.min(1, root.open)));
                for (let yy = -hr - 1; yy <= hr + 1; yy++)
                    for (let xx = -hr - 1; xx <= hr + 1; xx++) {
                        const d = Math.hypot(xx / (hr + 0.5), yy / (hh + 0.5 || 0.5));
                        if (d > 1.35)
                            continue;
                        put(hx + xx, hy + yy, d < 0.55 ? L : d < 1 ? L - 1 : 2);
                    }
                if (hh === 0)
                    for (let xx = -hr; xx <= hr; xx++)
                        put(hx + xx, hy, L);
            }
            // thinking: a short arc of light sweeping round the globe
            if (mode === "think")
                for (let i = 0; i < 10; i++) {
                    const a = t * 3.2 - i * 0.07;
                    put(cx + Math.cos(a) * (rad + 2), cy + Math.sin(a) * (rad + 2) * 0.96, i < 3 ? L : i < 6 ? L - 1 : 2);
                }
            // the projector base: a short dashed line under the globe
            const by = cy + rad + 5, half = Math.round(rad * 0.5 * root.smooth(ap));
            for (let xx = -half; xx <= half; xx++)
                if (xx % 3 !== 0)
                    put(cx + xx, by, Math.abs(xx) < half * 0.5 ? 2 : 1);

            // LED matrix: each lit cell is a rounded square dot, a dark gap round it
            for (const k in buf) {
                const gx = k % 1024, gy = Math.floor(k / 1024);
                ctx.fillStyle = root.palette[buf[k]];
                ctx.fillRect(gx * P, gy * P, P - 1, P - 1);
            }
        }
    }

    // bloom: a blurred copy of the dots added on top
    MultiEffect {
        anchors.fill: canvas
        source: canvas
        blurEnabled: true
        blur: 0.8
        blurMax: 24
        brightness: 0.15
        opacity: root.glow
    }
}
