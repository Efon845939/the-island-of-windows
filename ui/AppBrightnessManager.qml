// SPDX-License-Identifier: GPL-3.0-or-later
import QtQuick

QtObject {
    id: manager
    property var rootItem: null
    property var screenBackend: null
    property var keyboardBackend: null
    property var rawState: ({})
    property bool enabled: true
    property bool syncScreen: true
    property bool syncKeyboard: true
    property string rawRulesJson: "{}"
    property string localRulesJson: "{}"
    property bool useLocalRulesOnly: false
    property bool lowPowerActive: false
    property int lowPowerScreenCap: 100
    property bool lowPowerKillKeyboard: false

    property string settledAppKey: ""
    property string _pendingAppKey: ""
    property var recentApps: []

    property bool _screenSeeded: false
    property bool _kbdSeeded: false
    property double _screenIgnoreUntil: 0
    property int _screenPendingVal: -1
    property int _screenLastHw: -1
    property double _kbdIgnoreUntil: 0
    property int _kbdPendingVal: -1
    property int _kbdLastHw: -1

    readonly property string effectiveRulesJson: (useLocalRulesOnly || !rootItem || typeof rootItem.setSetting !== "function")
        ? localRulesJson
        : String(rawRulesJson || "{}")

    readonly property var _appAliases: ({
        "zen": "app.zen_browser.zen",
        "zen-bin": "app.zen_browser.zen",
        "zen-browser": "app.zen_browser.zen",
        "zen-alpha": "app.zen_browser.zen",
        "zen-twilight": "app.zen_browser.zen",
        "sober": "org.vinegarhq.sober",
        "firefox": "org.mozilla.firefox",
        "chrome": "google-chrome"
    })
    readonly property var _friendlyNames: ({
        "app.zen_browser.zen": "Zen Browser",
        "org.vinegarhq.sober": "Roblox (Sober)",
        "org.mozilla.firefox": "Firefox",
        "google-chrome": "Google Chrome",
        "chromium": "Chromium",
        "brave-browser": "Brave",
        "com.brave.browser": "Brave",
        "vivaldi-stable": "Vivaldi",
        "discord": "Discord",
        "com.discordapp.discord": "Discord",
        "vesktop": "Vesktop",
        "dev.vencord.vesktop": "Vesktop",
        "org.kde.konsole": "Konsole",
        "konsole": "Konsole",
        "org.kde.dolphin": "Dolphin",
        "dolphin": "Dolphin",
        "org.kde.kate": "Kate",
        "kate": "Kate",
        "code": "VS Code",
        "code-oss": "VS Code",
        "antigravity": "Antigravity",
        "com.spotify.client": "Spotify",
        "spotify": "Spotify",
        "com.obsproject.studio": "OBS Studio",
        "obs": "OBS Studio",
        "steam": "Steam",
        "steam_app_252950": "Rocket League",
        "steam_app_730": "Counter-Strike 2",
        "steam_app_570": "Dota 2",
        "steam_app_1091500": "Cyberpunk 2077",
        "steam_app_1245620": "Elden Ring"
    })

    function _cleanId(value) {
        if (typeof value !== "string") return "";
        const s = value.trim().toLowerCase().replace(/\.desktop$/, "");
        return /^[a-z0-9_.-]{1,96}$/.test(s) ? s : "";
    }
    function _isIgnoredWindow(key) {
        return !key
            || key === "plasmashell"
            || key === "org.kde.plasmashell"
            || key === "kwin_wayland"
            || key === "kwin_x11"
            || key === "ksmserver"
            || key === "kscreenlocker"
            || key === "xdg-desktop-portal-kde"
            || key === "org.kde.polkit-kde-authentication-agent-1";
    }
    function canonicalAppKey(st) {
        if (!st || typeof st !== "object") return "";
        const desk = _cleanId(st.desktopEntry);
        const cls = _cleanId(st.resourceClass);
        const raw = !_isIgnoredWindow(desk) ? desk : (!_isIgnoredWindow(cls) ? cls : "");
        if (!raw) return "";
        return _appAliases[raw] || raw;
    }
    function friendlyName(appKey) {
        const key = _cleanId(appKey);
        if (!key) return "Masaüstü (Varsayılan)";
        if (_friendlyNames[key]) return _friendlyNames[key];
        if (/^steam_app_\d+$/.test(key)) return "Steam (" + key.replace("steam_app_", "") + ")";
        let tail = key.replace(/^net\.lutris\./, "").replace(/\.exe$/, "");
        const parts = tail.split(".");
        if (parts.length > 1 && /^(com|org|net|io|app|dev|me|xyz|tv|org\.kde|org\.gnome)$/.test(parts[0])) {
            tail = parts[parts.length - 1];
        }
        tail = tail.replace(/([a-z])([A-Z])/g, "$1 $2").replace(/[_-]+/g, " ").trim();
        if (!tail) return key;
        return tail.charAt(0).toUpperCase() + tail.slice(1);
    }
    function shortBadgeName(appKey) {
        const key = _cleanId(appKey);
        if (!key) return "Genel";
        if (key === "app.zen_browser.zen") return "Zen";
        if (key === "org.vinegarhq.sober") return "Roblox";
        if (key === "steam_app_730") return "CS2";
        const full = friendlyName(key);
        const first = full.split(/\s+/)[0] || full;
        return first.length > 10 ? first.slice(0, 9) + "…" : first;
    }

    function _validPercent(channel, val) {
        if (typeof val !== "number" || !Number.isFinite(val)) return -1;
        if (channel === "screen") return Math.max(1, Math.min(100, Math.round(val)));
        const kbd = keyboardBackend;
        if (kbd && typeof kbd.clampPercent === "function") return kbd.clampPercent(val);
        return Math.max(0, Math.min(100, Math.round(val)));
    }
    function _backendFor(channel) {
        return channel === "screen" ? screenBackend : keyboardBackend;
    }
    function _syncEnabled(channel) {
        return channel === "screen" ? syncScreen : syncKeyboard;
    }
    function _parseRules(text) {
        const out = { default: {}, apps: {} };
        if (!text || typeof text !== "string") return out;
        try {
            const raw = JSON.parse(text);
            if (!raw || typeof raw !== "object" || Array.isArray(raw)) return out;
            if (raw.default && typeof raw.default === "object" && !Array.isArray(raw.default)) {
                const ds = _validPercent("screen", Number(raw.default.screen));
                const dk = _validPercent("keyboard", Number(raw.default.keyboard));
                if (raw.default.screen !== undefined && raw.default.screen !== null && ds >= 1) out.default.screen = ds;
                if (raw.default.keyboard !== undefined && raw.default.keyboard !== null && dk >= 0) out.default.keyboard = dk;
            }
            if (raw.apps && typeof raw.apps === "object" && !Array.isArray(raw.apps)) {
                for (const rawK in raw.apps) {
                    const cleaned = _cleanId(rawK);
                    const k = cleaned ? (_appAliases[cleaned] || cleaned) : "";
                    const entry = raw.apps[rawK];
                    if (!k || _isIgnoredWindow(k) || !entry || typeof entry !== "object" || Array.isArray(entry)) continue;
                    const rec = { name: (typeof entry.name === "string" && entry.name.trim()) ? entry.name.trim().slice(0, 48) : friendlyName(k) };
                    let keep = false;
                    if (entry.screen !== undefined && entry.screen !== null) {
                        const sv = _validPercent("screen", Number(entry.screen));
                        if (sv >= 1) { rec.screen = sv; keep = true; }
                    }
                    if (entry.keyboard !== undefined && entry.keyboard !== null) {
                        const kv = _validPercent("keyboard", Number(entry.keyboard));
                        if (kv >= 0) { rec.keyboard = kv; keep = true; }
                    }
                    if (keep) out.apps[k] = rec;
                }
            }
        } catch (e) {}
        return out;
    }
    property var openAppKeys: []
    property var _taskModelObj: null
    property bool _hasLiveTaskWindows: false

    function _taskRoleId(tm, wantedName, fallbackRole) {
        try {
            if (tm && typeof tm.roleNames === "function") {
                const roles = tm.roleNames();
                for (const rk in roles) {
                    if (String(roles[rk]) === wantedName) return Number(rk);
                }
            }
        } catch (e) {}
        return fallbackRole;
    }

    function _initOpenWindowTracker() {
        if (_taskModelObj) {
            refreshOpenWindows();
            return;
        }
        try {
            _taskModelObj = Qt.createQmlObject(
                'import org.kde.taskmanager as TM; TM.TasksModel { filterByScreen: false; filterByVirtualDesktop: false; filterByActivity: false }',
                manager, "AppBrightnessTasksModel"
            );
            refreshOpenWindows();
        } catch (e) {
            _taskModelObj = null;
        }
    }

    function refreshOpenWindows() {
        if (!_taskModelObj || typeof _taskModelObj.rowCount !== "function") return;
        try {
            const rows = _taskModelObj.rowCount();
            if (rows > 0) _hasLiveTaskWindows = true;
            else if (!_hasLiveTaskWindows) return;
            const appIdRole = _taskRoleId(_taskModelObj, "AppId", 257);
            const appNameRole = _taskRoleId(_taskModelObj, "AppName", 258);
            const activeRole = _taskRoleId(_taskModelObj, "IsActive", 272);
            const activeKeys = [];
            const otherKeys = [];
            const seen = ({});
            for (let i = 0; i < rows; i++) {
                const idx = _taskModelObj.index(i, 0);
                const aid = String(_taskModelObj.data(idx, appIdRole) || "").trim();
                const aname = String(_taskModelObj.data(idx, appNameRole) || "").trim();
                const k = canonicalAppKey({ desktopEntry: aid, resourceClass: aname });
                if (!k || seen[k]) continue;
                seen[k] = true;
                if (_taskModelObj.data(idx, activeRole) === true) activeKeys.push(k);
                else otherKeys.push(k);
            }
            const next = activeKeys.concat(otherKeys);
            if (JSON.stringify(next) !== JSON.stringify(openAppKeys)) {
                openAppKeys = next;
            }
        } catch (e) {}
    }

    function _saveRules(obj) {
        const nextJson = JSON.stringify(obj);
        if (nextJson === effectiveRulesJson) return;
        if (useLocalRulesOnly || !rootItem || typeof rootItem.setSetting !== "function") {
            localRulesJson = nextJson;
        } else {
            rootItem.setSetting("perAppBrightnessRules", nextJson);
        }
    }
    function _cloneRules() {
        const parsed = _parseRules(effectiveRulesJson);
        return {
            default: Object.assign({}, parsed.default),
            apps: Object.assign({}, parsed.apps)
        };
    }

    readonly property var rulesModel: _parseRules(effectiveRulesJson)
    readonly property string currentKey: settledAppKey
    readonly property string currentLabel: friendlyName(settledAppKey)
    readonly property string currentShortLabel: shortBadgeName(settledAppKey)
    readonly property int defaultScreenPercent: {
        if (typeof rulesModel.default.screen === "number") return rulesModel.default.screen;
        return screenBackend && screenBackend.available ? screenBackend.percent : 100;
    }
    readonly property int defaultKeyboardPercent: {
        if (typeof rulesModel.default.keyboard === "number") return rulesModel.default.keyboard;
        return keyboardBackend && keyboardBackend.available ? keyboardBackend.percent : 0;
    }
    readonly property bool currentHasCustomScreen: !!(settledAppKey && rulesModel.apps[settledAppKey] && typeof rulesModel.apps[settledAppKey].screen === "number")
    readonly property bool currentHasCustomKeyboard: !!(settledAppKey && rulesModel.apps[settledAppKey] && typeof rulesModel.apps[settledAppKey].keyboard === "number")
    readonly property bool currentHasAnyCustom: currentHasCustomScreen || currentHasCustomKeyboard
    readonly property int activeEffectiveScreenPercent: currentHasCustomScreen ? rulesModel.apps[settledAppKey].screen : defaultScreenPercent
    readonly property int activeEffectiveKeyboardPercent: currentHasCustomKeyboard ? rulesModel.apps[settledAppKey].keyboard : defaultKeyboardPercent
    readonly property var savedAppList: {
        const list = [];
        const apps = rulesModel.apps || ({});
        for (const k in apps) {
            const entry = apps[k];
            if (!entry) continue;
            const hasScr = typeof entry.screen === "number";
            const hasKbd = typeof entry.keyboard === "number";
            list.push({
                key: k,
                name: entry.name || friendlyName(k),
                hasScreen: hasScr,
                hasKeyboard: hasKbd,
                screen: hasScr ? entry.screen : defaultScreenPercent,
                keyboard: hasKbd ? entry.keyboard : defaultKeyboardPercent,
                isActive: k === settledAppKey
            });
        }
        list.sort((a, b) => {
            if (a.isActive !== b.isActive) return a.isActive ? -1 : 1;
            return String(a.name).localeCompare(String(b.name), "tr");
        });
        return list;
    }
    readonly property var openAppsList: {
        const apps = rulesModel.apps || ({});
        const defScr = defaultScreenPercent;
        const defKbd = defaultKeyboardPercent;
        const seen = ({});
        const orderedKeys = [];
        if (settledAppKey && !_isIgnoredWindow(settledAppKey)) {
            seen[settledAppKey] = true;
            orderedKeys.push(settledAppKey);
        }
        const openList = openAppKeys || [];
        for (let i = 0; i < openList.length; i++) {
            const raw = _cleanId(openList[i]);
            const k = raw ? (_appAliases[raw] || raw) : "";
            if (!k || seen[k] || _isIgnoredWindow(k)) continue;
            seen[k] = true;
            orderedKeys.push(k);
        }
        return orderedKeys.map(function(k, idx) {
            const entry = apps[k];
            const hasScr = !!(entry && typeof entry.screen === "number");
            const hasKbd = !!(entry && typeof entry.keyboard === "number");
            return {
                key: k,
                name: (entry && entry.name) ? entry.name : friendlyName(k),
                hasScreen: hasScr,
                hasKeyboard: hasKbd,
                hasCustom: hasScr || hasKbd,
                screen: hasScr ? entry.screen : defScr,
                keyboard: hasKbd ? entry.keyboard : defKbd,
                isActive: k === settledAppKey,
                isOpen: true,
                order: idx
            };
        });
    }
    readonly property var closedSavedAppsList: {
        const openSet = ({});
        for (let i = 0; i < openAppsList.length; i++) openSet[openAppsList[i].key] = true;
        return savedAppList.filter(a => a && a.key && !openSet[a.key]);
    }
    readonly property var unpinnedRecentApps: {
        const apps = rulesModel.apps || ({});
        return (recentApps || []).filter(r => r && r.key && r.key !== settledAppKey && !apps[r.key]).slice(0, 6);
    }

    function _resolveTarget(channel, appKey, modelObj) {
        const rules = modelObj || rulesModel;
        const appEntry = appKey ? rules.apps[appKey] : null;
        let base;
        if (appEntry && typeof appEntry[channel] === "number") base = appEntry[channel];
        else if (typeof rules.default[channel] === "number") base = rules.default[channel];
        else {
            const b = _backendFor(channel);
            base = (b && b.available) ? _validPercent(channel, b.percent) : (channel === "screen" ? 100 : 0);
        }
        if (lowPowerActive) {
            if (channel === "screen" && lowPowerScreenCap >= 1 && lowPowerScreenCap < 100) {
                return Math.min(base, lowPowerScreenCap);
            }
            if (channel === "keyboard" && lowPowerKillKeyboard) {
                return 0;
            }
        }
        return base;
    }
    function _ensureDefaultSeeded(channel, obj) {
        if (typeof obj.default[channel] === "number") return false;
        const b = _backendFor(channel);
        if (!b || !b.available) return false;
        const clamped = _validPercent(channel, b.percent);
        if (clamped < 0) return false;
        obj.default[channel] = clamped;
        return true;
    }
    function _applyHardwareSilent(channel, value) {
        const b = _backendFor(channel);
        if (!b || !b.available) return;
        const target = _validPercent(channel, value);
        if (target < 0) return;
        if (channel === "screen") {
            _screenPendingVal = target;
            _screenIgnoreUntil = Date.now() + 700;
            _screenLastHw = target;
        } else {
            _kbdPendingVal = target;
            _kbdIgnoreUntil = Date.now() + 500;
            _kbdLastHw = target;
        }
        if (typeof b.setPercentSilent === "function") b.setPercentSilent(target);
        else if (typeof b.setPercent === "function") b.setPercent(target);
    }
    function applyCurrentWindow() {
        if (!enabled) return;
        if (syncScreen && screenBackend && screenBackend.available && _screenSeeded) {
            const targetScreen = _resolveTarget("screen", settledAppKey, rulesModel);
            if (Math.abs(screenBackend.percent - targetScreen) >= 1) {
                _applyHardwareSilent("screen", targetScreen);
            }
        }
        if (syncKeyboard && keyboardBackend && keyboardBackend.available && _kbdSeeded) {
            const targetKbd = _resolveTarget("keyboard", settledAppKey, rulesModel);
            if (keyboardBackend.percent !== targetKbd) {
                _applyHardwareSilent("keyboard", targetKbd);
            }
        }
    }

    function _setChannelValue(channel, appKey, rawValue, applyHwNow) {
        const targetKey = _cleanId(appKey);
        const val = _validPercent(channel, Number(rawValue));
        if (val < 0) return;
        const obj = _cloneRules();
        _ensureDefaultSeeded("screen", obj);
        _ensureDefaultSeeded("keyboard", obj);
        if (!targetKey || _isIgnoredWindow(targetKey)) {
            obj.default[channel] = val;
        } else {
            const prev = obj.apps[targetKey] ? Object.assign({}, obj.apps[targetKey]) : { name: friendlyName(targetKey) };
            prev.name = prev.name || friendlyName(targetKey);
            prev[channel] = val;
            obj.apps[targetKey] = prev;
        }
        _saveRules(obj);
        if (!applyHwNow || !enabled || !_syncEnabled(channel)) return;
        const affectsCurrent = (targetKey === settledAppKey)
            || (!targetKey && (!settledAppKey || !obj.apps[settledAppKey] || typeof obj.apps[settledAppKey][channel] !== "number"));
        if (affectsCurrent) _applyHardwareSilent(channel, val);
    }

    function _setGlobalChannel(channel, rawValue, applyHwNow) {
        const val = _validPercent(channel, Number(rawValue));
        if (val < 0) return;
        const obj = _cloneRules();
        _ensureDefaultSeeded("screen", obj);
        _ensureDefaultSeeded("keyboard", obj);
        obj.default[channel] = val;
        // Clear any stale custom override on the active window so global slider / hardware keys keep effect across focus changes.
        if (settledAppKey && obj.apps[settledAppKey]) {
            const cur = Object.assign({}, obj.apps[settledAppKey]);
            if (typeof cur[channel] === "number") {
                delete cur[channel];
                if (typeof cur.screen !== "number" && typeof cur.keyboard !== "number") delete obj.apps[settledAppKey];
                else obj.apps[settledAppKey] = cur;
            }
        }
        _saveRules(obj);
        if (applyHwNow) _applyHardwareSilent(channel, val);
    }

    function setRuleScreen(appKey, value) { _setChannelValue("screen", appKey, value, true); }
    function setRuleKeyboard(appKey, value) { _setChannelValue("keyboard", appKey, value, true); }
    function userSetScreen(value) {
        if (!enabled || (lowPowerActive && lowPowerScreenCap < 100)) {
            if (screenBackend && screenBackend.available) _applyHardwareSilent("screen", value);
            return;
        }
        _setGlobalChannel("screen", value, true);
    }
    function userSetKeyboard(value) {
        if (!enabled || (lowPowerActive && lowPowerKillKeyboard)) {
            if (keyboardBackend && keyboardBackend.available) _applyHardwareSilent("keyboard", value);
            return;
        }
        _setGlobalChannel("keyboard", value, true);
    }
    function pinApp(appKey, appName) {
        const k = _cleanId(appKey);
        if (!k || _isIgnoredWindow(k)) return;
        const obj = _cloneRules();
        _ensureDefaultSeeded("screen", obj);
        _ensureDefaultSeeded("keyboard", obj);
        if (!obj.apps[k]) {
            obj.apps[k] = {
                name: (appName && String(appName).trim()) ? String(appName).trim() : friendlyName(k),
                screen: typeof obj.default.screen === "number" ? obj.default.screen : 100
            };
            _saveRules(obj);
        }
    }
    function resetAppRule(appKey) {
        const k = _cleanId(appKey);
        if (!k) return;
        const obj = _cloneRules();
        if (!obj.apps[k]) return;
        delete obj.apps[k];
        _saveRules(obj);
        if (k === settledAppKey) applyCurrentWindow();
    }
    function clearAllRules() {
        const obj = _cloneRules();
        obj.apps = {};
        _saveRules(obj);
        applyCurrentWindow();
    }
    function resetAllToHundred() {
        const obj = _cloneRules();
        obj.apps = {};
        obj.default.screen = 100;
        _saveRules(obj);
        _applyHardwareSilent("screen", 100);
        if (enabled && syncKeyboard && keyboardBackend && keyboardBackend.available && _kbdSeeded) {
            const targetKbd = _resolveTarget("keyboard", settledAppKey, obj);
            if (keyboardBackend.percent !== targetKbd) _applyHardwareSilent("keyboard", targetKbd);
        }
    }

    function _recordRecentApp(appKey) {
        if (!appKey) return;
        const list = (recentApps || []).filter(item => item && item.key !== appKey);
        list.unshift({ key: appKey, name: friendlyName(appKey) });
        if (list.length > 10) list.length = 10;
        recentApps = list;
    }
    function _seedChannel(channel) {
        const b = _backendFor(channel);
        if (!b || !b.available) return false;
        const obj = _cloneRules();
        const seededNow = _ensureDefaultSeeded(channel, obj);
        if (seededNow) _saveRules(obj);
        if (channel === "screen") {
            _screenSeeded = true;
            _screenLastHw = _validPercent("screen", b.percent);
        } else {
            _kbdSeeded = true;
            _kbdLastHw = _validPercent("keyboard", b.percent);
        }
        return true;
    }
    function _onHardwareChanged(channel) {
        const b = _backendFor(channel);
        if (!b || !b.available) return;
        const hw = _validPercent(channel, b.percent);
        if (hw < 0) return;
        if (channel === "screen" && !_screenSeeded) { _seedChannel("screen"); applyCurrentWindow(); return; }
        if (channel === "keyboard" && !_kbdSeeded) { _seedChannel("keyboard"); applyCurrentWindow(); return; }

        const nowMs = Date.now();
        const ignoreUntil = channel === "screen" ? _screenIgnoreUntil : _kbdIgnoreUntil;
        const pendingVal = channel === "screen" ? _screenPendingVal : _kbdPendingVal;
        if (nowMs < ignoreUntil) {
            if (pendingVal >= 0 && Math.abs(hw - pendingVal) <= (channel === "screen" ? 1 : 0)) {
                if (channel === "screen") { _screenPendingVal = -1; _screenIgnoreUntil = nowMs + 120; _screenLastHw = hw; }
                else { _kbdPendingVal = -1; _kbdIgnoreUntil = nowMs + 120; _kbdLastHw = hw; }
            }
            return;
        }
        const lastHw = channel === "screen" ? _screenLastHw : _kbdLastHw;
        if (lastHw >= 0 && hw === lastHw) return;
        if (channel === "screen") _screenLastHw = hw;
        else _kbdLastHw = hw;

        if (!enabled || lowPowerActive || !_syncEnabled(channel)) return;
        // Hardware brightness changes update global default rather than silently pinning per-app dimming rules.
        _setGlobalChannel(channel, hw, false);
    }

    property var _focusTimer: Timer {
        id: focusDebounceTimer
        repeat: false
        onTriggered: {
            if (manager.settledAppKey !== manager._pendingAppKey) {
                manager.settledAppKey = manager._pendingAppKey;
                manager.applyCurrentWindow();
            }
        }
    }
    onRawStateChanged: {
        const nextKey = canonicalAppKey(rawState);
        if (nextKey) _recordRecentApp(nextKey);
        _pendingAppKey = nextKey;
        if (nextKey === settledAppKey) {
            focusDebounceTimer.stop();
            return;
        }
        focusDebounceTimer.interval = nextKey === "" ? 160 : 75;
        focusDebounceTimer.restart();
    }
    onEnabledChanged: if (enabled) applyCurrentWindow()
    onSyncScreenChanged: if (enabled && syncScreen) applyCurrentWindow()
    onSyncKeyboardChanged: if (enabled && syncKeyboard) applyCurrentWindow()
    onLowPowerActiveChanged: applyCurrentWindow()
    onLowPowerScreenCapChanged: if (lowPowerActive) applyCurrentWindow()
    onLowPowerKillKeyboardChanged: if (lowPowerActive) applyCurrentWindow()

    property var _screenConn: Connections {
        target: manager.screenBackend
        ignoreUnknownSignals: true
        function onAvailableChanged() {
            if (manager._seedChannel("screen")) manager.applyCurrentWindow();
        }
        function onPercentChanged() {
            manager._onHardwareChanged("screen");
        }
    }
    property var _kbdConn: Connections {
        target: manager.keyboardBackend
        ignoreUnknownSignals: true
        function onAvailableChanged() {
            if (manager._seedChannel("keyboard")) manager.applyCurrentWindow();
        }
        function onPercentChanged() {
            manager._onHardwareChanged("keyboard");
        }
    }
    property var _taskConns: Connections {
        target: manager._taskModelObj
        ignoreUnknownSignals: true
        function onRowsInserted() { manager.refreshOpenWindows(); }
        function onRowsRemoved() { manager.refreshOpenWindows(); }
        function onDataChanged() { manager.refreshOpenWindows(); }
        function onModelReset() { manager.refreshOpenWindows(); }
    }
    Component.onCompleted: {
        const initKey = canonicalAppKey(rawState);
        if (initKey) _recordRecentApp(initKey);
        _pendingAppKey = initKey;
        settledAppKey = initKey;
        _initOpenWindowTracker();
        _seedChannel("screen");
        _seedChannel("keyboard");
        applyCurrentWindow();
    }
}
