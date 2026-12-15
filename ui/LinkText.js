.pragma library

function escapeHtml(text) {
    return String(text || "")
        .replace(/&/g, "&amp;")
        .replace(/</g, "&lt;")
        .replace(/>/g, "&gt;")
        .replace(/"/g, "&quot;")
        .replace(/'/g, "&#39;");
}

function decodeHtmlEntities(text) {
    return String(text || "")
        .replace(/&nbsp;/gi, " ")
        .replace(/&amp;/gi, "&")
        .replace(/&lt;/gi, "<")
        .replace(/&gt;/gi, ">")
        .replace(/&quot;/gi, "\"")
        .replace(/&#39;/gi, "'");
}

function normalizeTextWithLinks(raw, preserveLines) {
    let s = String(raw || "");
    s = s.replace(/<a\b[^>]*\bhref\s*=\s*(?:"(https?:\/\/[^"]+)"|'(https?:\/\/[^']+)')[^>]*>([\s\S]*?)<\/a>/gi, function(_m, qHref, sqHref, inner) {
        const href = decodeHtmlEntities(qHref || sqHref || "").trim();
        const label = decodeHtmlEntities(String(inner || "").replace(/<[^>]*>/g, "")).trim();
        if (!href) return label;
        if (!label || label.toLowerCase() === href.toLowerCase() || label.indexOf("http://") === 0 || label.indexOf("https://") === 0) {
            return href;
        }
        return label + " (" + href + ")";
    });
    s = s.replace(/<br\s*\/?>/gi, preserveLines ? "\n" : " ");
    s = s.replace(/<\/(p|div|li)>/gi, preserveLines ? "\n" : " ");
    s = s.replace(/<[^>]*>/g, "");
    s = decodeHtmlEntities(s);
    return preserveLines
        ? s.replace(/[ \t]+\n/g, "\n").replace(/\n{3,}/g, "\n\n").trim()
        : s.replace(/\s+/g, " ").trim();
}

function trimMatchedUrl(candidate) {
    let url = String(candidate || "");
    let trailing = "";
    while (url.length > 0) {
        const last = url.charAt(url.length - 1);
        if (last === ")" || last === "]") {
            const openChar = last === ")" ? "(" : "[";
            let opens = 0;
            let closes = 0;
            for (let i = 0; i < url.length; i++) {
                if (url.charAt(i) === openChar) opens += 1;
                else if (url.charAt(i) === last) closes += 1;
            }
            if (closes > opens) {
                trailing = last + trailing;
                url = url.slice(0, -1);
                continue;
            }
            break;
        }
        if (".,;:!?\"'}`>*".indexOf(last) >= 0) {
            trailing = last + trailing;
            url = url.slice(0, -1);
            continue;
        }
        break;
    }
    return { url: url, trailing: trailing };
}

function isValidWebUrl(url) {
    const s = String(url || "").trim();
    return /^https?:\/\/(?:localhost|\[[0-9a-fA-F:]+\]|[A-Za-z0-9](?:[A-Za-z0-9-]{0,61}[A-Za-z0-9])?(?:\.[A-Za-z0-9](?:[A-Za-z0-9-]{0,61}[A-Za-z0-9])?)+|\d{1,3}(?:\.\d{1,3}){3})(?::\d{1,5})?(?:[\/?#][^\s<>"']*)?$/i.test(s);
}

function extractUrls(raw) {
    const text = normalizeTextWithLinks(raw, true);
    if (!text) return [];
    const seen = {};
    const out = [];
    const re = /https?:\/\/[^\s<>"{}|\\^`]+/gi;
    let m;
    while ((m = re.exec(text)) !== null) {
        const parts = trimMatchedUrl(m[0]);
        if (isValidWebUrl(parts.url) && !seen[parts.url]) {
            seen[parts.url] = true;
            out.push(parts.url);
        }
    }
    return out;
}

function domainOf(url) {
    const m = /^https?:\/\/([^\/:?#]+)/i.exec(String(url || "").trim());
    if (!m) return String(url || "");
    return m[1].replace(/^www\./i, "");
}

function toStyledHtml(raw, linkColor, preserveLines) {
    const text = normalizeTextWithLinks(raw, !!preserveLines);
    if (!text) return "";
    const color = linkColor || "#7ac7ff";
    const re = /https?:\/\/[^\s<>"{}|\\^`]+/gi;
    let lastIndex = 0;
    let html = "";
    let m;
    while ((m = re.exec(text)) !== null) {
        if (m.index > lastIndex) {
            html += escapeHtml(text.slice(lastIndex, m.index));
        }
        const parts = trimMatchedUrl(m[0]);
        if (isValidWebUrl(parts.url)) {
            const escUrl = escapeHtml(parts.url);
            html += "<a href=\"" + escUrl + "\" style=\"color:" + escapeHtml(color) + ";text-decoration:underline;\">" + escUrl + "</a>" + escapeHtml(parts.trailing);
        } else {
            html += escapeHtml(m[0]);
        }
        lastIndex = re.lastIndex;
    }
    if (lastIndex < text.length) {
        html += escapeHtml(text.slice(lastIndex));
    }
    return preserveLines ? html.replace(/\n/g, "<br/>") : html;
}
