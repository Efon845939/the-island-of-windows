// SPDX-License-Identifier: GPL-3.0-or-later
.pragma library
.import "I18n.js" as I18n

// Unified, non-redundant Control Center sidebar architecture:
// every sidebar icon maps 1:1 to a distinct domain and control group or rich view,
// keeping display (`sun`) separate from weather (`cloud-sun`) and media (`music`)
// separate from the per-app sound mixer (`mixer`).
var defaultGroupOrder = [
    "home",
    "connectivity",
    "display",
    "media",
    "sound",
    "weather",
    "calendar",
    "ai",
    "tools",
    "game"
];
var defaultGroupOrderString = defaultGroupOrder.join(",");

var groupCatalog = {
    home:         { id: "home",         tab: -1, titleKey: "cc.group.home",         fallback: "Controls",           icon: "control-center", settingKey: "" },
    connectivity: { id: "connectivity", tab: -1, titleKey: "cc.group.connectivity", fallback: "Network & Power",    icon: "wifi",           settingKey: "" },
    display:      { id: "display",      tab: -1, titleKey: "cc.group.display",      fallback: "Display & Lighting", icon: "sun",            settingKey: "" },
    media:        { id: "media",        tab: -1, titleKey: "cc.group.media",        fallback: "Media & Output",     icon: "music",          settingKey: "showMedia" },
    sound:        { id: "sound",        tab: 2,  titleKey: "nav.sound",             fallback: "Sound Mixer",        icon: "mixer",          settingKey: "moduleMixer" },
    weather:      { id: "weather",      tab: 3,  titleKey: "nav.weather",           fallback: "Weather",            icon: "cloud-sun",      settingKey: "moduleWeather" },
    calendar:     { id: "calendar",     tab: 4,  titleKey: "nav.calendar",          fallback: "Calendar",           icon: "calendar",       settingKey: "moduleCalendar" },
    ai:           { id: "ai",           tab: 5,  titleKey: "nav.ai",                fallback: "Ollama",             icon: "sparkles",       settingKey: "moduleAssistant" },
    tools:        { id: "tools",        tab: 6,  titleKey: "tools.title",           fallback: "Quick Tools",        icon: "grid",           settingKey: "moduleTools" },
    game:         { id: "game",         tab: 10, titleKey: "game.title",            fallback: "Game Mode",          icon: "gamepad",        settingKey: "moduleGame" }
};

var inlineGroupIds = ["home", "connectivity", "display", "media"];

var tileCatalog = [
    { id: "wifi",          titleKey: "cc.tile.wifi",          fallback: "Wi-Fi / Ethernet",   icon: "wifi" },
    { id: "bluetooth",     titleKey: "cc.tile.bluetooth",     fallback: "Bluetooth",          icon: "bluetooth" },
    { id: "battery",       titleKey: "cc.tile.battery",       fallback: "Battery & Power",    icon: "battery" },
    { id: "notifications", titleKey: "cc.tile.notifications", fallback: "Notifications",      icon: "bell" },
    { id: "dnd",           titleKey: "cc.tile.dnd",           fallback: "Do Not Disturb",     icon: "bell-off" },
    { id: "keep_awake",    titleKey: "cc.tile.keep_awake",    fallback: "Keep Awake",         icon: "coffee" },
    { id: "mic_mute",      titleKey: "cc.tile.mic_mute",      fallback: "Mute Microphone",    icon: "mic-off" },
    { id: "gamemode",      titleKey: "cc.tile.gamemode",      fallback: "Game Mode",          icon: "gamepad" },
    { id: "screenshot",    titleKey: "cc.tile.screenshot",    fallback: "Screenshot",         icon: "camera" },
    { id: "night_light",   titleKey: "cc.display.nightlight", fallback: "Night Shift",        icon: "nightlight" },
    { id: "dark_mode",     titleKey: "cc.display.darkmode",   fallback: "Dark Mode",          icon: "moon" },
    { id: "lock_screen",   titleKey: "cc.session.lock",       fallback: "Lock Screen",        icon: "lock" },
    { id: "volume",        titleKey: "cc.tile.volume",        fallback: "Volume Slider",      icon: "volume" },
    { id: "brightness",    titleKey: "cc.tile.brightness",    fallback: "Display Brightness", icon: "sun" },
    { id: "kb_brightness", titleKey: "cc.tile.kb_brightness", fallback: "Keyboard Backlight", icon: "keyboard-brightness" },
    { id: "media",         titleKey: "cc.tile.media",         fallback: "Now Playing Card",   icon: "music" },
    { id: "recording",     titleKey: "cc.tile.recording",     fallback: "Recorder Card",      icon: "record" }
];

