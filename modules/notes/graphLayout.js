.pragma library

// Force-directed graph layout (exact for <= 180 nodes, Barnes-Hut quadtree for
// large vaults up to 2000+ nodes), Arabic-friendly search matching, and
// lightweight Markdown + [[wikilink]] -> Qt RichText renderer.

// ---- Direction & Arabic normalization --------------------------------------

function _isStrongRtl(code) {
    return (code >= 0x0590 && code <= 0x08FF)
        || (code >= 0xFB1D && code <= 0xFDFF)
        || (code >= 0xFE70 && code <= 0xFEFF)
        || code === 0x200F || code === 0x2067;
}

function _isStrongLtr(code) {
    return (code >= 0x0041 && code <= 0x005A)
        || (code >= 0x0061 && code <= 0x007A)
        || (code >= 0x00C0 && code <= 0x00D6)
        || (code >= 0x00D8 && code <= 0x00F6)
        || (code >= 0x00F8 && code <= 0x02B8)
        || (code >= 0x0370 && code <= 0x058F)
        || code === 0x200E || code === 0x2066;
}

function isRtl(text) {
    if (!text)
        return false;
    const s = String(text);
    for (let i = 0; i < s.length; i++) {
        const c = s.charCodeAt(i);
        if (_isStrongRtl(c))
            return true;
        if (_isStrongLtr(c))
            return false;
    }
    return false;
}

function normSearch(text) {
    if (!text)
        return "";
    return String(text)
        .replace(/[\u0640\u064B-\u065F\u0670]/g, "")
        .replace(/[أإآٱ]/g, "ا")
        .replace(/ة/g, "ه")
        .replace(/ى/g, "ي")
        .toLowerCase();
}

// ---- Force-directed layout -------------------------------------------------

function createSimulation(rawNodes, rawEdges) {
    const n = rawNodes ? rawNodes.length : 0;
    const x = new Float32Array(n);
    const y = new Float32Array(n);
    const vx = new Float32Array(n);
    const vy = new Float32Array(n);
    const radius = new Float32Array(n);
    const degree = new Int32Array(n);
    const ghost = new Uint8Array(n);
    const colorBucket = new Uint8Array(n);

    const idToIdx = {};
    const adj = new Array(n);
    const searchHaystack = new Array(n);
    const titles = new Array(n);
    const ids = new Array(n);
    const paths = new Array(n);
    const tagsList = new Array(n);

    // Golden-angle spiral placement scaled to vault size so initial overlap is low
    const goldenAngle = 2.399963229728653;
    const spread = n > 200 ? 18 : 26;

    let maxDegree = 1;
    for (let i = 0; i < n; i++) {
        const nd = rawNodes[i];
        const id = String(nd.id || "");
        const title = String(nd.title || id);
        const deg = Number(nd.size || 0);
        if (deg > maxDegree)
            maxDegree = deg;
        idToIdx[id] = i;
        ids[i] = id;
        titles[i] = title;
        paths[i] = String(nd.path || "");
        const tgs = Array.isArray(nd.tags) ? nd.tags : [];
        tagsList[i] = tgs;
        degree[i] = deg;
        ghost[i] = nd.ghost ? 1 : 0;
        adj[i] = [];

        // Radius scales smoothly with link count
        radius[i] = nd.ghost
            ? Math.min(9, 4.5 + Math.sqrt(deg) * 1.4)
            : Math.min(18, 5.5 + Math.sqrt(deg) * 2.6);

        // Assign subtle theme colour bucket by primary tag or degree
        if (nd.ghost) {
            colorBucket[i] = 3;
        } else if (deg >= 6) {
            colorBucket[i] = 0; // primary hub
        } else if (tgs.length > 0) {
            let h = 0;
            const s = String(tgs[0]);
            for (let k = 0; k < s.length; k++)
                h = ((h << 5) - h + s.charCodeAt(k)) | 0;
            colorBucket[i] = Math.abs(h) % 3;
        } else {
            colorBucket[i] = 1;
        }

        const r = spread * Math.sqrt(i + 1);
        const angle = i * goldenAngle;
        x[i] = Math.cos(angle) * r;
        y[i] = Math.sin(angle) * r;

        searchHaystack[i] = normSearch(title + " " + id + " " + tgs.join(" "));
    }

    const edgeSrcList = [];
    const edgeDstList = [];
    for (let i = 0; i < (rawEdges ? rawEdges.length : 0); i++) {
        const e = rawEdges[i];
        const si = idToIdx[e.source];
        const di = idToIdx[e.target];
        if (si === undefined || di === undefined || si === di)
            continue;
        edgeSrcList.push(si);
        edgeDstList.push(di);
        adj[si].push(di);
        adj[di].push(si);
    }

    const m = edgeSrcList.length;
    const edgeSrc = new Int32Array(m);
    const edgeDst = new Int32Array(m);
    for (let i = 0; i < m; i++) {
        edgeSrc[i] = edgeSrcList[i];
        edgeDst[i] = edgeDstList[i];
    }

    // Precompute sorted indices by degree descending for fast label selection
    const byDegree = new Int32Array(n);
    for (let i = 0; i < n; i++)
        byDegree[i] = i;
    const tmpOrder = Array.from(byDegree);
    tmpOrder.sort(function(a, b) {
        if (ghost[a] !== ghost[b])
            return ghost[a] - ghost[b];
        return degree[b] - degree[a];
    });
    for (let i = 0; i < n; i++)
        byDegree[i] = tmpOrder[i];

    return {
        n: n,
        m: m,
        x: x,
        y: y,
        vx: vx,
        vy: vy,
        radius: radius,
        degree: degree,
        ghost: ghost,
        colorBucket: colorBucket,
        edgeSrc: edgeSrc,
        edgeDst: edgeDst,
        adj: adj,
        idToIdx: idToIdx,
        ids: ids,
        titles: titles,
        paths: paths,
        tagsList: tagsList,
        searchHaystack: searchHaystack,
        byDegree: byDegree,
        maxDegree: maxDegree,
        alpha: 1.0,
        alphaMin: 0.015,
        alphaDecay: n > 500 ? 0.962 : 0.978,
        tickCount: 0,
        maxTicks: n > 500 ? 120 : 210,
        pinned: -1,
        // Fast O(N) spatial-grid scratch buffers (used when n > 180)
        _gridMass: n > 180 ? new Float32Array(256) : null,
        _gridCx: n > 180 ? new Float32Array(256) : null,
        _gridCy: n > 180 ? new Float32Array(256) : null,
        _cellHead: n > 180 ? new Int32Array(1024) : null,
        _nodeNext: n > 180 ? new Int32Array(n) : null
    };
}

