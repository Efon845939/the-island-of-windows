import QtQuick

QtObject {
    id: context
    property var rootItem: null
    readonly property var _winCtxObj: (typeof winContextBridge !== "undefined" && winContextBridge && winContextBridge.snapshot) ? winContextBridge.snapshot : null
    readonly property string rawContext: {
        if (_winCtxObj) {
            return JSON.stringify(_winCtxObj);
        }
        if (typeof Plasmoid !== "undefined" && Plasmoid && Plasmoid.configuration && Plasmoid.configuration.windowContext !== undefined) {
            return String(Plasmoid.configuration.windowContext || "");
        }
        if (rootItem && rootItem.windowContext !== undefined) {
            return String(rootItem.windowContext || "");
        }
        return rootItem ? String(rootItem.setting("windowContext", "") || "") : "";
    }
    readonly property var state: parseContext(rawContext)
    readonly property bool fullscreen: state.fullscreen
    readonly property string screenName: state.screenName
    readonly property rect fullscreenRect: Qt.rect(state.x, state.y, state.width, state.height)
    readonly property rect outputRect: fullscreenRect
    readonly property bool outputValid: state.width > 0 && state.height > 0 && state.screenName !== ""
    readonly property bool cursorSupported: state.cursorSupported
    readonly property bool cursorIdle: state.cursorIdle
    readonly property bool meetingWindowActive: state.meetingWindow === true
    readonly property string windowMeetingApp: String(state.meetingApp || "")
    readonly property string windowMeetingTitle: String(state.meetingTitle || "")
    readonly property int windowMeetingPid: state.meetingPid || 0
    readonly property int windowMeetingParticipants: state.meetingParticipants || 0
    readonly property bool windowMeetingScreen: state.meetingScreen === true
    readonly property bool foregroundMedia: !!rootItem && !!rootItem.currentPlayer && rootItem.isPlaying
        && rootItem.setting("contextMediaEnabled", true) && matchesPlayer(rootItem.currentPlayer, state)
    // Paused/stopped/removed media must return normal contents even in a fullscreen browser.
    // Keep explicit study/game modes; background music still uses the normal media pill.
    readonly property bool compactQuiet: profile === "study" || foregroundMedia
        || (profile === "game" && !(rootItem && rootItem.isPlaying))
    function isBrowserWindow(st) {
        const cls = appId(st && st.resourceClass);
        const desk = appId(st && st.desktopEntry);
        const rx = /^(app\.zen_browser\.zen|zen|zen-browser|zen-alpha|zen-twilight|firefox|google-chrome|chrome|chromium|msedge|edge|brave|brave-browser|vivaldi|vivaldi-stable|opera|gx|opera-gx)$/;
        return rx.test(cls) || rx.test(desk);
    }
    readonly property bool meetingActiveNow: !!rootItem && rootItem.setting("contextMeetingEnabled", true)
        && (meetingWindowActive || rootItem.meetingDetected === true)
    readonly property string profile: rootItem && rootItem.setting("contextStudyEnabled", true) && rootItem.setting("contextStudyManual", false) ? "study"
        : ((fullscreen && state.game && !isBrowserWindow(state)) || (rootItem && rootItem.manualGameMode === true)) && rootItem && rootItem.setting("contextGameEnabled", true) ? "game"
        : meetingActiveNow ? "meeting"
        : rootItem && rootItem.isPlaying && rootItem.setting("contextMediaEnabled", true) ? "media" : "normal"

    function appId(value) {
        return typeof value === "string" && /^[A-Za-z0-9_.-]{1,96}$/.test(value)
            ? value.toLowerCase().replace(/\.desktop$/, "") : "";
    }
    function validPid(value) {
        return typeof value === "number" && Number.isInteger(value) && value >= 0 && value <= 2147483647;
    }
    function matchesPlayer(player, active) {
        // MPRIS exposes process/application identity, not a browser tab or window ID.
        // More than one same-app window is ambiguous, even if the PID matches.
        if (!player || active.appWindowCount !== 1) return false;
        const pid = validPid(player.kdePid) && player.kdePid > 0 ? player.kdePid
            : validPid(player.instancePid) ? player.instancePid : 0;
        if (pid > 0 && active.pid > 0) return pid === active.pid;
        const desktop = appId(player.desktopEntry);
        // A browser's desktop entry alone cannot identify the source process.
        const browser = /firefox|floorp|librewolf|waterfox|zen|chrome|chromium|brave|vivaldi|opera|edge|browser|falkon|epiphany/i;
        if (browser.test(desktop + " " + active.desktopEntry + " " + active.resourceClass)) return false;
        return !!desktop && (desktop === appId(active.desktopEntry) || desktop === appId(active.resourceClass));
    }
    function parseContext(raw) {
        const empty = {fullscreen: false, game: false, screenName: "", x: 0, y: 0, width: 0, height: 0,
            pid: 0, resourceClass: "", desktopEntry: "", appWindowCount: 0, cursorSupported: false, cursorIdle: false,
            meetingWindow: false, meetingApp: "", meetingTitle: "", meetingPid: 0, meetingParticipants: 0, meetingScreen: false};
        if (!raw || raw.length > 1024) return empty;
        try {
            const v = JSON.parse(raw);
            if (!v || typeof v !== "object" || Array.isArray(v) || (v.version !== 1 && v.version !== 2 && v.version !== 3 && v.version !== 4)
                || typeof v.fullscreen !== "boolean" || typeof v.game !== "boolean") return empty;
            if (v.version >= 2) {
                if (!validPid(v.pid) || !Number.isInteger(v.appWindowCount) || typeof v.appWindowCount !== "number"
                    || v.appWindowCount < 0 || v.appWindowCount > 2) return empty;
                for (const key of ["resourceClass", "desktopEntry"])
                    if (typeof v[key] !== "string" || (v[key] !== "" && !/^[A-Za-z0-9_.-]{1,96}$/.test(v[key]))) return empty;
                empty.pid = v.pid; empty.resourceClass = v.resourceClass;
                empty.desktopEntry = v.desktopEntry; empty.appWindowCount = v.appWindowCount;
            }
            if (v.version >= 3) {
                if (typeof v.cursorSupported !== "boolean" || typeof v.cursorIdle !== "boolean") return empty;
                empty.cursorSupported = v.cursorSupported;
                empty.cursorIdle = v.cursorSupported && v.cursorIdle;
            }
            if (v.version >= 4) {
                if (typeof v.meetingWindow === "boolean") empty.meetingWindow = v.meetingWindow;
                if (typeof v.meetingApp === "string" && /^[A-Za-zÇĞİÖŞÜçğıöşü0-9 ._-]{0,40}$/.test(v.meetingApp)) empty.meetingApp = v.meetingApp;
                if (typeof v.meetingTitle === "string" && v.meetingTitle.length <= 64 && !/[\r\n\t"\\]/.test(v.meetingTitle)) empty.meetingTitle = v.meetingTitle.trim();
                if (validPid(v.meetingPid)) empty.meetingPid = v.meetingPid;
                if (validPid(v.meetingParticipants) && v.meetingParticipants <= 5000) empty.meetingParticipants = v.meetingParticipants;
                if (typeof v.meetingScreen === "boolean") empty.meetingScreen = v.meetingScreen;
            }
            if (!v.fullscreen && v.version < 3) return empty;
            if (typeof v.screenName !== "string") return empty;
            const hasScreen = v.screenName !== "" && /^[A-Za-z0-9_.-]{1,64}$/.test(v.screenName);
            if (!hasScreen) {
                if (v.fullscreen) return empty;
                return {fullscreen: false, game: false, screenName: "", x: 0, y: 0, width: 0, height: 0,
                    pid: empty.pid, resourceClass: empty.resourceClass, desktopEntry: empty.desktopEntry, appWindowCount: empty.appWindowCount,
                    cursorSupported: empty.cursorSupported, cursorIdle: empty.cursorIdle,
                    meetingWindow: empty.meetingWindow, meetingApp: empty.meetingApp, meetingTitle: empty.meetingTitle, meetingPid: empty.meetingPid,
                    meetingParticipants: empty.meetingParticipants, meetingScreen: empty.meetingScreen};
            }
            for (const key of ["x", "y", "width", "height"])
                if (typeof v[key] !== "number" || !Number.isFinite(v[key]) || !Number.isInteger(v[key]) || Math.abs(v[key]) > 65536) return empty;
            if (v.width < 1 || v.height < 1) return empty;
            return {fullscreen: v.fullscreen, game: v.fullscreen && v.game, screenName: v.screenName, x: v.x, y: v.y, width: v.width, height: v.height,
                pid: empty.pid, resourceClass: empty.resourceClass, desktopEntry: empty.desktopEntry, appWindowCount: empty.appWindowCount,
                cursorSupported: empty.cursorSupported, cursorIdle: empty.cursorIdle,
                meetingWindow: empty.meetingWindow, meetingApp: empty.meetingApp, meetingTitle: empty.meetingTitle, meetingPid: empty.meetingPid,
                meetingParticipants: empty.meetingParticipants, meetingScreen: empty.meetingScreen};
        } catch (e) { return empty; }
    }
}