function parseCsv(value) {
    var out = [];
    var seen = {};
    var parts = String(value === undefined || value === null ? "" : value).split(",");
    for (var i = 0; i < parts.length; i++) {
        var token = parts[i].trim();
        if (token && !seen[token]) {
            seen[token] = true;
            out.push(token);
        }
    }
    return out;
}

function parseSet(value) {
    var list = parseCsv(value);
    var map = {};
    for (var i = 0; i < list.length; i++) map[list[i]] = true;
    return map;
}

function normalizeGroupOrder(value) {
    var parts = parseCsv(value);
    var seen = {};
    var out = [];
    for (var i = 0; i < parts.length; i++) {
        var id = parts[i];
        // Migrate legacy "schedule" token smoothly into weather + calendar
        if (id === "schedule") {
            if (!seen.weather) { seen.weather = true; out.push("weather"); }
            if (!seen.calendar) { seen.calendar = true; out.push("calendar"); }
            continue;
        }
        if (groupCatalog[id] && !seen[id]) {
            seen[id] = true;
            out.push(id);
        }
    }
    for (var j = 0; j < defaultGroupOrder.length; j++) {
        if (!seen[defaultGroupOrder[j]]) out.push(defaultGroupOrder[j]);
    }
    return out;
}

function entryById(id, ctx) {
    var base = groupCatalog[id] || groupCatalog.home;
    return {
        id: base.id,
        tab: base.tab,
        title: ctx ? I18n.t(ctx, base.titleKey) : base.fallback,
        icon: base.icon,
        settingKey: base.settingKey || "",
        hidden: false
    };
}

function tabForGroup(id) {
    var base = groupCatalog[String(id || "home")];
    return base ? base.tab : -1;
}

function activeGroupIdFor(activeTab, currentGroup) {
    var t = Number(activeTab);
    if (!isNaN(t) && t >= 0) {
        for (var i = 0; i < defaultGroupOrder.length; i++) {
            var base = groupCatalog[defaultGroupOrder[i]];
            if (base && base.tab === t) return base.id;
        }
    }
    var g = String(currentGroup || "home");
    return groupCatalog[g] && groupCatalog[g].tab === -1 ? g : "home";
}

function isModuleEnabled(base, ctx) {
    if (!base.settingKey || !ctx || typeof ctx.setting !== "function") return true;
    return ctx.setting(base.settingKey, true) !== false;
}

function ongoingMap(ctx) {
    var map = {};
    if (!ctx) return map;
    if ((ctx.assistant && (ctx.assistant.busy === true || ctx.assistant.repairing === true))
        || ctx.aiSessionPinned === true
        || ctx.externalAiActive === true) {
        map.ai = true;
    }
    if (ctx.gameReplayActive === true || (ctx.gameContextActive === true && ctx.screenRecording === true)) {
        map.game = true;
    }
    return map;
}