function _stepSpatialGrid(sim, repulse) {
    // Two-level O(N) repulsion tuned for QV4:
    //   1) 16x16 macro-grid (coarse long-range repulsion across all bins)
    //   2) 32x32 fine linked-list grid (short-range neighbour separation, capped per cell)
    const n = sim.n;
    const x = sim.x;
    const y = sim.y;
    const vx = sim.vx;
    const vy = sim.vy;
    const kRep = repulse * sim.alpha;

    let minX = x[0], maxX = x[0], minY = y[0], maxY = y[0];
    for (let i = 1; i < n; i++) {
        const xi = x[i], yi = y[i];
        if (xi < minX) minX = xi;
        if (xi > maxX) maxX = xi;
        if (yi < minY) minY = yi;
        if (yi > maxY) maxY = yi;
    }
    const spanX = Math.max(maxX - minX, 40.0) + 1.0;
    const spanY = Math.max(maxY - minY, 40.0) + 1.0;

    // --- 1. Macro 16x16 bins ---
    const M = 16;
    const gMass = sim._gridMass;
    const gCx = sim._gridCx;
    const gCy = sim._gridCy;
    gMass.fill(0);
    gCx.fill(0);
    gCy.fill(0);

    const invMacroX = M / spanX;
    const invMacroY = M / spanY;
    for (let i = 0; i < n; i++) {
        let bx = ((x[i] - minX) * invMacroX) | 0;
        let by = ((y[i] - minY) * invMacroY) | 0;
        if (bx < 0) bx = 0; else if (bx >= M) bx = M - 1;
        if (by < 0) by = 0; else if (by >= M) by = M - 1;
        const b = by * M + bx;
        gMass[b] += 1;
        gCx[b] += x[i];
        gCy[b] += y[i];
    }

    // Collect non-empty macro bins into compact lists (usually ~60-140 bins)
    const activeBins = [];
    for (let b = 0; b < 256; b++) {
        const mass = gMass[b];
        if (mass > 0) {
            gCx[b] /= mass;
            gCy[b] /= mass;
            activeBins.push(b);
        }
    }

    // Compute macro force per bin (at most 140*140/2 ~ 9k ops instead of 2M!)
    const binFx = new Float32Array(256);
    const binFy = new Float32Array(256);
    const nb = activeBins.length;
    for (let a = 0; a < nb; a++) {
        const ba = activeBins[a];
        const ax = gCx[ba], ay = gCy[ba], ma = gMass[ba];
        for (let c = a + 1; c < nb; c++) {
            const bc = activeBins[c];
            const dx = ax - gCx[bc];
            const dy = ay - gCy[bc];
            const d2 = dx * dx + dy * dy + 64.0;
            const inv = kRep / d2;
            const fx = dx * inv;
            const fy = dy * inv;
            binFx[ba] += fx * gMass[bc];
            binFy[ba] += fy * gMass[bc];
            binFx[bc] -= fx * ma;
            binFy[bc] -= fy * ma;
        }
    }

    // --- 2. Fine 32x32 local separation ---
    const F = 32;
    const head = sim._cellHead;
    const next = sim._nodeNext;
    head.fill(-1);
    const invFineX = F / spanX;
    const invFineY = F / spanY;
    for (let i = 0; i < n; i++) {
        let fx = ((x[i] - minX) * invFineX) | 0;
        let fy = ((y[i] - minY) * invFineY) | 0;
        if (fx < 0) fx = 0; else if (fx >= F) fx = F - 1;
        if (fy < 0) fy = 0; else if (fy >= F) fy = F - 1;
        const c = fy * F + fx;
        next[i] = head[c];
        head[c] = i;
    }

    const kLocal = kRep * 1.15;
    for (let i = 0; i < n; i++) {
        const xi = x[i], yi = y[i];
        let bx = ((xi - minX) * invMacroX) | 0;
        let by = ((yi - minY) * invMacroY) | 0;
        if (bx < 0) bx = 0; else if (bx >= M) bx = M - 1;
        if (by < 0) by = 0; else if (by >= M) by = M - 1;
        const mb = by * M + bx;
        let fxi = binFx[mb];
        let fyi = binFy[mb];

        // Short-range repulsion inside same fine cell (up to 10 neighbours)
        let cx = ((xi - minX) * invFineX) | 0;
        let cy = ((yi - minY) * invFineY) | 0;
        if (cx < 0) cx = 0; else if (cx >= F) cx = F - 1;
        if (cy < 0) cy = 0; else if (cy >= F) cy = F - 1;
        let j = head[cy * F + cx];
        let checked = 0;
        while (j >= 0 && checked < 10) {
            if (j !== i) {
                const dx = xi - x[j];
                const dy = yi - y[j];
                const d2 = dx * dx + dy * dy + 14.0;
                const f = kLocal / d2;
                fxi += dx * f;
                fyi += dy * f;
                checked++;
            }
            j = next[j];
        }
        vx[i] += fxi;
        vy[i] += fyi;
    }
}

