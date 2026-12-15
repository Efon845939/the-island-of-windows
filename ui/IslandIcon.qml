import QtQuick
import QtQuick.Window

Image {
    id: icon
    property string iconName: "sparkles"
    property color tint: "#e5e5e9"
    property int batteryLevel: -1
    readonly property var paths: ({
        "package": '<path d="m12 2 9 5v10l-9 5-9-5V7l9-5Zm-9 5 9 5 9-5M12 12v10M7 4.8l9 5"/>',
        "chart": '<path d="M3 3v18h18M6 16l4-5 4 3 6-9"/>',
        "network": '<rect x="8" y="2" width="8" height="6" rx="1"/><rect x="2" y="16" width="7" height="6" rx="1"/><rect x="15" y="16" width="7" height="6" rx="1"/><path d="M12 8v4M5 16v-4h14v4"/>',
        "timer": '<circle cx="12" cy="13" r="8"/><path d="M9 2h6M12 2v3M12 9v5l3 2"/>',
        "download": '<path d="M12 3v12m-5-5 5 5 5-5M4 16v5h16v-5"/>',
        "device": '<rect x="3" y="3" width="18" height="13" rx="2"/><path d="M12 16v5M8 21h8"/>',
        "settings": '<circle cx="12" cy="12" r="2.8"/><circle cx="12" cy="12" r="6.6"/><path d="M12 2.5v2.9M12 18.6v2.9M2.5 12h2.9M18.6 12h2.9M5.3 5.3l2 2M16.7 16.7l2 2M5.3 18.7l2-2M16.7 7.3l2-2"/>',
        "volume": '<path d="M11 5 6 9H3v6h3l5 4V5Z"/><path d="M15 8a6 6 0 0 1 0 8m3-11a10 10 0 0 1 0 14"/>',
        "headphones": '<path d="M3 18v-6a9 9 0 0 1 18 0v6"/><path d="M21 19a2 2 0 0 1-2 2h-1a2 2 0 0 1-2-2v-3a2 2 0 0 1 2-2h3ZM3 19a2 2 0 0 0 2 2h1a2 2 0 0 0 2-2v-3a2 2 0 0 0-2-2H3Z"/>',
        "headphones-off": '<path d="M3 18v-6a9 9 0 0 1 18 0v6"/><path d="M21 19a2 2 0 0 1-2 2h-1a2 2 0 0 1-2-2v-3a2 2 0 0 1 2-2h3ZM3 19a2 2 0 0 0 2 2h1a2 2 0 0 0 2-2v-3a2 2 0 0 0-2-2H3Z"/><path d="M3 3l18 18"/>',
        "mute": '<path d="M11 5 6 9H3v6h3l5 4V5Z"/><path d="m16 9 5 6m0-6-5 6"/>',
        "mic": '<rect x="9" y="2" width="6" height="12" rx="3"/><path d="M5 11a7 7 0 0 0 14 0M12 18v4M8 22h8"/>',
        "mic-off": '<rect x="9" y="2" width="6" height="12" rx="3"/><path d="M5 11a7 7 0 0 0 14 0M12 18v4M8 22h8M3 3l18 18"/>',
        "sun":'<circle cx="12" cy="12" r="4"/><path d="M12 2v2m0 16v2M2 12h2m16 0h2M5 5l1.5 1.5m11 11L19 19M5 19l1.5-1.5m11-11L19 5"/>',
        "calendar": '<rect x="3" y="5" width="18" height="16" rx="3"/><path d="M16 3v4M8 3v4M3 11h18m-13 4h.01M12 15h.01M16 15h.01M8 18h.01M12 18h.01"/>',
        "bell": '<path d="M18 8a6 6 0 0 0-12 0c0 7-3 7-3 9h18c0-2-3-2-3-9Zm-8 12a2 2 0 0 0 4 0"/>',
        "bell-off": '<path d="M18 8a6 6 0 0 0-12 0c0 7-3 7-3 9h18c0-2-3-2-3-9Zm-8 12a2 2 0 0 0 4 0"/><path d="M3 3l18 18"/>',
        "terminal": '<rect x="2.5" y="4" width="19" height="16" rx="2.5"/><path d="m7 9 3 3-3 3M12.5 15H17"/>',
        "cloud": '<path d="M7 18h10.5a4 4 0 0 0 .6-7.95A6 6 0 0 0 6.6 9.2 4.4 4.4 0 0 0 7 18Z"/>',
        "cloud-sun": '<circle cx="15.6" cy="7.5" r="2.7"/><path d="M15.6 2.5v1.3M20.6 7.5h-1.3M19.1 4l-.9.9M12.1 4l.9.9M6.2 18.8h9.6a3.4 3.4 0 0 0 .4-6.75A4.9 4.9 0 0 0 6.4 11.3 3.8 3.8 0 0 0 6.2 18.8Z"/>',
        "home": '<path d="m3 10.5 9-7.5 9 7.5v9.5a2 2 0 0 1-2 2h-4.5v-6h-5v6H5a2 2 0 0 1-2-2v-9.5Z"/>',
        "sliders": '<path d="M4 7h7M15 7h5M4 17h3M11 17h9"/><circle cx="13" cy="7" r="2"/><circle cx="9" cy="17" r="2"/>',
        "weather-clear": '<circle cx="12" cy="12" r="4"/><path d="M12 2.5v2m0 15v2M2.5 12h2m15 0h2M5.3 5.3l1.4 1.4m10.6 10.6 1.4 1.4M5.3 18.7l1.4-1.4m10.6-10.6 1.4-1.4"/>',
        "weather-clear-night": '<path d="M19.5 14.5A7.5 7.5 0 0 1 9.5 4.5a7.5 7.5 0 1 0 10 10Z"/><path d="M17.5 5.2v2.2M16.4 6.3h2.2"/>',
        "weather-clouds": '<path d="M7 17.5h10.2a3.8 3.8 0 0 0 .5-7.55A5.6 5.6 0 0 0 6.8 9.1 4.1 4.1 0 0 0 7 17.5Z"/>',
        "weather-few-clouds": '<circle cx="15.8" cy="7.6" r="2.7"/><path d="M15.8 2.6v1.2M20.8 7.6h-1.2M19.3 4.1l-.8.8M12.3 4.1l.8.8M6.5 18.5h9.2a3.4 3.4 0 0 0 .4-6.75A4.9 4.9 0 0 0 6.6 11a3.8 3.8 0 0 0-.1 7.5Z"/>',
        "weather-few-clouds-night": '<path d="M19 9.8a4.6 4.6 0 0 1-5.8-5.8 4.6 4.6 0 1 0 5.8 5.8Z"/><path d="M6.5 18.5h9.2a3.4 3.4 0 0 0 .4-6.75A4.9 4.9 0 0 0 6.6 11a3.8 3.8 0 0 0-.1 7.5Z"/>',
        "weather-fog": '<path d="M6.5 13.5h11a3 3 0 0 0 .4-5.95A4.7 4.7 0 0 0 8.5 7 3.3 3.3 0 0 0 6.5 13.5Z"/><path d="M4.5 16.8h15M6.5 20h11"/>',
        "weather-showers-scattered": '<path d="M6.5 14.2h10.5a3.5 3.5 0 0 0 .4-6.95A5.1 5.1 0 0 0 7.2 6.8 3.7 3.7 0 0 0 6.5 14.2Z"/><path d="m9.5 17-1 3M14.5 17l-1 3"/>',
        "weather-showers": '<path d="M6.5 14.2h10.5a3.5 3.5 0 0 0 .4-6.95A5.1 5.1 0 0 0 7.2 6.8 3.7 3.7 0 0 0 6.5 14.2Z"/><path d="m8.2 17-1.1 3.2M12.2 17l-1.1 3.2M16.2 17l-1.1 3.2"/>',
        "weather-snow": '<path d="M6.5 14.2h10.5a3.5 3.5 0 0 0 .4-6.95A5.1 5.1 0 0 0 7.2 6.8 3.7 3.7 0 0 0 6.5 14.2Z"/><circle cx="8.5" cy="18.2" r=".9"/><circle cx="12.2" cy="19.8" r=".9"/><circle cx="15.8" cy="18.2" r=".9"/>',
        "weather-storm": '<path d="M6.5 14.5H5.8a3.8 3.8 0 0 1-.4-7.55 5.2 5.2 0 0 1 10-.95A3.6 3.6 0 0 1 17.5 14.5H16"/><path d="m12.8 11.5-2.3 4.2h2.6l-1.9 4.3M7 17.5l-1 2.5M16.5 17.5l-1 2.5"/>',
        "pencil": '<path d="M16.5 3.5a2.1 2.1 0 0 1 3 3L8 18l-4 1 1-4 11.5-11.5Z"/><path d="m14.5 5.5 3 3"/>',
        "claude": '<path d="M12 2.5v6M12 15.5v6M2.5 12h6M15.5 12h6M5.3 5.3l4.2 4.2M14.5 14.5l4.2 4.2M18.7 5.3l-4.2 4.2M9.5 14.5l-4.2 4.2"/>',
        "codex": '<path d="M12 2.5 20.2 7.2v9.6L12 21.5l-8.2-4.7V7.2L12 2.5Z"/><path d="m9 10-2 2 2 2M15 10l2 2-2 2"/>',
        "antigravity": '<path d="M12 3 4 20h3.2L12 9.5 16.8 20H20L12 3Z"/>',
        "sparkles": '<path d="m12 3 2.4 6.6L21 12l-6.6 2.4L12 21l-2.4-6.6L3 12l6.6-2.4L12 3Zm7-1v4m-2-2h4"/>',
        "music": '<path d="M9 18V5l12-2v13M9 8l12-2"/><ellipse cx="6" cy="18" rx="3" ry="3"/><ellipse cx="18" cy="16" rx="3" ry="3"/>',
        "play": '<path d="m8 4 12 8-12 8V4Z"/>',
        "pause": '<path d="M8 5v14M16 5v14"/>',
        "next": '<path d="m5 5 12 7-12 7V5Zm14 0v14"/>',
        "previous": '<path d="m19 5-12 7 12 7V5ZM5 5v14"/>',
        "close": '<path d="m6 6 12 12M18 6 6 18"/>',
        "back": '<path d="m14 5-7 7 7 7"/>',
        "chevron": '<path d="m6 9 6 6 6-6"/>',
        "mixer": '<path d="M3 6h6m4 0h8M3 12h12m4 0h2M3 18h2m4 0h12"/><circle cx="11" cy="6" r="2"/><circle cx="17" cy="12" r="2"/><circle cx="7" cy="18" r="2"/>',
        "reset": '<path d="M3 11a9 9 0 1 1 2 7M3 4v7h7"/>',
        "clipboard": '<rect x="5" y="4" width="14" height="18" rx="2"/><path d="M9 4V2h6v2M9 10h6M9 14h6M9 18h4"/>',
        "zoom-in": '<circle cx="11" cy="11" r="6.5"/><path d="m20 20-4.3-4.3M11 8v6M8 11h6"/>',
        "trash": '<path d="M3 6h18M9 6V3h6v3M5 6l1 15h12l1-15M10 10v7m4-7v7"/>',
        "grid": '<rect x="3" y="3" width="7" height="7" rx="2"/><rect x="14" y="3" width="7" height="7" rx="2"/><rect x="3" y="14" width="7" height="7" rx="2"/><rect x="14" y="14" width="7" height="7" rx="2"/>',
        "ethernet": '<rect x="9" y="2" width="6" height="5" rx="1"/><rect x="2" y="17" width="6" height="5" rx="1"/><rect x="16" y="17" width="6" height="5" rx="1"/><path d="M12 7v5M5 17v-5h14v5"/>',
        "battery": '<rect x="2" y="7" width="17" height="10" rx="2.5"/><path d="M22 11v2"/>',
        "battery-charging": '<rect x="2" y="7" width="17" height="10" rx="2.5"/><path d="M22 11v2M11.5 9.5 9 12.5h3.5L10 15"/>',
        "leaf": '<path d="M5 19c0-9 5-14 15-14 0 10-5 15-14 15"/><path d="M5 21c2-5 5-8 9-10"/>',
        // Charger in but not charging (held at the charge limit): a plug inside the battery.
        "battery-plug": '<rect x="2" y="7" width="17" height="10" rx="2.5"/><path d="M22 11v2M9 9.3v1.6M12 9.3v1.6M7.9 11h5.2v.6a2.6 2.6 0 0 1-5.2 0V11ZM10.5 14.2v.9"/>',
        "plug": '<path d="M9 2v5M15 2v5M6 7h12v3a6 6 0 0 1-12 0V7ZM12 16v6"/>',
        // Power profile symbols, low to high: leaf (power saver / quiet), scale (balanced), gauge (performance).
        "balanced": '<path d="M12 4v16M8 20h8M5 7h14M5 7l-3 6a3 3 0 0 0 6 0L5 7ZM19 7l-3 6a3 3 0 0 0 6 0l-3-6Z"/>',
        "performance": '<path d="M3.5 17a8.5 8.5 0 1 1 17 0"/><path d="m12 17 4.5-5.5M6.5 12.5l1.2.8M12 8.5v1.4M17.5 12.5l-1.2.8"/><circle cx="12" cy="17" r="1.2"/>',
        // Fan: three blades around a hub (one blade, repeated at 120 and 240 degrees).
        "fan": '<circle cx="12" cy="12" r="1.7"/><path d="M12 10.3c-.6-2.5.2-6.6 3-7 2.7-.4 3.6 2.9 1.4 4.8-1.2 1-2.6 1.6-3.9 2.4"/><g transform="rotate(120 12 12)"><path d="M12 10.3c-.6-2.5.2-6.6 3-7 2.7-.4 3.6 2.9 1.4 4.8-1.2 1-2.6 1.6-3.9 2.4"/></g><g transform="rotate(240 12 12)"><path d="M12 10.3c-.6-2.5.2-6.6 3-7 2.7-.4 3.6 2.9 1.4 4.8-1.2 1-2.6 1.6-3.9 2.4"/></g>',
        "bolt": '<path d="M13 2 5 14h6l-1 8 8-12h-6l1-8Z"/>',
        "caps-lock": '<path d="M12 4 5 11.5h4V16h6v-4.5h4L12 4Z"/><path d="M8 19.5h8"/>',
        "caps-lock-filled": '<path fill="CURRENT" stroke="CURRENT" d="M12 3.4 4.5 11.2h4.1v4.4h6.8v-4.4h4.1L12 3.4Z"/><rect x="7.5" y="18.3" width="9" height="2.4" rx="1.2" fill="CURRENT" stroke="none"/>',
        "caps-lock-outline": '<path fill="none" stroke="CURRENT" d="M12 3.4 4.5 11.2h4.1v4.4h6.8v-4.4h4.1L12 3.4Z"/><path fill="none" stroke="CURRENT" d="M7.8 19.4h8.4"/>',
        "num-lock": '<rect x="5" y="4" width="14" height="16" rx="3"/><path d="M10 10.2 12 8.5v7M9.8 15.5h4.4"/>',
        "num-lock-filled": '<path fill="CURRENT" stroke="CURRENT" fill-rule="evenodd" d="M7.5 3.8h9A3.2 3.2 0 0 1 19.7 7v10a3.2 3.2 0 0 1-3.2 3.2h-9A3.2 3.2 0 0 1 4.3 17V7A3.2 3.2 0 0 1 7.5 3.8Zm4.2 4.3-2.2 1.8.9 1.1.8-.6v5.1h-1.4v1.4h4.4v-1.4h-1.4V8.1h-1.1Z"/>',
        "num-lock-outline": '<rect x="5" y="4" width="14" height="16" rx="3" fill="none" stroke="CURRENT"/><path fill="none" stroke="CURRENT" d="M10 10.2 12 8.5v7M9.8 15.5h4.4"/>',
        "touchpad": '<rect x="3" y="4.5" width="18" height="15" rx="2.5"/><path d="M3 15h18M12 15v4.5"/>',
        "touchpad-off": '<rect x="3" y="4.5" width="18" height="15" rx="2.5"/><path d="M12 15v4.5M3 3l18 18"/>',
        "keyboard": '<rect x="2.5" y="5" width="19" height="14" rx="2.5"/><path d="M6 9.5h.01M9.5 9.5h.01M13 9.5h.01M16.5 9.5h.01M7.5 14h9"/>',
        "keyboard-off": '<rect x="2.5" y="5" width="19" height="14" rx="2.5"/><path d="M7.5 14h9M3 3l18 18"/>',
        "keyboard-brightness": '<path d="M12 3.8v2.4M6.4 6.1l1.6 1.6M17.6 6.1l-1.6 1.6M3.2 11.2h2.2M18.6 11.2h2.2M8.2 13.5a3.8 3.8 0 0 1 7.6 0"/><rect x="3.5" y="13.5" width="17" height="6.2" rx="1.8"/><path d="M7.2 16.6h9.6"/>',
        "keyboard-brightness-off": '<rect x="3.5" y="13.5" width="17" height="6.2" rx="1.8"/><path d="M7.2 16.6h9.6M3.5 4.5l17 16"/>',
        "lock": '<rect x="5" y="11" width="14" height="10" rx="2"/><path d="M8 11V7a4 4 0 0 1 8 0v4"/>',
        "moon": '<path d="M20.2 14.4A8.2 8.2 0 0 1 9.6 3.8a8.5 8.5 0 1 0 10.6 10.6Z"/>',
        "nightlight": '<circle cx="12" cy="12" r="4"/><path d="M12 2.5v2M12 19.5v2M4.5 12h-2M21.5 12h-2M6.7 6.7l-1.4-1.4M18.7 18.7l-1.4-1.4M6.7 17.3l-1.4 1.4"/><path d="M16.2 7.8a3.8 3.8 0 0 1 0 5.4"/>',
        "coffee": '<path d="M17 8h1.5a3 3 0 0 1 0 6H17"/><path d="M4 8h13v7a5 5 0 0 1-5 5H9a5 5 0 0 1-5-5V8Z"/><path d="M7.5 3.5v2M10.5 2.5v3M13.5 3.5v2"/>',
        "power": '<path d="M12 3v9M6.3 6.8a8 8 0 1 0 11.4 0"/>',
        "wifi": '<path d="M2.5 8.8a14 14 0 0 1 19 0M5.5 12.3a9.5 9.5 0 0 1 13 0M8.6 15.7a5 5 0 0 1 6.8 0M12 19.5h.01"/>',
        "wifi-off": '<path d="M2.5 8.8a14 14 0 0 1 4.2-2.6M10.4 5a14 14 0 0 1 11.1 3.8M5.5 12.3a9.5 9.5 0 0 1 4-2.3M16.3 10.6a9.5 9.5 0 0 1 2.2 1.7M8.6 15.7a5 5 0 0 1 6.8 0M12 19.5h.01M3 3l18 18"/>',
        "bluetooth": '<path d="m7 7 10 10-5 5V2l5 5L7 17"/>',
        "bluetooth-off": '<path d="m17 17-5 5V12l-5 5M14.5 9.5 17 7l-5-5v4.5M3 3l18 18"/>',
        "gamepad": '<rect x="2" y="6" width="20" height="12" rx="5"/><path d="M6 12h4M8 10v4M15.5 11h.01M17.5 13h.01"/>',
        "camera": '<path d="M14.5 4h-5L7 7H4a2 2 0 0 0-2 2v9a2 2 0 0 0 2 2h16a2 2 0 0 0 2-2V9a2 2 0 0 0-2-2h-3l-2.5-3Z"/><circle cx="12" cy="13" r="3"/>',
        "video": '<rect x="2" y="4.5" width="14" height="15" rx="3"/><path d="m16 9.5 6-3.8v12.6l-6-3.8Z"/>',
        "video-off": '<rect x="2" y="4.5" width="14" height="15" rx="3"/><path d="m16 9.5 6-3.8v12.6l-6-3.8Z"/><path d="M2 2.5 22 21.5"/>',
        "screen-share": '<rect x="2" y="3" width="20" height="14" rx="2.5"/><path d="M8 21h8M12 17v4M12 13V7m-3 3 3-3 3 3"/>',
        "users": '<circle cx="9" cy="8" r="3.2"/><path d="M3 19a6 6 0 0 1 12 0"/><circle cx="17" cy="9" r="2.4"/><path d="M16 14.5a4.5 4.5 0 0 1 5 4.5"/>',
        "user": '<circle cx="12" cy="8.5" r="3.4"/><path d="M5 19.5a7 7 0 0 1 14 0"/>',
        "phone": '<path d="M22 16.92v3a2 2 0 0 1-2.18 2 19.79 19.79 0 0 1-8.63-3.07 19.5 19.5 0 0 1-6-6 19.79 19.79 0 0 1-3.07-8.67A2 2 0 0 1 4.11 2h3a2 2 0 0 1 2 1.72 12.84 12.84 0 0 0 .7 2.81 2 2 0 0 1-.45 2.11L8.09 9.91a16 16 0 0 0 6 6l1.27-1.27a2 2 0 0 1 2.11-.45 12.84 12.84 0 0 0 2.81.7A2 2 0 0 1 22 16.92Z"/>',
        "record": '<circle cx="12" cy="12" r="8"/><circle cx="12" cy="12" r="3.2"/>',
        "cpu": '<rect x="5" y="5" width="14" height="14" rx="2"/><rect x="9" y="9" width="6" height="6"/><path d="M9 2v3M15 2v3M9 19v3M15 19v3M2 9h3M2 15h3M19 9h3M19 15h3"/>',
        "gpu": '<rect x="3" y="6" width="18" height="11" rx="2"/><circle cx="9.5" cy="11.5" r="2.5"/><path d="M15 9.5v4M17.5 9.5v4M6 17v2M18 17v2"/>',
        "globe": '<circle cx="12" cy="12" r="9"/><path d="M3 12h18"/><path d="M12 3a14 14 0 0 1 0 18M12 3a14 14 0 0 0 0 18"/>',
        "external-link": '<path d="M14 4h6v6M10 14 20 4"/><path d="M18 13v5a2 2 0 0 1-2 2H6a2 2 0 0 1-2-2V8a2 2 0 0 1 2-2h5"/>',
        "warning": '<path d="M12 9v4M12 16.5h.01"/><path d="M10.3 4.2 2.8 17.5a2 2 0 0 0 1.7 3h15a2 2 0 0 0 1.7-3L13.7 4.2a2 2 0 0 0-3.4 0Z"/>',
        "mosque": '<path d="M15.8 6.4a3.8 3.8 0 1 1-4.8-3.7 3.1 3.1 0 0 0 4.8 3.7Z"/><path d="M4 21v-7a8 8 0 0 1 16 0v7M2 21h20M12 10v11M9 21v-3.5a3 3 0 0 1 6 0V21"/>',
        "prayer": '<path d="M17.2 14.2A6.6 6.6 0 0 1 8.8 5.8a6.8 6.8 0 1 0 8.4 8.4Z"/><path d="m16.5 4.5.7 1.6 1.6.7-1.6.7-.7 1.6-.7-1.6-1.6-.7 1.6-.7.7-1.6Z"/>',
        "check": '<path d="m5 12.5 4.2 4.3L19 7"/>',
        "check-circle": '<circle cx="12" cy="12" r="9"/><path d="m8.2 12.4 2.6 2.6 5.2-5.4"/>',
        "control-center": '<rect x="3" y="4" width="18" height="7" rx="3.5"/><circle cx="15.5" cy="7.5" r="1.6" fill="CURRENT" stroke="none"/><rect x="3" y="13" width="18" height="7" rx="3.5"/><circle cx="8.5" cy="16.5" r="1.6" fill="CURRENT" stroke="none"/>'
    })
    readonly property string svgHexColor: {
        const s = String(tint || "#ededed");
        if (s.length === 9 && s.charAt(0) === "#") {
            return "#" + s.slice(3, 9);
        }
        return s;
    }
    readonly property real svgAlpha: {
        const s = String(tint || "#ededed");
        if (s.length === 9 && s.charAt(0) === "#") {
            return Math.max(0.0, Math.min(1.0, Math.round((parseInt(s.slice(1, 3), 16) / 255) * 1000) / 1000));
        }
        return 1.0;
    }
    readonly property string svgBody: {
        let base = String(paths[iconName] || paths.sparkles).split("CURRENT").join(svgHexColor);
        if (iconName === "battery" && batteryLevel >= 0) {
            const pct = Math.max(0, Math.min(100, batteryLevel));
            if (pct > 0) {
                const fillW = Math.max(1.8, Math.round(12.8 * pct / 100 * 10) / 10);
                const fillCol = pct <= 20 ? "#ff453a" : svgHexColor;
                base += '<rect x="4.1" y="9.1" width="' + fillW + '" height="5.8" rx="1" fill="' + fillCol + '" stroke="none"/>';
            }
        }
        return base;
    }
    // Always use 6-digit #RRGGBB + stroke-opacity so QtSvg never drops rgba() strokes.
    source: "data:image/svg+xml," + encodeURIComponent('<svg xmlns="http://www.w3.org/2000/svg" width="24" height="24" viewBox="0 0 24 24" fill="none" stroke="' + svgHexColor + '" stroke-opacity="' + svgAlpha + '" stroke-width="1.9" stroke-linecap="round" stroke-linejoin="round">' + svgBody + '</svg>')
    sourceSize.width: Math.max(16, Math.round(width * (Screen.devicePixelRatio || 1)))
    sourceSize.height: Math.max(16, Math.round(height * (Screen.devicePixelRatio || 1)))
    fillMode: Image.PreserveAspectFit
    mipmap: false
    smooth: true
}