function allGroups(orderValue, hiddenValue, ctx) {
    var order = normalizeGroupOrder(orderValue);
    var hidden = parseSet(hiddenValue);
    var ongoing = ongoingMap(ctx);
    var out = [];
    for (var i = 0; i < order.length; i++) {
        var id = order[i];
        var base = groupCatalog[id];
        out.push({
            id: id,
            tab: base.tab,
            title: ctx ? I18n.t(ctx, base.titleKey) : base.fallback,
            icon: base.icon,
            settingKey: base.settingKey || "",
            ongoing: ongoing[id] === true,
            hidden: hidden[id] === true || !isModuleEnabled(base, ctx)
        });
    }
    // Pin ongoing non-Home activities (e.g. an active AI conversation or screen replay/recording) right to the start after Home.
    var pinnedHome = [];
    var pinnedActive = [];
    var regular = [];
    for (var j = 0; j < out.length; j++) {
        var row = out[j];
        if (row.id === "home") pinnedHome.push(row);
        else if (!row.hidden && row.ongoing) pinnedActive.push(row);
        else regular.push(row);
    }
    return pinnedHome.concat(pinnedActive).concat(regular);
}

function visibleGroups(orderValue, hiddenValue, ctx) {
    var list = allGroups(orderValue, hiddenValue, ctx).filter(function(item) { return !item.hidden; });
    if (list.length > 0) return list;
    return [entryById("home", ctx)];
}

function inlineGroups(orderValue, hiddenValue, ctx) {
    return visibleGroups(orderValue, hiddenValue, ctx).filter(function(item) { return item.tab === -1; });
}

function isTileVisible(hiddenTilesValue, id) {
    return parseSet(hiddenTilesValue)[String(id || "")] !== true;
}

function toggleCsvToken(csvValue, token) {
    var list = parseCsv(csvValue);
    var idx = list.indexOf(token);
    if (idx >= 0) list.splice(idx, 1);
    else list.push(token);
    return list.join(",");
}

function moveGroupOrder(orderValue, id, delta) {
    var order = normalizeGroupOrder(orderValue);
    var idx = order.indexOf(id);
    if (idx < 0) return order.join(",");
    var next = idx + delta;
    if (next < 0 || next >= order.length) return order.join(",");
    var tmp = order[idx];
    order[idx] = order[next];
    order[next] = tmp;
    return order.join(",");
}

var quickActionIds = [
    "dnd",
    "gamemode",
    "keep_awake",
    "mic_mute",
    "recording",
    "screenshot",
    "night_light",
    "dark_mode",
    "lock_screen"
];

function parseTileUsage(usageJson) {
    var out = {};
    if (!usageJson) return out;
    try {
        var parsed = typeof usageJson === "string" ? JSON.parse(usageJson || "{}") : usageJson;
        if (parsed && typeof parsed === "object" && !Array.isArray(parsed)) {
            for (var k in parsed) {
                var n = Number(parsed[k]);
                if (n > 0 && isFinite(n)) out[k] = Math.floor(n);
            }
        }
    } catch (e) {}
    return out;
}

function recordTileUsage(usageJson, id) {
    var key = String(id || "");
    if (quickActionIds.indexOf(key) < 0) return String(usageJson || "{}");
    var counts = parseTileUsage(usageJson);
    counts[key] = (counts[key] || 0) + 1;
    return JSON.stringify(counts);
}

function topQuickActionIds(hiddenTilesValue, usageJson, maxCount) {
    var hidden = parseSet(hiddenTilesValue);
    var counts = parseTileUsage(usageJson);
    var limit = Math.max(1, Number(maxCount) || 5);
    var candidates = [];
    for (var i = 0; i < quickActionIds.length; i++) {
        var id = quickActionIds[i];
        if (hidden[id] !== true) candidates.push({ id: id, count: counts[id] || 0, order: i });
    }
    candidates.sort(function(a, b) {
        if (b.count !== a.count) return b.count - a.count;
        return a.order - b.order;
    });
    return candidates.slice(0, limit).map(function(item) { return item.id; });
}

