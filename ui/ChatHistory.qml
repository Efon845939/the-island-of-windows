import QtQuick
import QtQuick.LocalStorage
// Saved assistant chats, kept on this computer in the QML offline storage (SQLite) of the process that
// runs the island: ~/.local/share/plasmashell/QML/OfflineStorage/Databases/ under Plasma.
// Text only: callers pass {role, content, hadImage} items. Images, tool calls and tool results are never stored.
QtObject {
    id: store
    readonly property int maxChats: 50
    readonly property int maxMessages: 200
    readonly property int maxChars: 20000
    property var db: null
    property bool failed: false
    function open() {
        if (db || failed) return db;
        try {
            db = LocalStorage.openDatabaseSync("EfonIslandChats", "", "Dynamic Island yerel sohbet geçmişi", 4000000);
            db.transaction(function(tx) {
                tx.executeSql("CREATE TABLE IF NOT EXISTS chats(id TEXT PRIMARY KEY, title TEXT, model TEXT, created REAL, updated REAL, count INTEGER, messages TEXT)");
                tx.executeSql("CREATE TABLE IF NOT EXISTS meta(key TEXT PRIMARY KEY, value TEXT)");
                // Older databases have no server column; every chat saved before it was an Ollama chat.
                const cols = tx.executeSql("PRAGMA table_info(chats)").rows;
                let hasServer = false;
                for (let i = 0; i < cols.length; i++) if (String(cols.item(i).name) === "server") hasServer = true;
                if (!hasServer) tx.executeSql("ALTER TABLE chats ADD COLUMN server TEXT");
            });
        } catch (e) { db = null; failed = true; }
        return db;
    }
    // Only plain user/assistant text survives, capped in count and length.
    function clean(list) {
        return (list || []).filter(m => m && (m.role === "user" || m.role === "assistant") && !m.tool_calls && typeof m.content === "string" && m.content.trim())
            .slice(-maxMessages)
            .map(function(m) { const item = {role: m.role, content: m.content.slice(0, maxChars)}; if (m.hadImage) item.hadImage = true; return item; });
    }
    function list() {
        const out = [];
        if (!open()) return out;
        try {
            db.readTransaction(function(tx) {
                const rows = tx.executeSql("SELECT id, title, model, server, updated, count FROM chats ORDER BY updated DESC LIMIT ?", [maxChats]).rows;
                for (let i = 0; i < rows.length; i++) {
                    const r = rows.item(i);
                    out.push({id: String(r.id), title: String(r.title || ""), model: String(r.model || ""), server: String(r.server || "ollama"), updated: Number(r.updated) || 0, count: Number(r.count) || 0});
                }
            });
        } catch (e) {}
        return out;
    }
    function load(id) {
        let found = null;
        if (!id || !open()) return found;
        try {
            db.readTransaction(function(tx) {
                const rows = tx.executeSql("SELECT messages FROM chats WHERE id = ?", [id]).rows;
                if (rows.length) found = clean(JSON.parse(rows.item(0).messages));
            });
        } catch (e) { found = null; }
        return found;
    }
    // Creates or updates one chat (an Ollama chat), then drops the oldest beyond maxChats.
    function save(id, title, model, messages) { return saveOn(id, title, model, messages, "ollama"); }
    // Same, recording the local server the chat ran on (ollama, llamacpp, lmstudio, jan).
    function saveOn(id, title, model, messages, server) {
        const items = clean(messages);
        if (!id || !items.length || !open()) return false;
        const now = Date.now();
        try {
            db.transaction(function(tx) {
                const old = tx.executeSql("SELECT created FROM chats WHERE id = ?", [id]).rows;
                const created = old.length ? Number(old.item(0).created) : now;
                tx.executeSql("INSERT OR REPLACE INTO chats(id, title, model, server, created, updated, count, messages) VALUES (?, ?, ?, ?, ?, ?, ?, ?)",
                              [id, String(title || "").slice(0, 120), String(model || ""), String(server || "ollama"), created, now, items.length, JSON.stringify(items)]);
                tx.executeSql("DELETE FROM chats WHERE id NOT IN (SELECT id FROM chats ORDER BY updated DESC LIMIT ?)", [maxChats]);
            });
        } catch (e) { return false; }
        return true;
    }
    function remove(id) {
        if (!id || !open()) return;
        try { db.transaction(function(tx) { tx.executeSql("DELETE FROM chats WHERE id = ?", [id]); }); } catch (e) {}
    }
    function current() {
        let value = "";
        if (!open()) return value;
        try {
            db.readTransaction(function(tx) {
                const rows = tx.executeSql("SELECT value FROM meta WHERE key = 'current'").rows;
                if (rows.length) value = String(rows.item(0).value || "");
            });
        } catch (e) {}
        return value;
    }
    function setCurrent(id) {
        if (!open()) return;
        try { db.transaction(function(tx) { tx.executeSql("INSERT OR REPLACE INTO meta(key, value) VALUES ('current', ?)", [String(id || "")]); }); } catch (e) {}
    }
}
