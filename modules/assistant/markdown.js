.pragma library

// Direction detection (Unicode BiDi first-strong heuristic, UAX #9 P2/P3)
// and lightweight Markdown -> Qt RichText / code-block splitter for ChatView.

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

// True when the first strong directional character in `text` is RTL (Arabic, etc.).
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

function escapeHtml(text) {
    return String(text || "")
        .replace(/&/g, "&amp;")
        .replace(/</g, "&lt;")
        .replace(/>/g, "&gt;")
        .replace(/"/g, "&quot;");
}

function _pushProse(out, rawText) {
    if (!rawText || !rawText.trim())
        return;
    // Split on blank lines so mixed English + Arabic paragraphs each get their
    // own natural alignment, while consecutive same-direction paragraphs stay
    // grouped into a single selectable block.
    const paras = rawText.replace(/\r\n/g, "\n").split(/\n{2,}/);
    for (let i = 0; i < paras.length; i++) {
        const p = paras[i];
        if (!p.trim())
            continue;
        const rtl = isRtl(p);
        const prev = out.length > 0 ? out[out.length - 1] : null;
        if (prev && prev.kind === "prose" && prev.rtl === rtl) {
            prev.text += "\n\n" + p;
        } else {
            out.push({ kind: "prose", rtl: rtl, text: p });
        }
    }
}

// Splits assistant Markdown into [{ kind: "prose", rtl, text } | { kind: "code", lang, code }].
// Handles unclosed trailing ``` fences gracefully while answers stream in.
function parseBlocks(source) {
    const text = String(source || "").replace(/\r\n/g, "\n");
    if (!text)
        return [];

    const lines = text.split("\n");
    const out = [];
    let inCode = false;
    let codeLang = "";
    let codeLines = [];
    let proseLines = [];

    for (let i = 0; i < lines.length; i++) {
        const line = lines[i];
        const fence = line.match(/^\s*```([^\s`]*)\s*$/);
        if (fence) {
            if (!inCode) {
                if (proseLines.length > 0) {
                    _pushProse(out, proseLines.join("\n"));
                    proseLines = [];
                }
                inCode = true;
                codeLang = fence[1] || "";
                codeLines = [];
            } else {
                out.push({ kind: "code", lang: codeLang, code: codeLines.join("\n") });
                inCode = false;
                codeLang = "";
                codeLines = [];
            }
        } else if (inCode) {
            codeLines.push(line);
        } else {
            proseLines.push(line);
        }
    }

    if (inCode) {
        out.push({ kind: "code", lang: codeLang, code: codeLines.join("\n") });
    } else if (proseLines.length > 0) {
        _pushProse(out, proseLines.join("\n"));
    }

    return out;
}