function stepSimulation(sim) {
    const n = sim.n;
    if (n === 0 || sim.alpha < sim.alphaMin || sim.tickCount >= sim.maxTicks)
        return false;

    const x = sim.x;
    const y = sim.y;
    const vx = sim.vx;
    const vy = sim.vy;
    const alpha = sim.alpha;

    const repulse = n > 500 ? 115.0 : 280.0;
    const linkDist = n > 500 ? 48.0 : 72.0;
    const springK = n > 500 ? 0.045 : 0.065;
    const gravity = n > 500 ? 0.018 : 0.025;

    // 1. Repulsion
    if (n <= 180) {
        const kRep = repulse * alpha;
        for (let i = 0; i < n; i++) {
            const xi = x[i], yi = y[i];
            for (let j = i + 1; j < n; j++) {
                let dx = xi - x[j];
                let dy = yi - y[j];
                const distSq = dx * dx + dy * dy + 12.0;
                const force = kRep / distSq;
                const fx = dx * force;
                const fy = dy * force;
                vx[i] += fx;
                vy[i] += fy;
                vx[j] -= fx;
                vy[j] -= fy;
            }
        }
    } else {
        _stepSpatialGrid(sim, repulse);
    }

    // 2. Spring attraction along edges
    const m = sim.m;
    const edgeSrc = sim.edgeSrc;
    const edgeDst = sim.edgeDst;
    const kSpring = springK * alpha;
    for (let i = 0; i < m; i++) {
        const a = edgeSrc[i];
        const b = edgeDst[i];
        const dx = x[b] - x[a];
        const dy = y[b] - y[a];
        const dist = Math.sqrt(dx * dx + dy * dy) + 0.01;
        const f = ((dist - linkDist) / dist) * kSpring;
        const fx = dx * f;
        const fy = dy * f;
        vx[a] += fx;
        vy[a] += fy;
        vx[b] -= fx;
        vy[b] -= fy;
    }

    // 3. Centering gravity + damping + integration
    const damp = 0.78;
    const kGrav = gravity * alpha;
    const pinned = sim.pinned;
    let maxStepSq = 0;
    for (let i = 0; i < n; i++) {
        if (i === pinned) {
            vx[i] = 0;
            vy[i] = 0;
            continue;
        }
        let nvx = (vx[i] - x[i] * kGrav) * damp;
        let nvy = (vy[i] - y[i] * kGrav) * damp;
        // Clamp huge impulse spikes
        const vSq = nvx * nvx + nvy * nvy;
        if (vSq > 2500) {
            const s = 50.0 / Math.sqrt(vSq);
            nvx *= s;
            nvy *= s;
        }
        vx[i] = nvx;
        vy[i] = nvy;
        x[i] += nvx;
        y[i] += nvy;
        if (vSq > maxStepSq)
            maxStepSq = vSq;
    }

    sim.alpha *= sim.alphaDecay;
    sim.tickCount++;
    if (maxStepSq < 0.02 && sim.tickCount > 35)
        sim.alpha = 0;
    return sim.alpha >= sim.alphaMin && sim.tickCount < sim.maxTicks;
}

