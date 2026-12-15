.pragma library
.import "I18n.js" as I18n
// Shortcut row catalog and order normalisation, shared by IslandHub.qml and configLayout.qml.
// Apps (9), Notifications (1) and Clipboard (8) left the row: the bell sits in the home header
// and the clipboard opens with Super+V. Stored orders that still list them are cleaned by normalize().

var defaultOrder = [2, 3, 4, 5, 6, 10];
var defaultString = "2,3,4,5,6,10";

var catalog = {
    2: { title: "Sound", i18nKey: "nav.sound", icon: "volume", tab: 2, key: "moduleMixer" },
    3: { title: "Weather", i18nKey: "nav.weather", icon: "sun", tab: 3, key: "moduleWeather" },
    4: { title: "Calendar", i18nKey: "nav.calendar", icon: "calendar", tab: 4, key: "moduleCalendar" },
    5: { title: "Ollama", i18nKey: "nav.ai", icon: "sparkles", tab: 5, key: "moduleAssistant" },
    6: { title: "Quick Tools", i18nKey: "tools.title", icon: "grid", tab: 6, key: "moduleTools" },
    10: { title: "Game Mode", i18nKey: "game.title", icon: "gamepad", tab: 10, key: "moduleGame" }
};

// Unknown or duplicate ids are dropped; ids missing from the string are appended
// in default order, so the result always holds every catalog tab exactly once.
function normalize(value) {
    var seen = {};
    var out = [];
    var parts = String(value === undefined || value === null ? "" : value).split(",");
    for (var i = 0; i < parts.length; i++) {
        var id = parseInt(parts[i].trim(), 10);
        if (!isNaN(id) && catalog[id] !== undefined && !seen[id]) {
            seen[id] = true;
            out.push(id);
        }
    }
    for (var j = 0; j < defaultOrder.length; j++) {
        if (!seen[defaultOrder[j]]) out.push(defaultOrder[j]);
    }
    return out;
}

function entries(value, ctx) {
    return normalize(value).map(function(id) {
        var base = catalog[id];
        return {
            title: ctx ? I18n.t(ctx, base.i18nKey) : base.title,
            icon: base.icon,
            tab: base.tab,
            key: base.key
        };
    });
}

function serialize(ids) {
    return ids.join(",");
}
