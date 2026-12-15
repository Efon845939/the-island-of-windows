// SPDX-License-Identifier: GPL-3.0-or-later
import QtQuick

Image {
    id: logo
    property string platform: ""
    property string appName: ""
    property string clientApp: ""
    property string detail: ""

    readonly property string brandKey: {
        const p = String(platform || "").toLowerCase();
        const a = String(appName || "").toLowerCase();
        const d = String(detail || "").toLowerCase();
        const explicitMatch = src => {
            if (!src) return "";
            if (src.indexOf("zoom") >= 0) return "zoom";
            if (src.indexOf("meet") >= 0 && src.indexOf("jitsi") < 0) return "meet";
            if (src.indexOf("teams") >= 0) return "teams";
            if (src.indexOf("discord") >= 0 || src.indexOf("vesktop") >= 0) return "discord";
            if (src.indexOf("whatsapp") >= 0) return "whatsapp";
            if (src.indexOf("telegram") >= 0) return "telegram";
            if (src.indexOf("skype") >= 0) return "skype";
            if (src.indexOf("webex") >= 0) return "webex";
            if (src.indexOf("slack") >= 0) return "slack";
            if (src.indexOf("jitsi") >= 0) return "jitsi";
            if (src === "bbb" || src.indexOf("bigbluebutton") >= 0) return "bbb";
            return "";
        };
        const fromPlat = (p !== "browser" && p !== "call") ? explicitMatch(p) : "";
        if (fromPlat) return fromPlat;
        const fromApp = explicitMatch(a);
        if (fromApp) return fromApp;
        const fromDetail = explicitMatch(d);
        if (fromDetail) return fromDetail;
        if (d.indexOf("verityprep") >= 0) return "zoom";
        if (p === "call") return "call";
        return "meeting";
    }

    readonly property string svgMarkup: {
        if (brandKey === "zoom") {
            return '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24">'
                + '<rect x="1.5" y="1.5" width="21" height="21" rx="6" fill="#0B5CFF"/>'
                + '<path d="M5.5 8.5A1.5 1.5 0 0 1 7 7h6.2a1.8 1.8 0 0 1 1.8 1.8v4.9a1.5 1.5 0 0 1-1.5 1.5H7.3a1.8 1.8 0 0 1-1.8-1.8V8.5Zm10.5 2.1 2.9-2.2a.7.7 0 0 1 1.1.56v6.08a.7.7 0 0 1-1.1.56l-2.9-2.2v-2.8Z" fill="#ffffff"/>'
                + '</svg>';
        }
        if (brandKey === "meet") {
            return '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24">'
                + '<path d="M13.5 12v-5H7.2A2.2 2.2 0 0 0 5 9.2v2.8h8.5Z" fill="#0066DA"/>'
                + '<path d="M13.5 12H5v4.8A2.2 2.2 0 0 0 7.2 19H13.5v-7Z" fill="#00832D"/>'
                + '<path d="M13.5 7l3.2 2.6v4.8L13.5 17V7Z" fill="#00AC47"/>'
                + '<path d="M16.7 9.6 20.6 6.5c.6-.48 1.4-.05 1.4.72v9.56c0 .77-.8 1.2-1.4.72l-3.9-3.1V9.6Z" fill="#00AC47"/>'
                + '<path d="M9.4 5 5 9.2h4.4V5Z" fill="#EA4335"/>'
                + '<path d="M9.4 5h4.1v4.2H9.4V5Z" fill="#FFBA00"/>'
                + '</svg>';
        }
        if (brandKey === "teams") {
            return '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24">'
                + '<rect x="1.5" y="1.5" width="21" height="21" rx="6" fill="#5059C9"/>'
                + '<circle cx="16.8" cy="8.2" r="2.2" fill="#7B83EB"/>'
                + '<path d="M14.5 11.4h4a1.3 1.3 0 0 1 1.3 1.3v3.3a2.2 2.2 0 0 1-2.2 2.2h-1.8" fill="#7B83EB"/>'
                + '<rect x="4.5" y="6.8" width="9.4" height="10.4" rx="1.6" fill="#ffffff"/>'
                + '<path d="M7.2 9.6h4v1.3h-1.35V15H8.55v-4.1H7.2V9.6Z" fill="#5059C9"/>'
                + '</svg>';
        }
        if (brandKey === "discord") {
            return '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24">'
                + '<rect x="1.5" y="1.5" width="21" height="21" rx="6" fill="#5865F2"/>'
                + '<path d="M16.9 7.8a11 11 0 0 0-2.7-.85l-.36.74a10.2 10.2 0 0 0-3.68 0L9.8 6.95a11 11 0 0 0-2.7.85C5.4 10.35 4.9 12.83 5.15 15.27a11.2 11.2 0 0 0 3.3 1.67l.7-.96a7.2 7.2 0 0 1-1.12-.54l.27-.21a7.9 7.9 0 0 0 7.4 0l.27.21c-.35.21-.73.39-1.12.54l.7.96a11.2 11.2 0 0 0 3.3-1.67c.3-2.83-.5-5.29-1.95-7.47ZM9.7 13.8a1.25 1.25 0 1 1 0-2.5 1.25 1.25 0 0 1 0 2.5Zm4.6 0a1.25 1.25 0 1 1 0-2.5 1.25 1.25 0 0 1 0 2.5Z" fill="#ffffff"/>'
                + '</svg>';
        }
        if (brandKey === "whatsapp") {
            return '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24">'
                + '<path d="M12 2.2a9.6 9.6 0 0 0-8.33 14.37L2.5 21.8l5.36-1.14A9.6 9.6 0 1 0 12 2.2Z" fill="#25D366"/>'
                + '<path d="M9.4 7.7c-.24-.53-.49-.54-.72-.55h-.61c-.21 0-.55.08-.84.4-.29.31-1.1 1.07-1.1 2.61 0 1.54 1.13 3.03 1.28 3.24.16.21 2.18 3.49 5.38 4.75 2.66 1.05 3.2.84 3.78.79.58-.05 1.86-.76 2.12-1.49.26-.73.26-1.36.18-1.49-.08-.13-.29-.21-.6-.37-.31-.16-1.86-.92-2.15-1.02-.29-.11-.5-.16-.71.16-.21.31-.81 1.02-1 1.23-.18.21-.37.24-.68.08-.31-.16-1.33-.49-2.53-1.56-.94-.84-1.57-1.87-1.75-2.18-.18-.31-.02-.48.13-.64.14-.14.31-.37.47-.55.16-.18.21-.31.32-.53.1-.21.05-.4-.03-.55-.08-.16-.7-1.72-.96-2.29Z" fill="#ffffff"/>'
                + '</svg>';
        }
        if (brandKey === "call") {
            return '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24">'
                + '<rect x="1.5" y="1.5" width="21" height="21" rx="6" fill="#30d158"/>'
                + '<path d="M16.9 14.3c-.9-.45-1.45-.75-2-.25l-.65.65c-.3.28-.68.32-1.06.13a8.8 8.8 0 0 1-3.99-3.99c-.19-.38-.15-.76.13-1.06l.65-.65c.5-.55.2-1.1-.25-2l-.68-1.36c-.36-.72-1.02-.95-1.72-.62C6.14 5.72 5.2 6.85 5.2 8.2c0 5.3 4.3 9.6 9.6 9.6 1.35 0 2.48-.94 3.05-2.13.33-.7.1-1.36-.62-1.72l-.33-.65Z" fill="#ffffff"/>'
                + '</svg>';
        }
        if (brandKey === "webex") {
            return '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24">'
                + '<circle cx="12" cy="12" r="9.5" fill="none" stroke="#00BCF2" stroke-width="2.6" stroke-dasharray="18 6"/>'
                + '<circle cx="12" cy="12" r="4.8" fill="none" stroke="#30d158" stroke-width="2.4"/>'
                + '</svg>';
        }
        if (brandKey === "slack") {
            return '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24">'
                + '<rect x="1.5" y="1.5" width="21" height="21" rx="6" fill="#4A154B"/>'
                + '<rect x="6.5" y="10.2" width="4.2" height="2.2" rx="1.1" fill="#36C5F0"/>'
                + '<rect x="10.2" y="6.2" width="2.2" height="4.2" rx="1.1" fill="#2EB67D"/>'
                + '<rect x="13.3" y="11.6" width="4.2" height="2.2" rx="1.1" fill="#ECB22E"/>'
                + '<rect x="11.6" y="13.6" width="2.2" height="4.2" rx="1.1" fill="#E01E5A"/>'
                + '</svg>';
        }
        if (brandKey === "jitsi") {
            return '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24">'
                + '<rect x="1.5" y="1.5" width="21" height="21" rx="6" fill="#1D76BA"/>'
                + '<path d="M6.2 8.4A1.6 1.6 0 0 1 7.8 6.8h5.7a1.7 1.7 0 0 1 1.7 1.7v4.8a1.6 1.6 0 0 1-1.6 1.6H9.8L7.1 17.3v-2.4H7.8a1.6 1.6 0 0 1-1.6-1.6V8.4Zm9.8 1.9 2.6-2a.65.65 0 0 1 1.05.5v5.6a.65.65 0 0 1-1.05.5l-2.6-2v-2.6Z" fill="#ffffff"/>'
                + '</svg>';
        }
        if (brandKey === "bbb") {
            return '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24">'
                + '<rect x="1.5" y="1.5" width="21" height="21" rx="6" fill="#0F70D7"/>'
                + '<circle cx="12" cy="12" r="5.6" fill="none" stroke="#ffffff" stroke-width="2.2"/>'
                + '<circle cx="12" cy="12" r="2.1" fill="#ffffff"/>'
                + '</svg>';
        }
        if (brandKey === "telegram") {
            return '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24">'
                + '<rect x="1.5" y="1.5" width="21" height="21" rx="6" fill="#229ED9"/>'
                + '<path d="M17.8 7.2 5.9 11.8c-.8.32-.79.77-.15.97l3.05.95 7.06-4.45c.33-.2.64-.09.39.13l-5.72 5.16-.22 3.16c.32 0 .46-.14.64-.32l1.53-1.48 3.18 2.35c.59.32 1.01.16 1.15-.54l2.09-9.85c.21-.86-.33-1.25-1.1-.88Z" fill="#ffffff"/>'
                + '</svg>';
        }
        if (brandKey === "skype") {
            return '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24">'
                + '<rect x="1.5" y="1.5" width="21" height="21" rx="6" fill="#00AFF0"/>'
                + '<circle cx="12" cy="12" r="5.8" fill="none" stroke="#ffffff" stroke-width="2.2"/>'
                + '<circle cx="12" cy="12" r="2.2" fill="#ffffff"/>'
                + '</svg>';
        }
        // Generic web-meeting video camera badge (never shows a browser icon like Zen/Chrome/Firefox)
        return '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24">'
            + '<rect x="1.5" y="1.5" width="21" height="21" rx="6" fill="#30d158"/>'
            + '<path d="M5.5 8.5A1.5 1.5 0 0 1 7 7h6.2a1.8 1.8 0 0 1 1.8 1.8v4.9a1.5 1.5 0 0 1-1.5 1.5H7.3a1.8 1.8 0 0 1-1.8-1.8V8.5Zm10.5 2.1 2.9-2.2a.7.7 0 0 1 1.1.56v6.08a.7.7 0 0 1-1.1.56l-2.9-2.2v-2.8Z" fill="#ffffff"/>'
            + '</svg>';
    }

    source: "data:image/svg+xml," + encodeURIComponent(svgMarkup)
    sourceSize.width: Math.max(16, Math.round(width * 2))
    sourceSize.height: Math.max(16, Math.round(height * 2))
    fillMode: Image.PreserveAspectFit
    smooth: true
}