function tilesForCustomizer(hiddenTilesValue, ctx, usageJson) {
    var hidden = parseSet(hiddenTilesValue);
    var counts = parseTileUsage(usageJson);
    return tileCatalog.map(function(t) {
        return {
            id: t.id,
            title: ctx ? I18n.t(ctx, t.titleKey) : t.fallback,
            icon: t.icon,
            visible: hidden[t.id] !== true,
            usageCount: counts[t.id] || 0
        };
    });
}

// Apple iOS 18 Control Center modular widget catalog & 4-column bin-packer reflow engine
var builtInGalleryWidgets = [
    { id: "claude_5h",     cat: "ai",      title: "Claude 5s Limiti",     icon: "claude",      sizes: ["1x1", "2x1", "2x2"], defaultSize: "2x1", detail: "5 saatlik pencere & kalan süre" },
    { id: "codex_5h",      cat: "ai",      title: "Codex / GPT 5s",       icon: "codex",       sizes: ["1x1", "2x1", "2x2"], defaultSize: "2x1", detail: "5 saatlik & haftalık limit" },
    { id: "ollama",        cat: "ai",      title: "Ollama Yerel AI",      icon: "sparkles",    sizes: ["1x1", "2x1", "2x2"], defaultSize: "2x1", detail: "Yerel modeller & sohbet" },
    { id: "notifications", cat: "system",  title: "Bildirimler",          icon: "bell",        sizes: ["1x1", "2x1"],        defaultSize: "1x1", detail: "Okunmamış sayısı & aç" },
    { id: "dnd",           cat: "system",  title: "Rahatsız Etme",        icon: "bell-off",    sizes: ["1x1", "2x1"],        defaultSize: "1x1", detail: "Bildirimleri sustur" },
    { id: "wifi",          cat: "connect", title: "Wi-Fi / Ağ",           icon: "wifi",        sizes: ["1x1", "2x1", "2x2"], defaultSize: "2x1", detail: "Bağlantı & ağ menüsü" },
    { id: "bluetooth",     cat: "connect", title: "Bluetooth",            icon: "bluetooth",   sizes: ["1x1", "2x1", "2x2"], defaultSize: "2x1", detail: "Cihazlar & ses aktarımı" },
    { id: "battery",       cat: "system",  title: "Pil & Güç",            icon: "battery",     sizes: ["1x1", "2x1", "2x2"], defaultSize: "2x1", detail: "Yüzde & performans modu" },
    { id: "sys_cpu",       cat: "system",  title: "Sistem / Isı",         icon: "cpu",         sizes: ["1x1", "2x1", "2x2", "4x1"], defaultSize: "2x1", detail: "CPU · RAM · GPU · Sıcaklık" },
    { id: "weather_mini",  cat: "tools",   title: "Hava Durumu",          icon: "cloud-sun",   sizes: ["1x1", "2x1", "2x2"], defaultSize: "2x1", detail: "Anlık sıcaklık & durum" },
    { id: "calendar_next", cat: "tools",   title: "Sıradaki Etkinlik",    icon: "calendar",    sizes: ["2x1", "2x2", "4x1"], defaultSize: "2x1", detail: "Yaklaşan takvim randevusu" },
    { id: "emoji",         cat: "tools",   title: "Emoji & GIF Seçici",   icon: "sparkles",    sizes: ["1x1", "2x1"],        defaultSize: "1x1", detail: "Emoji, Kaomoji, Sticker, GIF" },
    { id: "clipboard",     cat: "tools",   title: "Pano Geçmişi",         icon: "clipboard",   sizes: ["1x1", "2x1"],        defaultSize: "1x1", detail: "Kopyalananları aç" },
    { id: "gamemode",      cat: "tools",   title: "Oyun Modu",            icon: "gamepad",     sizes: ["1x1", "2x1"],        defaultSize: "1x1", detail: "Performans & son 1dk klip" },
    { id: "keep_awake",    cat: "system",  title: "Uyanık Tut",           icon: "coffee",      sizes: ["1x1", "2x1"],        defaultSize: "1x1", detail: "Ekran uyumasını engelle" },
    { id: "mic_mute",      cat: "system",  title: "Mikrofon",             icon: "mic",         sizes: ["1x1", "2x1"],        defaultSize: "1x1", detail: "Mikrofonu kapat / aç" },
    { id: "screenshot",    cat: "tools",   title: "Ekran Görüntüsü",      icon: "camera",      sizes: ["1x1", "2x1"],        defaultSize: "1x1", detail: "Anlık yakala" },
    { id: "night_light",   cat: "display", title: "Gece Işığı",           icon: "nightlight",  sizes: ["1x1", "2x1"],        defaultSize: "1x1", detail: "Sıcak renk filtresi" },
    { id: "dark_mode",     cat: "display", title: "Koyu Tema",            icon: "moon",        sizes: ["1x1", "2x1"],        defaultSize: "1x1", detail: "Açık / koyu tema geçişi" },
    { id: "lock_screen",   cat: "system",  title: "Ekranı Kilitle",       icon: "lock",        sizes: ["1x1", "2x1"],        defaultSize: "1x1", detail: "Oturumu hemen kilitle" }
];