function computeBounds(sim) {
    if (!sim || sim.n === 0)
        return { minX: -100, maxX: 100, minY: -100, maxY: 100 };
    const x = sim.x;
    const y = sim.y;
    let minX = x[0], maxX = x[0], minY = y[0], maxY = y[0];
    for (let i = 1; i < sim.n; i++) {
        if (x[i] < minX) minX = x[i];
        if (x[i] > maxX) maxX = x[i];
        if (y[i] < minY) minY = y[i];
        if (y[i] > maxY) maxY = y[i];
    }
    return { minX: minX, maxX: maxX, minY: minY, maxY: maxY };
}

// ---- Markdown + [[wikilink]] -> Qt RichText --------------------------------

function escapeHtml(text) {
    return String(text || "")
        .replace(/&/g, "&amp;")
        .replace(/</g, "&lt;")
        .replace(/>/g, "&gt;")
        .replace(/"/g, "&quot;");
}

function stripFrontmatter(md) {
    const s = String(md || "").replace(/\r\n/g, "\n");
    const m = s.match(/^---[ \t]*\n[\s\S]*?\n---[ \t]*(?:\n|$)/);
    return m ? s.slice(m[0].length) : s;
}

function _formatInline(rawLine, opts) {
    const codeFont = opts.codeFont || "monospace";
    const codeBg = opts.codeBg || "#272a2f";
    const codeFg = opts.codeFg || "#e1e2e8";
    const linkColor = opts.linkColor || "#a1c9fd";
    const tagColor = opts.tagColor || "#d7bee4";

    const spans = [];
    let s = String(rawLine).replace(/`([^`\n]+)`/g, function(_, code) {
        const idx = spans.length;
        spans.push(
            "\u2066<span style=\"font-family: '" + escapeHtml(codeFont) + "'; background-color: "
            + codeBg + "; color: " + codeFg + ";\">&nbsp;" + escapeHtml(code) + "&nbsp;</span>\u2069"
        );
        return "\u0000SPAN" + idx + "\u0000";
    });

    // Replace [[Target|Alias]] or [[Target]] with clickable note:// links
    s = s.replace(/(!?)\[\[([^\[\]\n]+)\]\]/g, function(_, embed, inner) {
        const parts = inner.split("|");
        const rawTarget = parts[0].trim();
        const noteTarget = rawTarget.split("#")[0].trim();
        const shown = (parts.length > 1 ? parts[1] : rawTarget).trim();
        if (!noteTarget)
            return escapeHtml(shown);
        const idx = spans.length;
        spans.push(
            "<a href=\"note:" + encodeURIComponent(noteTarget) + "\" style=\"color: "
            + linkColor + "; text-decoration: none; font-weight: 500;\">"
            + escapeHtml(shown) + "</a>"
        );
        return "\u0000SPAN" + idx + "\u0000";
    });

    s = escapeHtml(s);

    // Standard Markdown links [label](https://...)
    s = s.replace(/\[([^\]]+)\]\((https?:\/\/[^\s)]+)\)/g, function(_, label, url) {
        return "<a href=\"" + url + "\" style=\"color: " + linkColor + "; text-decoration: underline;\">" + label + "</a>";
    });

    // Inline #tags
    s = s.replace(/(^|[\s,(])(#[^\s#,.;:!?()\[\]{}&"'`<>\\]+)/g, function(_, pre, tag) {
        if (/^#[0-9]+$/.test(tag))
            return pre + tag;
        return pre + "<span style=\"color: " + tagColor + "; font-weight: 500;\">" + tag + "</span>";
    });

    s = s.replace(/\*\*\*([^*]+)\*\*\*/g, "<b><i>$1</i></b>");
    s = s.replace(/\*\*([^*]+)\*\*/g, "<b>$1</b>");
    s = s.replace(/__([^_]+)__/g, "<b>$1</b>");
    s = s.replace(/(^|[\s(])\*([^*\n]+)\*(?=[\s).,!?:;]|$)/g, "$1<i>$2</i>");
    s = s.replace(/~~([^~]+)~~/g, "<s>$1</s>");

    s = s.replace(/\u0000SPAN(\d+)\u0000/g, function(_, idx) {
        return spans[Number(idx)] || "";
    });
    return s;
}