function _formatInline(rawLine, opts) {
    const codeFont = opts.codeFont || "monospace";
    const codeBg = opts.codeBg || "#272a2f";
    const codeFg = opts.codeFg || "#e1e2e8";
    const linkColor = opts.linkColor || "#a1c9fd";

    // Extract inline `code` spans before escaping/formatting emphasis so
    // underscores or asterisks inside commands are untouched.
    const spans = [];
    let s = String(rawLine).replace(/`([^`\n]+)`/g, function(_, code) {
        const idx = spans.length;
        // Wrap inline code in LRI..PDI (\u2066..\u2069) so flags (--now) and
        // paths (/etc/...) never flip inside Arabic RTL sentences.
        spans.push(
            "\u2066<span style=\"font-family: '" + escapeHtml(codeFont) + "'; background-color: "
            + codeBg + "; color: " + codeFg + ";\">&nbsp;" + escapeHtml(code) + "&nbsp;</span>\u2069"
        );
        return "\u0000CODE" + idx + "\u0000";
    });

    s = escapeHtml(s);

    // Markdown links: [label](https://...)
    s = s.replace(/\[([^\]]+)\]\((https?:\/\/[^\s)]+)\)/g, function(_, label, url) {
        return "<a href=\"" + url + "\" style=\"color: " + linkColor + "; text-decoration: underline;\">" + label + "</a>";
    });

    // Bold + italic, bold, italic, strikethrough.
    s = s.replace(/\*\*\*([^*]+)\*\*\*/g, "<b><i>$1</i></b>");
    s = s.replace(/\*\*([^*]+)\*\*/g, "<b>$1</b>");
    s = s.replace(/__([^_]+)__/g, "<b>$1</b>");
    s = s.replace(/(^|[\s(])\*([^*\n]+)\*(?=[\s).,!?:;]|$)/g, "$1<i>$2</i>");
    s = s.replace(/~~([^~]+)~~/g, "<s>$1</s>");

    // Restore inline code spans.
    s = s.replace(/\u0000CODE(\d+)\u0000/g, function(_, idx) {
        return spans[Number(idx)] || "";
    });

    return s;
}

function _isRow(line) {
    return /^\s*\|.*\|\s*$/.test(line);
}

function _isSep(line) {
    return /^\s*\|?\s*:?-{2,}:?\s*(\|\s*:?-{2,}:?\s*)*\|?\s*$/.test(line);
}

function _cells(line) {
    return line.trim().replace(/^\|/, "").replace(/\|$/, "").split("|").map(c => c.trim());
}

function _tableHtml(rows, rtl, o, marginBottom) {
    const head = o.codeBg || "#272a2f";
    const line = o.quoteColor || "#c3c6cf";
    const cols = rows[0].length;
    // Qt draws table columns left to right: reverse them for Arabic
    const order = c => rtl ? c.slice().reverse() : c;
    let html = "<table cellspacing=\"0\" cellpadding=\"6\" border=\"1\" style=\"border-color: " + line
        + "; border-style: solid; margin-top: 2px; margin-bottom: " + marginBottom + "px;\""
        + (rtl ? " align=\"right\"" : "") + ">";
    for (let r = 0; r < rows.length; r++) {
        const cells = rows[r].slice(0, cols);
        while (cells.length < cols)
            cells.push("");
        html += "<tr>" + order(cells).map(c =>
            (r === 0 ? "<th bgcolor=\"" + head + "\"" : "<td") + " align=\"" + (rtl ? "right" : "left") + "\">"
            + (r === 0 ? "<b>" + _formatInline(c, o) + "</b>" : _formatInline(c, o))
            + (r === 0 ? "</th>" : "</td>")).join("") + "</tr>";
    }
    return html + "</table>";
}

function renderProseHtml(text, rtl, opts) {
    const o = opts || {};
    const bodySize = o.bodySize || 14;
    const quoteColor = o.quoteColor || "#c3c6cf";
    const align = rtl ? "right" : "left";
    const dir = rtl ? "rtl" : "ltr";

    const paragraphs = String(text || "").split(/\n{2,}/);
    const htmlBlocks = [];

    for (let p = 0; p < paragraphs.length; p++) {
        const rawPara = paragraphs[p];
        if (!rawPara.trim())
            continue;
        const lines = rawPara.split("\n");
        let renderedLines = [];
        const marginBottom = p < paragraphs.length - 1 ? 8 : 0;
        const flush = function(mb) {
            if (renderedLines.length > 0)
                htmlBlocks.push(
                    "<p dir=\"" + dir + "\" align=\"" + align + "\" style=\"margin-top: 0px; margin-bottom: "
                    + mb + "px; line-height: 135%;\">"
                    + renderedLines.join("<br/>")
                    + "</p>"
                );
            renderedLines = [];
        };

        for (let i = 0; i < lines.length; i++) {
            const line = lines[i];
            if (!line.trim())
                continue;

            // Table: | a | b | rows, the second one |---|---|
            if (_isRow(line) && i + 1 < lines.length && _isSep(lines[i + 1])) {
                const rows = [_cells(line)];
                let j = i + 2;
                while (j < lines.length && _isRow(lines[j])) {
                    rows.push(_cells(lines[j]));
                    j++;
                }
                flush(6);
                htmlBlocks.push(_tableHtml(rows, rtl, o, j < lines.length ? 6 : marginBottom));
                i = j - 1;
                continue;
            }

            const heading = line.match(/^\s*(#{1,4})\s+(.*)$/);
            if (heading) {
                const level = heading[1].length;
                const px = level === 1 ? bodySize + 4 : level === 2 ? bodySize + 2 : bodySize + 1;
                renderedLines.push(
                    "<span style=\"font-size: " + px + "px; font-weight: 600;\">"
                    + _formatInline(heading[2], o) + "</span>"
                );
                continue;
            }

            const bullet = line.match(/^(\s*)[-*+]\s+(.*)$/);
            if (bullet) {
                const indent = Math.min(3, Math.floor(bullet[1].length / 2));
                const pad = "&nbsp;".repeat(indent * 3);
                renderedLines.push(pad + "•&nbsp;&nbsp;" + _formatInline(bullet[2], o));
                continue;
            }

            const numbered = line.match(/^(\s*)(\d+)[.)]\s+(.*)$/);
            if (numbered) {
                const indent = Math.min(3, Math.floor(numbered[1].length / 2));
                const pad = "&nbsp;".repeat(indent * 3);
                renderedLines.push(pad + "<b>" + numbered[2] + ".</b>&nbsp;" + _formatInline(numbered[3], o));
                continue;
            }

            const quote = line.match(/^\s*&gt;\s?(.*)$/) || line.match(/^\s*>\s?(.*)$/);
            if (quote) {
                renderedLines.push(
                    "<span style=\"color: " + quoteColor + ";\">▎ " + _formatInline(quote[1], o) + "</span>"
                );
                continue;
            }

            renderedLines.push(_formatInline(line, o));
        }

        flush(marginBottom);
    }

    return htmlBlocks.join("");
}