function sizeToSpan(sz) {
    if (sz === "2x2") return { w: 2, h: 2 };
    if (sz === "2x1") return { w: 2, h: 1 };
    if (sz === "4x1") return { w: 4, h: 1 };
    return { w: 1, h: 1 };
}

function spanToSize(w, h) {
    if (w >= 4) return "4x1";
    if (w >= 2 && h >= 2) return "2x2";
    if (w >= 2) return "2x1";
    return "1x1";
}

function allowedSizesFor(id) {
    var key = String(id || "");
    if (key.indexOf("desktop:") === 0) return ["1x1", "2x1", "2x2"];
    for (var i = 0; i < builtInGalleryWidgets.length; i++) {
        if (builtInGalleryWidgets[i].id === key) return builtInGalleryWidgets[i].sizes;
    }
    return ["1x1", "2x1"];
}

function widgetMeta(id, widgetsData) {
    var key = String(id || "");
    for (var i = 0; i < builtInGalleryWidgets.length; i++) {
        if (builtInGalleryWidgets[i].id === key) return builtInGalleryWidgets[i];
    }
    if (key.indexOf("desktop:") === 0) {
        var apps = (widgetsData && widgetsData.apps && widgetsData.apps.length !== undefined) ? widgetsData.apps : [];
        for (var j = 0; j < apps.length; j++) {
            if (apps[j].id === key) {
                return {
                    id: key,
                    cat: "apps",
                    title: String(apps[j].title || key.slice(8)),
                    icon: "external-link",
                    desktopIcon: String(apps[j].icon || ""),
                    desktopId: String(apps[j].desktopId || key.slice(8)),
                    sizes: ["1x1", "2x1", "2x2"],
                    defaultSize: "2x1",
                    detail: String(apps[j].subtitle || "Kurulu uygulama")
                };
            }
        }
        return {
            id: key, cat: "apps",
            title: key.slice(8).replace(/\.desktop$/, ""),
            icon: "external-link", sizes: ["1x1", "2x1", "2x2"], defaultSize: "2x1", detail: "Uygulamayı başlat"
        };
    }
    return { id: key, cat: "system", title: key, icon: "sparkles", sizes: ["1x1", "2x1"], defaultSize: "1x1", detail: "" };
}

function parseWidgetLayout(jsonStr) {
    if (!jsonStr || String(jsonStr).trim() === "") return [];
    try {
        var parsed = typeof jsonStr === "string" ? JSON.parse(jsonStr) : jsonStr;
        if (!Array.isArray(parsed)) return [];
        var out = [];
        for (var i = 0; i < parsed.length; i++) {
            var it = parsed[i];
            if (!it || !it.id) continue;
            var sz = it.size ? String(it.size) : spanToSize(Number(it.w || 1), Number(it.h || 1));
            var sp = sizeToSpan(sz);
            out.push({ id: String(it.id), size: spanToSize(sp.w, sp.h), w: sp.w, h: sp.h });
        }
        return out;
    } catch (e) {
        return [];
    }
}