function renderMarkdownHtml(source, opts) {
    const o = opts || {};
    const bodySize = o.bodySize || 13;
    const quoteColor = o.quoteColor || "#c3c6cf";
    const codeBg = o.codeBg || "#272a2f";
    const codeFg = o.codeFg || "#e1e2e8";
    const codeFont = o.codeFont || "monospace";

    const clean = stripFrontmatter(source).trim();
    if (!clean)
        return "";

    const lines = clean.split("\n");
    const blocks = [];
    let inCode = false;
    let codeLines = [];
    let proseLines = [];

    function flushProse() {
        if (proseLines.length === 0)
            return;
        const paras = proseLines.join("\n").split(/\n{2,}/);
        for (let p = 0; p < paras.length; p++) {
            const rawPara = paras[p];
            if (!rawPara.trim())
                continue;
            const rtl = isRtl(rawPara);
            const dir = rtl ? "rtl" : "ltr";
            const align = rtl ? "right" : "left";
            const plines = rawPara.split("\n");
            const rendered = [];
            for (let i = 0; i < plines.length; i++) {
                const ln = plines[i];
                if (!ln.trim())
                    continue;
                const h = ln.match(/^\s*(#{1,4})\s+(.*)$/);
                if (h) {
                    const lv = h[1].length;
                    const px = lv === 1 ? bodySize + 4 : lv === 2 ? bodySize + 2 : bodySize + 1;
                    rendered.push(
                        "<span style=\"font-size: " + px + "px; font-weight: 600;\">"
                        + _formatInline(h[2], o) + "</span>"
                    );
                    continue;
                }
                const bul = ln.match(/^(\s*)[-*+]\s+(.*)$/);
                if (bul) {
                    const indent = Math.min(3, Math.floor(bul[1].length / 2));
                    rendered.push("&nbsp;".repeat(indent * 3) + "•&nbsp;&nbsp;" + _formatInline(bul[2], o));
                    continue;
                }
                const num = ln.match(/^(\s*)(\d+)[.)]\s+(.*)$/);
                if (num) {
                    const indent = Math.min(3, Math.floor(num[1].length / 2));
                    rendered.push("&nbsp;".repeat(indent * 3) + "<b>" + num[2] + ".</b>&nbsp;" + _formatInline(num[3], o));
                    continue;
                }
                const qt = ln.match(/^\s*>\s?(.*)$/);
                if (qt) {
                    rendered.push("<span style=\"color: " + quoteColor + ";\">▎ " + _formatInline(qt[1], o) + "</span>");
                    continue;
                }
                rendered.push(_formatInline(ln, o));
            }
            if (rendered.length > 0) {
                blocks.push(
                    "<p dir=\"" + dir + "\" align=\"" + align + "\" style=\"margin-top: 0px; margin-bottom: 8px; line-height: 140%;\">"
                    + rendered.join("<br/>")
                    + "</p>"
                );
            }
        }
        proseLines = [];
    }

    for (let i = 0; i < lines.length; i++) {
        const line = lines[i];
        if (/^\s*```/.test(line)) {
            if (!inCode) {
                flushProse();
                inCode = true;
                codeLines = [];
            } else {
                blocks.push(
                    "<pre style=\"font-family: '" + escapeHtml(codeFont) + "'; background-color: "
                    + codeBg + "; color: " + codeFg + "; padding: 8px; margin-top: 4px; margin-bottom: 8px;\">"
                    + escapeHtml(codeLines.join("\n")) + "</pre>"
                );
                inCode = false;
                codeLines = [];
            }
        } else if (inCode) {
            codeLines.push(line);
        } else {
            proseLines.push(line);
        }
    }
    if (inCode && codeLines.length > 0) {
        blocks.push(
            "<pre style=\"font-family: '" + escapeHtml(codeFont) + "'; background-color: "
            + codeBg + "; color: " + codeFg + "; padding: 8px; margin-top: 4px; margin-bottom: 8px;\">"
            + escapeHtml(codeLines.join("\n")) + "</pre>"
        );
    } else {
        flushProse();
    }

    return blocks.join("");
}