function reflowGrid(items, cols) {
    var numCols = Math.max(2, Number(cols) || 4);
    var grid = [];
    function fits(r, c, w, h) {
        if (c + w > numCols) return false;
        for (var dr = 0; dr < h; dr++) {
            var rowArr = grid[r + dr];
            if (!rowArr) continue;
            for (var dc = 0; dc < w; dc++) {
                if (rowArr[c + dc]) return false;
            }
        }
        return true;
    }
    function mark(r, c, w, h) {
        for (var dr = 0; dr < h; dr++) {
            if (!grid[r + dr]) grid[r + dr] = [];
            for (var dc = 0; dc < w; dc++) grid[r + dr][c + dc] = true;
        }
    }
    var placed = [];
    var maxRow = 0;
    for (var i = 0; i < items.length; i++) {
        var it = items[i];
        var w = Math.min(numCols, Math.max(1, Number(it.w || 1)));
        var h = Math.max(1, Number(it.h || 1));
        var r = 0, found = false, foundCol = 0, foundRow = 0;
        while (!found && r < 40) {
            for (var c = 0; c <= numCols - w; c++) {
                if (fits(r, c, w, h)) {
                    found = true; foundRow = r; foundCol = c; break;
                }
            }
            r++;
        }
        mark(foundRow, foundCol, w, h);
        if (foundRow + h > maxRow) maxRow = foundRow + h;
        placed.push({
            index: i,
            id: it.id,
            size: spanToSize(w, h),
            w: w,
            h: h,
            col: foundCol,
            row: foundRow
        });
    }
    return { items: placed, rows: maxRow };
}

function addWidget(jsonStr, id, optSize) {
    var list = parseWidgetLayout(jsonStr);
    var sizes = allowedSizesFor(id);
    var sz = (optSize && sizes.indexOf(optSize) >= 0) ? optSize : (sizes.indexOf("2x1") >= 0 ? "2x1" : sizes[0]);
    var sp = sizeToSpan(sz);
    list.push({ id: String(id), size: sz, w: sp.w, h: sp.h });
    return JSON.stringify(list);
}

function removeWidget(jsonStr, idx) {
    var list = parseWidgetLayout(jsonStr);
    if (idx >= 0 && idx < list.length) list.splice(idx, 1);
    return JSON.stringify(list);
}

function cycleWidgetSize(jsonStr, idx) {
    var list = parseWidgetLayout(jsonStr);
    if (idx < 0 || idx >= list.length) return String(jsonStr || "[]");
    var sizes = allowedSizesFor(list[idx].id);
    var curIdx = sizes.indexOf(list[idx].size);
    var nextSz = sizes[(curIdx + 1) % sizes.length];
    var sp = sizeToSpan(nextSz);
    list[idx].size = nextSz;
    list[idx].w = sp.w;
    list[idx].h = sp.h;
    return JSON.stringify(list);
}

function moveWidget(jsonStr, idx, delta) {
    var list = parseWidgetLayout(jsonStr);
    var next = idx + delta;
    if (idx < 0 || idx >= list.length || next < 0 || next >= list.length) return String(jsonStr || "[]");
    var tmp = list[idx];
    list[idx] = list[next];
    list[next] = tmp;
    return JSON.stringify(list);
}

function parseHeaderSlots(csvStr) {
    var defaults = ["wifi", "bluetooth", "battery", "notifications"];
    var list = parseCsv(csvStr);
    if (!list.length) return defaults;
    return list.slice(0, 4);
}

function replaceHeaderSlot(csvStr, slotIndex, newId) {
    var slots = parseHeaderSlots(csvStr);
    if (slotIndex >= 0 && slotIndex < slots.length && newId) {
        slots[slotIndex] = String(newId);
    } else if (newId && slots.length < 4) {
        slots.push(String(newId));
    }
    return slots.join(",");
}
