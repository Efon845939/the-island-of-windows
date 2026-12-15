import QtCore
import QtQuick
import QtQuick.Layouts
import org.kde.plasma.plasmoid
import org.kde.plasma.core as PlasmaCore
import org.kde.plasma.private.mpris as Mpris
import org.kde.notificationmanager as NotificationManager
import org.kde.kirigami as Kirigami
import "native" as Native
import "NotificationActivation.js" as NotificationActivation
import "MediaStatus.js" as MediaStatus
import "AiStatus.js" as AiStatus
import "LinkText.js" as LinkText
import "LowPowerSteps.js" as LowPower
import "ControlCenterCatalog.js" as CCCatalog
import "I18n.js" as I18n

PlasmoidItem {
    id: root
    readonly property int uiLanguage: (typeof Plasmoid !== "undefined" && Plasmoid && Plasmoid.configuration && Plasmoid.configuration.uiLanguage !== undefined)
        ? Number(Plasmoid.configuration.uiLanguage)
        : 1
    readonly property bool weatherAutoLocation: Boolean(setting("weatherAutoLocation", true))
    readonly property string weatherCustomCity: String(setting("weatherCustomCity", "") || "").trim()
    onUiLanguageChanged: {
        Qt.callLater(updateClock);
        Qt.callLater(rebuildWeatherFromRaw);
    }
    onWeatherAutoLocationChanged: {
        weatherGeoCache = ({ mode: "", lat: 0, lon: 0, city: "", ts: 0 });
        weatherConfigDebounce.restart();
    }
    onWeatherCustomCityChanged: {
        weatherGeoCache = ({ mode: "", lat: 0, lon: 0, city: "", ts: 0 });
        weatherConfigDebounce.restart();
    }
    signal openSettingsRequested()
    ContextState { id: contextBackend; rootItem: root }
    readonly property var contextState: contextBackend
    readonly property var context: contextBackend
    readonly property string windowContext: (typeof Plasmoid !== "undefined" && Plasmoid && Plasmoid.configuration && Plasmoid.configuration.windowContext !== undefined)
        ? String(Plasmoid.configuration.windowContext || "")
        : String(setting("windowContext", "") || "")
    property var meetingState: ({})
    property string meetingFaceMode: "meeting"
    property string meetingLatchedApp: ""
    property string meetingLatchedTitle: ""
    property string _meetingLatchedPlatform: ""
    property string _lastStatePlatform: ""
    property string _persistedBrandSig: ""
    property double meetingFallbackStartMs: 0
    property double _meetingRetainedStartMs: 0
    property string _meetingRetainedKey: ""
    property var _meetingStartsByPlat: ({})
    function _recordMeetingStart(platKey, startMs) {
        const s = Number(startMs || 0);
        if (!(s > 0)) return;
        const k = String(platKey || "").trim().toLowerCase() || "_default";
        const prev = _meetingStartsByPlat || ({});
        const next = Object.assign({}, prev);
        const nowMs = Date.now();
        for (const pk in next) {
            if (!next[pk] || (nowMs - Number(next[pk].atMs || 0)) > 900000) delete next[pk];
        }
        next[k] = { startMs: s, atMs: nowMs };
        _meetingStartsByPlat = next;
    }
    function _retainedStartFor(platKey) {
        const map = _meetingStartsByPlat || ({});
        const k = String(platKey || "").trim().toLowerCase();
        const nowMs = Date.now();
        if (k && map[k] && (nowMs - Number(map[k].atMs || 0)) <= 900000 && Number(map[k].startMs || 0) > 0) {
            return Number(map[k].startMs);
        }
        if (root._meetingRetainedStartMs > 0 && (root._meetingRetainedKey === "" || k === "" || root._meetingRetainedKey === k)) {
            return root._meetingRetainedStartMs;
        }
        return 0;
    }
    property var _meetingStartGraceTimer: Timer {
        id: meetingStartGraceTimer
        interval: 20000; repeat: false
        onTriggered: {
            if (!root.meetingDetected) {
                root._meetingRetainedStartMs = 0;
                root._meetingRetainedKey = "";
            }
        }
    }
    readonly property bool meetingDetected: !!(meetingState && meetingState.active === true) || !!(contextBackend && contextBackend.meetingWindowActive === true)
    readonly property string _windowBrandedMeetingApp: contextBackend ? String(contextBackend.windowMeetingApp || "") : ""
    readonly property string _windowMeetingTitle: contextBackend ? String(contextBackend.windowMeetingTitle || "") : ""
    readonly property string _stateBrandedMeetingApp: meetingState && meetingState.active === true ? String(meetingState.app || "") : ""
    readonly property string _stateMeetingTitle: meetingState && meetingState.active === true ? String(meetingState.title || "") : ""
    function _brandPlatformFor(appName) {
        const s = String(appName || "").toLowerCase();
        if (!s) return "";
        if (s.indexOf("zoom") >= 0) return "zoom";
        if (s.indexOf("meet") >= 0 && s.indexOf("jitsi") < 0) return "meet";
        if (s.indexOf("teams") >= 0) return "teams";
        if (s.indexOf("webex") >= 0) return "webex";
        if (s.indexOf("jitsi") >= 0) return "jitsi";
        if (s.indexOf("bigbluebutton") >= 0) return "bbb";
        if (s.indexOf("slack") >= 0) return "slack";
        if (s.indexOf("discord") >= 0 || s.indexOf("vesktop") >= 0) return "discord";
        if (s.indexOf("whatsapp") >= 0 || s.indexOf("telegram") >= 0 || s.indexOf("skype") >= 0 || s.indexOf("signal") >= 0) return "call";
        return "";
    }
    function _platformDisplayName(platKey) {
        const p = String(platKey || "").toLowerCase();
        if (p === "zoom") return "Zoom";
        if (p === "meet") return "Google Meet";
        if (p === "teams") return "Microsoft Teams";
        if (p === "webex") return "Webex";
        if (p === "jitsi") return "Jitsi Meet";
        if (p === "bbb") return "BigBlueButton";
        if (p === "slack") return "Slack";
        if (p === "discord") return "Discord";
        return "";
    }
    function _windowBrandAllowed(candidateApp, isActiveWindow) {
        if (!candidateApp) return false;
        const stActive = !!(meetingState && meetingState.active === true);
        const stPlat = String((stActive && meetingState.platform) || "").toLowerCase();
        const wPlat = _brandPlatformFor(candidateApp);
        // Messaging/call windows (e.g. idle WhatsApp Web / Discord) must NEVER brand any session
        // unless audio/mic/camera telemetry itself confirmed an active call on that exact platform.
        if (wPlat === "call" || wPlat === "discord") {
            return stActive && stPlat === wPlat;
        }
        if (!stActive || stPlat === "") return true;
        if (wPlat === "") return true;
        if (stPlat !== "browser" && stPlat !== "call" && stPlat !== "discord" && wPlat !== stPlat) return false;
        return true;
    }
    function syncMeetingBrand() {
        if (!meetingDetected) return;
        const winActive = !!(contextBackend && contextBackend.meetingWindowActive === true);
        const rawW = contextBackend ? String(contextBackend.windowMeetingApp || "") : "";
        const w = _windowBrandAllowed(rawW, winActive) ? rawW : "";
        const rawS = (meetingState && meetingState.active === true) ? String(meetingState.app || "") : "";
        const s = _windowBrandAllowed(rawS, true) ? rawS : "";
        const isGeneric = x => !x || x === "Toplantı" || x === "Canlı Ders";
        if (meetingLatchedApp && !_windowBrandAllowed(meetingLatchedApp, true)) meetingLatchedApp = "";
        if (!isGeneric(w) && meetingLatchedApp !== w) meetingLatchedApp = w;
        else if (!isGeneric(s) && isGeneric(meetingLatchedApp)) meetingLatchedApp = s;

        const rawWt = contextBackend ? String(contextBackend.windowMeetingTitle || "") : "";
        const wt = (winActive || _windowBrandAllowed(rawW, winActive)) ? rawWt : "";
        const st = (meetingState && meetingState.active === true) ? String(meetingState.title || "") : "";
        if (wt !== "" && meetingLatchedTitle !== wt) meetingLatchedTitle = wt;
        else if (st !== "" && meetingLatchedTitle === "") meetingLatchedTitle = st;

        const bestApp = !isGeneric(meetingLatchedApp) ? meetingLatchedApp : (!isGeneric(w) ? w : (!isGeneric(s) ? s : ""));
        const bestTitle = meetingLatchedTitle || wt || st || "";
        if (!bestApp && !bestTitle) return;
        const sig = bestApp + "|" + bestTitle;
        if (sig === _persistedBrandSig) return;
        _persistedBrandSig = sig;
        if (typeof meetingBrandTools !== "undefined" && !meetingBrandTools.busy) {
            meetingBrandTools.act("meeting", "brand", JSON.stringify({
                app: bestApp,
                platform: meetingPlatform,
                title: bestTitle
            }));
        }
    }
    on_WindowBrandedMeetingAppChanged: syncMeetingBrand()
    on_WindowMeetingTitleChanged: syncMeetingBrand()
    on_StateBrandedMeetingAppChanged: syncMeetingBrand()
    on_StateMeetingTitleChanged: syncMeetingBrand()
    onMeetingDetectedChanged: {
        if (meetingDetected) {
            meetingStartGraceTimer.stop();
            const curKey = String((meetingState && meetingState.platform) || meetingPlatform || "");
            const retained = _retainedStartFor(curKey);
            const stPlat = String((meetingState && meetingState.platform) || "");
            const stateMatches = (stPlat === "" || curKey === "" || stPlat === curKey);
            const explicitStart = (stateMatches && meetingState && Number(meetingState.startedAtMs) > 0) ? Number(meetingState.startedAtMs) : 0;
            if (retained > 0) {
                meetingFallbackStartMs = explicitStart > 0 ? explicitStart : retained;
                root._meetingRetainedStartMs = meetingFallbackStartMs;
                if (curKey !== "") root._meetingRetainedKey = curKey;
            } else {
                meetingFallbackStartMs = explicitStart > 0 ? explicitStart : Date.now();
                root._meetingRetainedStartMs = meetingFallbackStartMs;
                root._meetingRetainedKey = curKey;
                if (curKey !== "") _recordMeetingStart(curKey, meetingFallbackStartMs);
            }
            syncMeetingBrand();
            if (typeof buzzStopDelayTimer !== "undefined") buzzStopDelayTimer.stop();
            if (typeof evaluateBuzzAutomation === "function") evaluateBuzzAutomation();
            if (typeof evaluateMeetingRecordAutomation === "function") evaluateMeetingRecordAutomation();
        } else {
            if (root._meetingRetainedStartMs > 0) {
                if (root._meetingRetainedKey === "" && _meetingLatchedPlatform !== "") root._meetingRetainedKey = _meetingLatchedPlatform;
                meetingStartGraceTimer.restart();
            }
            meetingFaceMode = "meeting";
            meetingLatchedApp = "";
            meetingLatchedTitle = "";
            _meetingLatchedPlatform = "";
            _lastStatePlatform = "";
            _persistedBrandSig = "";
            meetingFallbackStartMs = 0;
            _buzzOomRetries = 0;
            if (typeof buzzStartDelayTimer !== "undefined") buzzStartDelayTimer.stop();
            if (typeof evaluateBuzzAutomation === "function") evaluateBuzzAutomation();
            if (typeof evaluateMeetingRecordAutomation === "function") evaluateMeetingRecordAutomation();
        }
    }
    onMeetingPlatformChanged: {
        const cur = String(meetingPlatform || "");
        const prev = String(_meetingLatchedPlatform || "");
        const isGenericPlat = p => !p || p === "browser" || p === "call";
        let changedBrand = false;
        if (!isGenericPlat(cur) && !isGenericPlat(prev) && cur !== prev) {
            meetingLatchedApp = "";
            meetingLatchedTitle = "";
            _persistedBrandSig = "";
            changedBrand = true;
        }
        if (meetingDetected && cur !== "") {
            const retained = _retainedStartFor(cur);
            if (retained > 0) {
                meetingFallbackStartMs = retained;
                root._meetingRetainedStartMs = retained;
                root._meetingRetainedKey = cur;
            } else if (!(meetingFallbackStartMs > 0)) {
                meetingFallbackStartMs = Date.now();
                root._meetingRetainedStartMs = meetingFallbackStartMs;
                root._meetingRetainedKey = cur;
            }
            if (typeof meetingTools !== "undefined" && !meetingTools.busy) meetingTools.refresh("meeting");
        }
        if (!isGenericPlat(cur)) _meetingLatchedPlatform = cur;
        if (changedBrand) syncMeetingBrand();
        if (typeof evaluateBuzzAutomation === "function") evaluateBuzzAutomation();
        if (typeof evaluateMeetingRecordAutomation === "function") evaluateMeetingRecordAutomation();
    }
    readonly property bool meetingQuietRequested: root.setting("contextMeetingEnabled", true) && root.contextOverride !== true && !gameContextActive && contextBackend.profile !== "study" && meetingDetected && meetingFaceMode === "study"
    readonly property bool meetingContextActive: root.setting("contextMeetingEnabled", true) && root.contextOverride !== true && !gameContextActive && contextBackend.profile !== "study" && meetingDetected && meetingFaceMode === "meeting"
    readonly property bool meetingCardActive: root.setting("contextMeetingEnabled", true) && contextBackend.profile !== "study" && meetingDetected
    readonly property string meetingAppName: {
        if (!meetingDetected) return "";
        const winActive = !!(contextBackend && contextBackend.meetingWindowActive === true);
        const winApp = _windowBrandAllowed(_windowBrandedMeetingApp, winActive) ? _windowBrandedMeetingApp : "";
        const stApp = _windowBrandAllowed(_stateBrandedMeetingApp, true) ? _stateBrandedMeetingApp : "";
        const latched = _windowBrandAllowed(meetingLatchedApp, true) ? meetingLatchedApp : "";
        const isGeneric = s => !s || s === "Toplantı" || s === "Canlı Ders";
        if (!isGeneric(winApp)) return winApp;
        if (!isGeneric(stApp)) return stApp;
        if (!isGeneric(latched)) return latched;
        const platFallback = _platformDisplayName(meetingState && meetingState.active === true ? meetingState.platform : "");
        if (platFallback) return platFallback;
        const chosen = winApp || stApp || "Toplantı";
        return chosen === "Canlı Ders" ? "Toplantı" : chosen;
    }
    readonly property string meetingPlatform: {
        if (!meetingDetected) return "";
        const stPlat = String((meetingState && meetingState.active === true && meetingState.platform) || "");
        if (stPlat && stPlat !== "browser" && stPlat !== "call") return stPlat;
        const app = meetingAppName.toLowerCase();
        if (app.indexOf("zoom") >= 0) return "zoom";
        if (app.indexOf("meet") >= 0 && app.indexOf("jitsi") < 0) return "meet";
        if (app.indexOf("teams") >= 0) return "teams";
        if (app.indexOf("webex") >= 0) return "webex";
        if (app.indexOf("discord") >= 0) return "discord";
        if (app.indexOf("slack") >= 0) return "slack";
        if (app.indexOf("whatsapp") >= 0 || app.indexOf("telegram") >= 0 || app.indexOf("skype") >= 0 || app.indexOf("signal") >= 0) return "call";
        return stPlat || (contextBackend && contextBackend.meetingWindowActive === true ? "browser" : "");
    }
    readonly property string meetingClientApp: String(
        (meetingState && meetingState.active === true && meetingState.clientApp)
        || (contextBackend && contextBackend.state && (contextBackend.state.desktopEntry || contextBackend.state.resourceClass))
        || ""
    )
    readonly property string meetingDetailText: _windowMeetingTitle || meetingLatchedTitle || _stateMeetingTitle || String((meetingState && meetingState.active === true && meetingState.detail) || "")
    readonly property string meetingLiveDetail: String((meetingState && meetingState.active === true && (meetingState.detail || meetingState.title)) || "")
    readonly property string meetingLogoDetail: String((meetingDetailText || "") + " " + (meetingLiveDetail || "")).trim()
    readonly property string meetingNoteDisplayName: meetingDetailText || meetingAppName || "Toplantı"
    readonly property string meetingPillTitleText: {
        const app = meetingAppName || "Toplantı";
        if (meetingPlatform === "discord" || meetingPlatform === "call") return app || (meetingPlatform === "discord" ? "Discord" : "Arama");
        const det = meetingDetailText;
        if (!det) return app;
        const dl = det.toLowerCase();
        const al = app.toLowerCase();
        if (dl === al || dl.indexOf(al) >= 0) return det;
        return det + " - " + app;
    }
    readonly property color meetingBrandColor: {
        const s = (meetingPlatform + " " + meetingAppName).toLowerCase();
        if (s.indexOf("zoom") >= 0) return "#30d158";
        if (s.indexOf("discord") >= 0 || s.indexOf("vesktop") >= 0) return "#58a6ff";
        if (s.indexOf("meet") >= 0 && s.indexOf("jitsi") < 0) return "#ff9f0a";
        if (s.indexOf("teams") >= 0) return "#7b83eb";
        if (s.indexOf("webex") >= 0) return "#32ade6";
        if (s.indexOf("slack") >= 0) return "#e06c9f";
        return "#30d158";
    }
    readonly property bool meetingCameraActive: !!(meetingState && meetingState.camera === true) || cameraActive
    readonly property bool meetingCameraAvailable: !(meetingState && meetingState.cameraPresent === false) || meetingCameraActive
    readonly property bool meetingMicActive: !!(meetingState && meetingState.active === true && meetingState.micActive === true) && !(audio && audio.micMuted === true)
    readonly property bool meetingScreenShareActive: !!(meetingState && meetingState.screenShare === true) || !!(contextBackend && contextBackend.windowMeetingScreen === true)
    readonly property string meetingScreenShareTarget: String((meetingState && meetingState.screenShareTarget) || "")
    readonly property int meetingScreenShareNodeId: Number((meetingState && meetingState.screenShareNodeId) || 0)
    readonly property int meetingScreenShareSerial: Number((meetingState && meetingState.screenShareSerial) || 0)
    readonly property string meetingScreenShareConsumer: String((meetingState && meetingState.screenShareConsumer) || "")
    readonly property int meetingParticipantCount: Math.max(
        Number((meetingState && meetingState.active === true && meetingState.participants) || 0),
        Number((contextBackend && contextBackend.windowMeetingParticipants) || 0)
    )
    readonly property var meetingParticipantsList: {
        const list = (meetingState && meetingState.active === true) ? meetingState.participantsList : null;
        if (!list || typeof list.length !== "number" || list.length <= 0) return [];
        const out = [];
        for (let i = 0; i < list.length; i++) out.push(list[i]);
        return out;
    }
    readonly property bool meetingDiscordActive: meetingDetected && (meetingPlatform === "discord" || !!(meetingState && meetingState.discordActive === true)) && meetingParticipantsList.length > 0
    readonly property bool meetingRosterActive: meetingDetected && (meetingPlatform === "discord" || meetingPlatform === "call" || !!(meetingState && meetingState.discordActive === true)) && meetingParticipantsList.length > 0
    readonly property string meetingAppsText: {
        const arr = (meetingState && meetingState.active === true && meetingState.apps && typeof meetingState.apps.length === "number") ? meetingState.apps : [];
        const names = [];
        for (let i = 0; i < arr.length; i++) {
            const n = String(arr[i] || "").trim();
            if (n && names.indexOf(n) < 0) names.push(n);
        }
        if (names.length > 1) return names.join(" + ");
        return meetingPillTitleText;
    }
    readonly property bool meetingShowDiscordRoster: meetingContextActive && meetingDiscordActive
    readonly property bool meetingShowRoster: meetingContextActive && meetingRosterActive
    readonly property bool meetingDiscordInGame: root.setting("contextMeetingEnabled", true) && root.contextOverride !== true && gameContextActive && meetingDiscordActive
    readonly property bool meetingRosterInGame: root.setting("contextMeetingEnabled", true) && root.contextOverride !== true && gameContextActive && meetingRosterActive
    readonly property bool meetingInGameActive: root.setting("contextMeetingEnabled", true) && root.contextOverride !== true && gameContextActive && meetingDetected
    readonly property bool meetingCallOnlyPill: meetingDetected && (meetingPlatform === "discord" || meetingPlatform === "call") && (!meetingAppsText || meetingAppsText.indexOf(" + ") < 0)
    property bool pillControlHovered: false
    property bool pillControlGuardActive: false
    property double pillControlGuardUntilMs: 0
    property var _pillControlGuardTimer: Timer {
        id: pillControlGuardTimer
        interval: 380
        repeat: false
        onTriggered: {
            if (!root.pillControlHovered) root.pillControlGuardActive = false;
        }
    }
    function markPillControlActivity() {
        pillControlGuardUntilMs = Date.now() + 650;
        pillControlGuardActive = true;
        pillControlGuardTimer.interval = 650;
        pillControlGuardTimer.restart();
        if (typeof islandWindow !== "undefined" && typeof islandWindow.cancelHoverOpen === "function") islandWindow.cancelHoverOpen();
    }
    onPillControlHoveredChanged: {
        if (pillControlHovered) markPillControlActivity();
        else {
            pillControlGuardUntilMs = Date.now() + 380;
            pillControlGuardActive = true;
            pillControlGuardTimer.interval = 380;
            pillControlGuardTimer.restart();
        }
    }
    property string meetingCameraNotice: ""
    property var _meetingCameraNoticeTimer: Timer { id: meetingCameraNoticeTimer; interval: 2800; repeat: false; onTriggered: root.meetingCameraNotice = "" }
    function toggleMeetingCamera() {
        markPillControlActivity();
        if (!meetingCameraAvailable) {
            const msg = "Bağlı kamera bulunamadı.";
            root.meetingCameraNotice = msg;
            meetingCameraNoticeTimer.restart();
            if (typeof showIndicator === "function") showIndicator("camera-off", msg, -1, 100);
            return;
        }
        if (typeof cameraToggleTools !== "undefined" && !cameraToggleTools.busy) cameraToggleTools.act("meeting", "toggle_camera", "");
    }
    function togglePillMic() {
        markPillControlActivity();
        if (typeof audio !== "undefined" && audio && typeof audio.toggleMicMute === "function") {
            const nextMuted = !(audio.micMuted === true);
            audio.toggleMicMute();
            if (audio.micAvailable === true && typeof showIndicator === "function") {
                showIndicator(
                    nextMuted ? "microphone-sensitivity-muted" : "audio-input-microphone",
                    nextMuted ? I18n.t(root, "call.mic_off") : I18n.t(root, "call.mic_on"),
                    -1,
                    100
                );
            }
        }
    }
    function toggleScreenPreview() { markPillControlActivity(); if (typeof screenSharePreview !== "undefined") screenSharePreview.toggle(); }
    function openScreenPreview() { markPillControlActivity(); if (typeof screenSharePreview !== "undefined") screenSharePreview.show(); }
    onMeetingStateChanged: {
        const stActive = !!(meetingState && meetingState.active === true);
        const rawPlat = stActive ? String(meetingState.platform || "") : "";
        if (stActive && rawPlat !== "" && _lastStatePlatform !== "" && _lastStatePlatform !== rawPlat) {
            meetingLatchedApp = "";
            meetingLatchedTitle = "";
            _persistedBrandSig = "";
        } else if (!stActive && meetingDetected && (_lastStatePlatform === "call" || _lastStatePlatform === "discord")) {
            meetingLatchedApp = "";
            meetingLatchedTitle = "";
            _persistedBrandSig = "";
        }
        if (stActive && rawPlat !== "") _lastStatePlatform = rawPlat;
        else if (!stActive) _lastStatePlatform = "";

        const explicitStart = (meetingState && Number(meetingState.startedAtMs) > 0) ? Number(meetingState.startedAtMs) : 0;
        const stPlat = String((meetingState && meetingState.platform) || meetingPlatform || "");
        if (meetingDetected && explicitStart > 0) {
            _recordMeetingStart(stPlat, explicitStart);
            if (meetingPlatform === "" || stPlat === "" || stPlat === meetingPlatform) {
                _meetingRetainedStartMs = explicitStart;
                if (stPlat !== "") _meetingRetainedKey = stPlat;
                if (meetingFallbackStartMs !== explicitStart) meetingFallbackStartMs = explicitStart;
            }
        }
        if (meetingDetected) syncMeetingBrand();
    }
    readonly property double meetingSessionStartMs: {
        if (!meetingDetected) return 0;
        const stPlat = String((meetingState && meetingState.platform) || "");
        const curPlat = String(meetingPlatform || "");
        const stateMatchesPlat = (stPlat === "" || curPlat === "" || stPlat === curPlat);
        const explicitStart = (stateMatchesPlat && meetingState && Number(meetingState.startedAtMs) > 0) ? Number(meetingState.startedAtMs) : 0;
        return explicitStart > 0 ? explicitStart : meetingFallbackStartMs;
    }
    property int meetingSessionTick: 0
    readonly property string meetingElapsedText: {
        void meetingSessionTick;
        if (!(meetingSessionStartMs > 0)) return "00:00";
        const total = Math.max(0, Math.floor((Date.now() - meetingSessionStartMs) / 1000));
        const hrs = Math.floor(total / 3600);
        const mins = Math.floor((total % 3600) / 60);
        const secs = total % 60;
        const pad = n => (n < 10 ? "0" : "") + n;
        return hrs > 0 ? (hrs + ":" + pad(mins) + ":" + pad(secs)) : (pad(mins) + ":" + pad(secs));
    }
    readonly property var buzzState: (meetingState && meetingState.buzz) ? meetingState.buzz : ({})
    readonly property bool buzzAvailable: !buzzState || buzzState.available !== false
    readonly property bool buzzActive: !!(buzzState && buzzState.active === true)
    readonly property bool buzzStopping: !!(buzzState && buzzState.stopping === true)
    readonly property string buzzStatus: String((buzzState && buzzState.status) || "idle")
    readonly property int buzzLineCount: Number((buzzState && buzzState.lineCount) || 0)
    readonly property string buzzLastLine: String((buzzState && buzzState.lastLine) || "")
    readonly property string buzzTranscript: String((buzzState && buzzState.transcript) || "")
    readonly property string buzzLastSavedPath: String((buzzState && buzzState.savedPath) || "")
    property bool buzzSummaryDismissed: false
    // Auto-compact on YouTube/media window is disabled (3-finger touchpad swipe controls compact/hidden states).
    // contextOverride: three-finger left/right on the closed pill switches between the context pill (game / study)
    // and the normal pill; it resets when the context changes.
    property bool contextOverride: false
    property bool manualQuietOverride: false
    property bool manualGameMode: false
    property bool gameContextHoldWhileOpen: false
    Timer {
        id: gameHoldReleaseTimer
        interval: 750
        repeat: false
        onTriggered: root.gameContextHoldWhileOpen = false
    }
    readonly property bool gameContextActive: root.setting("contextGameEnabled", true) && root.contextOverride !== true && (contextBackend.profile === "game" || root.manualGameMode === true || gameContextHoldWhileOpen)
    function toggleGameMode() {
        const currentlyOn = root.gameContextActive === true || root.manualGameMode === true;
        if (currentlyOn) {
            root.manualGameMode = false;
            root.gameContextHoldWhileOpen = false;
            if (typeof contextBackend !== "undefined" && contextBackend && contextBackend.profile === "game") {
                root.contextOverride = true;
            }
        } else {
            root.contextOverride = false;
            root.manualGameMode = true;
        }
    }
    readonly property bool compactQuiet: root.contextOverride !== true && (contextBackend.profile === "study" || (root.setting("contextGameEnabled", true) && (contextBackend.profile === "game" || root.gameContextActive === true) && (!root.isPlaying || root.gamePureMode === true)) || root.meetingQuietRequested === true || (root.manualQuietOverride === true && root.setting("contextStudyEnabled", true) && root.meetingDetected !== true))
    property bool gameCompactMediaMode: false
    property bool gamePureMode: false
    property bool gameHudHidden: false
    readonly property bool gameHudSplitActive: gameContextActive && root.setting("showGameHud", true)
    readonly property int defaultOpenTab: gameContextActive ? 10 : -1
    property var gameTelemetry: ({})
    property double gameSessionStartMs: 0
    property int gameSessionTick: 0
    readonly property string gamePowerProfile: String((gameTelemetry && gameTelemetry.platformProfile) || compactPowerProfile || "")
    readonly property bool gameMetricsReady: !!(gameTelemetry && Number(gameTelemetry.cpuPercent) >= 0)
    readonly property real gameFps: gameTelemetry && Number(gameTelemetry.fps) >= 0 ? Number(gameTelemetry.fps) : -1
    readonly property real gameFrameTimeMs: gameTelemetry && Number(gameTelemetry.fps) > 0 && Number(gameTelemetry.frameTimeMs) > 0 ? Number(gameTelemetry.frameTimeMs) : 0
    readonly property real gameLow1Fps: gameTelemetry && Number(gameTelemetry.low1Fps) >= 0 ? Number(gameTelemetry.low1Fps) : -1
    readonly property int gamePingMs: gameTelemetry && gameTelemetry.pingMs !== undefined && Number(gameTelemetry.pingMs) >= 0 ? Math.round(Number(gameTelemetry.pingMs)) : -1
    readonly property string gameServerTarget: String((gameTelemetry && gameTelemetry.pingTarget) || "")
    readonly property string gameServerLabel: String((gameTelemetry && gameTelemetry.gameServer) || "")
    readonly property string gamePillCpuText: gameMetricsReady
        ? ("CPU " + Math.round(Number(gameTelemetry.cpuPercent)) + "%" + (Number(gameTelemetry.cpuTemp) > 0 ? " " + Math.round(Number(gameTelemetry.cpuTemp)) + "°" : ""))
        : ""
    readonly property string gamePillGpuText: gameMetricsReady && (Number(gameTelemetry.gpuPercent) >= 0 || Number(gameTelemetry.gpuTemp) > 0)
        ? ("GPU " + (Number(gameTelemetry.gpuPercent) >= 0 ? Math.round(Number(gameTelemetry.gpuPercent)) + "%" : "") + (Number(gameTelemetry.gpuTemp) > 0 ? (Number(gameTelemetry.gpuPercent) >= 0 ? " " : "") + Math.round(Number(gameTelemetry.gpuTemp)) + "°" : ""))
        : ""
    readonly property string activeGameKey: {
        const st = contextBackend.state || {};
        const desk = contextBackend.appId(st.desktopEntry);
        const cls = contextBackend.appId(st.resourceClass);
        return desk || cls || "manual";
    }
    readonly property string activeGameHudLayout: {
        const raw = String(setting("gameHudLayouts", "{}") || "{}");
        let parsed = {};
        try {
            const obj = JSON.parse(raw);
            if (obj && typeof obj === "object" && !Array.isArray(obj)) parsed = obj;
        } catch (e) {}
        const chosen = parsed[activeGameKey];
        if (chosen === "split" || chosen === "swap" || chosen === "right" || chosen === "left") return chosen;
        return "split";
    }
    function setGameHudLayout(mode) {
        if (mode !== "split" && mode !== "swap" && mode !== "right" && mode !== "left") return;
        const raw = String(setting("gameHudLayouts", "{}") || "{}");
        let parsed = {};
        try {
            const obj = JSON.parse(raw);
            if (obj && typeof obj === "object" && !Array.isArray(obj)) parsed = obj;
        } catch (e) {}
        parsed[activeGameKey] = mode;
        setSetting("gameHudLayouts", JSON.stringify(parsed));
    }
    readonly property string activeGameTitle: {
        const st = contextBackend.state || {};
        const cls = String(st.resourceClass || "").trim();
        const desk = String(st.desktopEntry || "").trim();
        const known = ({
            "steam_app_252950": "Rocket League",
            "steam_app_730": "Counter-Strike 2",
            "steam_app_570": "Dota 2",
            "steam_app_1091500": "Cyberpunk 2077",
            "steam_app_1245620": "Elden Ring",
            "org.vinegarhq.sober": "Sober (Roblox)",
            "sober": "Sober (Roblox)"
        });
        const lowCls = cls.toLowerCase(), lowDesk = desk.toLowerCase();
        if (known[lowCls]) return known[lowCls];
        if (known[lowDesk]) return known[lowDesk];
        if (/^steam_app_\d+$/i.test(lowCls)) return I18n.t(root, "game.steam");
        let raw = cls || desk;
        raw = raw.replace(/^net\.lutris\./i, "").replace(/\.desktop$/i, "").replace(/\.exe$/i, "");
        raw = raw.replace(/([a-z])([A-Z])/g, "$1 $2").replace(/[_-]+/g, " ").trim();
        if (!raw || raw.toLowerCase() === "wine" || raw.toLowerCase() === "gamescope") return I18n.t(root, "game.title");
        return raw.charAt(0).toUpperCase() + raw.slice(1);
    }
    readonly property string gameElapsedText: {
        void gameSessionTick;
        if (!(gameSessionStartMs > 0)) return "";
        const total = Math.max(0, Math.floor((Date.now() - gameSessionStartMs) / 1000));
        const hrs = Math.floor(total / 3600);
        const mins = Math.floor((total % 3600) / 60);
        const secs = total % 60;
        const pad = n => (n < 10 ? "0" : "") + n;
        return hrs > 0 ? (hrs + ":" + pad(mins) + ":" + pad(secs)) : (pad(mins) + ":" + pad(secs));
    }
    Timer {
        id: gameTelemetryClearTimer
        interval: 1500
        repeat: false
        onTriggered: {
            if (!root.gameContextActive && root.activeTab !== 10) {
                root.gameTelemetry = ({});
                root.gameSessionStartMs = 0;
            }
        }
    }
    onGameContextActiveChanged: {
        if (gameContextActive) {
            gameTelemetryClearTimer.stop();
            if (!(gameSessionStartMs > 0)) gameSessionStartMs = Date.now();
            refreshGameTelemetry();
        } else {
            gameHudHidden = false;
            gameTelemetryClearTimer.restart();
        }
    }
    function refreshGameTelemetry() {
        if (gameTelemetryTools.busy) return;
        const st = contextBackend.state || {};
        gameTelemetryTools.query("gametelemetry", JSON.stringify({
            pid: st.pid ? Number(st.pid) : 0,
            resourceClass: String(st.resourceClass || ""),
            desktopEntry: String(st.desktopEntry || ""),
            game: st.game === true
        }));
    }
    Native.LinuxTools {
        id: gameTelemetryTools
        helper: Qt.resolvedUrl("../code/linux_tools.py")
        onChanged: {
            if (busy || error || !data || data.kind !== "gametelemetry") return;
            root.gameTelemetry = data;
        }
    }
    Timer {
        interval: 350
        repeat: true
        triggeredOnStart: true
        running: root.gameContextActive || (root.islandVisible && root.activeTab === 10)
        onTriggered: root.refreshGameTelemetry()
    }
    property bool mediaFocusOverride: false
    readonly property bool inMediaWindow: {
        if (!isPlaying || !currentPlayer || !setting("contextMediaEnabled", true)) return false;
        if (contextBackend.foregroundMedia) return true;
        const st = contextBackend.state || {};
        if (st.appWindowCount !== 1) return false;
        const playerPid = Number(currentPlayer.kdePid || 0) > 0 ? Number(currentPlayer.kdePid) : Number(currentPlayer.instancePid || 0);
        if (playerPid > 0 && Number(st.pid || 0) > 0 && playerPid !== Number(st.pid)) return false;
        const act = (String(st.desktopEntry || "") + " " + String(st.resourceClass || "")).toLowerCase();
        const pl = (String(currentPlayer.desktopEntry || "") + " " + String(currentPlayer.identity || "")).toLowerCase();
        if (act.indexOf("zen") >= 0 && pl.indexOf("zen") >= 0) return true;
        if (act.indexOf("chrome") >= 0 && pl.indexOf("chrome") >= 0) return true;
        if (act.indexOf("firefox") >= 0 && pl.indexOf("firefox") >= 0) return true;
        return false;
    }
    // The user's choice sticks (no reset when leaving / returning to the media window).
    // mediaHudOutside: the media pill chosen with a 3-finger swipe while NOT in the media window.
    property bool mediaHudOutside: false
    readonly property string contextProfileName: String(contextBackend.profile || "")
    onContextProfileNameChanged: { contextOverride = false; manualQuietOverride = false; }
    property int gestureStage: 0
    property bool gestureMinimized: false
    onGestureStageChanged: {
        const min = gestureStage > 0;
        if (gestureMinimized !== min) gestureMinimized = min;
    }
    onGestureMinimizedChanged: {
        if (!gestureMinimized && gestureStage !== 0) gestureStage = 0;
        else if (gestureMinimized && gestureStage === 0) gestureStage = 1;
    }
    MediaActivity {
        id: mediaActivity
        active: contextBackend.foregroundMedia && contextBackend.profile !== "study"
        player: root.currentPlayer
        cursorSupported: contextBackend.cursorSupported
        cursorIdle: contextBackend.cursorIdle
    }
    MediaContextWindow { id: mediaContextWindow; rootItem: root; contextState: contextBackend; activity: mediaActivity }
    readonly property bool mediaOverlayVisible: mediaContextWindow.visible
    // The notch is drawn by MediaContextWindow; the panel pill then keeps its normal shape underneath (hidden), so it
    // is ready the moment the overlay hands back (no half-finished shrink animation of its own).
    readonly property bool notchOverlayReady: mediaContextWindow.ready && mediaContextWindow.fullPillOverlay
    readonly property real normalPillWidth: mediaContextWindow.pillW
    readonly property real normalPillHeight: mediaContextWindow.pillH
    readonly property bool islandVisible: islandWindow.visible
    function setting(key, fallback) { const value=Plasmoid.configuration[key]; return value===undefined ? fallback : value; }
    function setSetting(key, val) {
        if (typeof winConfigStore !== "undefined" && winConfigStore) winConfigStore.set(key, val);
        else if (typeof Plasmoid !== "undefined" && Plasmoid && Plasmoid.configuration) Plasmoid.configuration[key] = val;
    }
    function configureIsland() { closeIsland(); openSettingsRequested(); const action=Plasmoid.internalAction("configure"); if(action)action.trigger(); }
    readonly property real expandedWidth: setting("sizeMode",1)===0 ? 480 : setting("sizeMode",1)===2 ? Math.max(480,Math.min(720,setting("customExpandedWidth",540))) : 540
    property bool controlCenterExpanded: true
    property string controlCenterGroup: "home"
    property int controlCenterStepDir: 1
    property bool controlCenterCustomize: false
    property int ccRevision: 0
    property bool aiSessionPinned: false
    property string lastVisitedGroupId: ""
    property int lastVisitedTabId: -1
    property string reopenLastGroupId: ""
    property int reopenLastTabId: -1
    property bool assistantTerminalOpen: false
    property string assistantSideMode: ""
    property int assistantSidePanelWidth: 300
    property int assistantSidePanelHeight: 600
    readonly property real screenWidth: (typeof islandWindow !== "undefined" && islandWindow && islandWindow.screenBoundsRect.width > 0) ? islandWindow.screenBoundsRect.width : 1920
    readonly property real screenHeight: (typeof islandWindow !== "undefined" && islandWindow && islandWindow.screenBoundsRect.height > 0) ? islandWindow.screenBoundsRect.height : 1080
    onAssistantTerminalOpenChanged: {
        if (assistantTerminalOpen) {
            if (assistantSideMode !== "terminal") assistantSideMode = "terminal";
        } else if (assistantSideMode === "terminal") {
            assistantSideMode = "";
        }
    }
    onAssistantSideModeChanged: {
        if (assistantSideMode === "terminal") {
            if (!assistantTerminalOpen) assistantTerminalOpen = true;
        } else if (assistantTerminalOpen) {
            assistantTerminalOpen = false;
        }
    }
    Loader {
        id: gameReplayLoader
        active: false
        sourceComponent: Component { GameReplayRecorder { rootItem: root } }
    }
    readonly property var gameReplayBackend: gameReplayLoader.item
    readonly property bool gameReplayActive: !!(gameReplayLoader.item && gameReplayLoader.item.armed === true)
    onGameReplayActiveChanged: ccRevision += 1
    function toggleGameReplay() {
        if (!gameReplayLoader.active) {
            gameReplayLoader.active = true;
            Qt.callLater(function() { if (gameReplayLoader.item) gameReplayLoader.item.toggleArmed(); });
            return;
        }
        if (gameReplayLoader.item) gameReplayLoader.item.toggleArmed();
    }
    function saveGameReplayLastMinute() {
        if (!gameReplayLoader.active) {
            gameReplayLoader.active = true;
            Qt.callLater(function() { if (gameReplayLoader.item) gameReplayLoader.item.saveLastMinute(); });
            return;
        }
        if (gameReplayLoader.item) gameReplayLoader.item.saveLastMinute();
    }
    function _trackActiveTabVisit() {
        if (!(typeof islandWindow !== "undefined" && islandWindow && islandWindow.visible && !islandWindow.passive)) return;
        if (root.controlCenterCustomize === true) return;
        const gid = CCCatalog.activeGroupIdFor(root.activeTab, root.controlCenterGroup);
        if (gid !== "home") {
            root.lastVisitedGroupId = gid;
            root.lastVisitedTabId = root.activeTab;
            if (gid === "ai" && root.assistant && (root.assistant.busy === true || (root.assistant.messages && root.assistant.messages.length > 0))) {
                root.aiSessionPinned = true;
            }
        }
    }
    onControlCenterGroupChanged: _trackActiveTabVisit()
    function selectSidebarEntry(id, tabId) {
        const entryId = String(id || "home");
        const targetTab = (typeof tabId === "number") ? tabId : CCCatalog.tabForGroup(entryId);
        const list = CCCatalog.visibleGroups(
            root.setting("ccGroupOrder", CCCatalog.defaultGroupOrderString),
            root.setting("ccHiddenGroups", ""),
            root
        );
        const curId = CCCatalog.activeGroupIdFor(root.activeTab, root.controlCenterGroup);
        let oldIdx = -1;
        let newIdx = -1;
        for (let i = 0; i < list.length; i++) {
            if (list[i].id === curId) oldIdx = i;
            if (list[i].id === entryId) newIdx = i;
        }
        if (oldIdx >= 0 && newIdx >= 0 && oldIdx !== newIdx) {
            root.controlCenterStepDir = newIdx > oldIdx ? 1 : -1;
        }
        root.controlCenterCustomize = false;
        root.controlCenterExpanded = true;
        if (targetTab >= 0) {
            root.activeTab = targetTab;
            root.controlCenterGroup = entryId;
        } else {
            root.controlCenterGroup = entryId;
            if (root.activeTab !== -1) root.activeTab = -1;
        }
    }
    function toggleControlCenterCustomize() {
        root.controlCenterExpanded = true;
        if (root.activeTab !== -1) {
            root.controlCenterCustomize = true;
            root.activeTab = -1;
        } else {
            root.controlCenterCustomize = !root.controlCenterCustomize;
        }
        if (root.controlCenterCustomize) refreshCcWidgets();
    }
    property var ccWidgetsData: ({ services: {}, apps: [] })
    Native.LinuxTools {
        id: ccWidgetsTools
        helper: Qt.resolvedUrl("../code/linux_tools.py")
        onChanged: {
            if (!busy && !error && data && data.kind === "cc_widgets") {
                root.ccWidgetsData = data;
            }
        }
    }
    function refreshCcWidgets() {
        if (!ccWidgetsTools.busy) ccWidgetsTools.refresh("cc_widgets");
    }
    Timer {
        interval: 15000
        repeat: true
        running: root.islandVisible && (root.activeTab === -1 || root.controlCenterCustomize)
        triggeredOnStart: true
        onTriggered: root.refreshCcWidgets()
    }
    function triggerCcWidgetAction(widgetId, homeViewRef) {
        const key = String(widgetId || "");
        if (!key) return;
        if (key.indexOf("desktop:") === 0) {
            linuxTools.act("apps", "launch", key.slice(8));
            return;
        }
        if (key === "claude_5h" || key === "codex_5h" || key === "ollama") {
            if (key === "claude_5h") {
                root.assistantTerminalOpen = true;
            }
            root.openTab(5);
            return;
        }
        if (key === "notifications") { root.openTab(1); return; }
        if (key === "emoji") { root.openEmojiPicker(-1, -1); return; }
        if (key === "clipboard") { root.openTab(8); return; }
        if (key === "weather_mini") { root.openTab(3); return; }
        if (key === "calendar_next") { root.openTab(4); return; }
        if (key === "sys_cpu") { root.toolsSection = "system"; root.openTab(6); return; }
        if (key === "wifi" && homeViewRef) { homeViewRef.openControlMenu("wifi"); return; }
        if (key === "bluetooth" && homeViewRef) { homeViewRef.openControlMenu("bluetooth"); return; }
        if (key === "battery" && homeViewRef) { homeViewRef.openControlMenu("power"); return; }
        if (homeViewRef && typeof homeViewRef.triggerQuickAction === "function") {
            homeViewRef.triggerQuickAction(key);
        }
    }
    function stepControlCenterGroup(delta, allowWrap) {
        const list = CCCatalog.visibleGroups(
            root.setting("ccGroupOrder", CCCatalog.defaultGroupOrderString),
            root.setting("ccHiddenGroups", ""),
            root
        );
        if (!list || !list.length) return false;
        const curId = CCCatalog.activeGroupIdFor(root.activeTab, root.controlCenterGroup);
        let idx = 0;
        for (let i = 0; i < list.length; i++) {
            if (list[i].id === curId) { idx = i; break; }
        }
        const step = delta >= 0 ? 1 : -1;
        let nextIdx = idx + step;
        if (nextIdx < 0 || nextIdx >= list.length) {
            if (allowWrap === false) return false;
            nextIdx = (nextIdx + list.length) % list.length;
        }
        const next = list[nextIdx];
        root.controlCenterStepDir = step;
        root.selectSidebarEntry(next.id, next.tab);
        return true;
    }
    readonly property real compactHeight: root.gestureMinimized === true ? 20 : compactQuiet ? 24 : Math.max(28,Math.min(56,setting("compactHeight",34)))
    // Whole opened island (and passive alerts) drawn at this scale; the panel pill keeps its own size.
    readonly property real islandScale: Math.max(0.8,Math.min(1.2,Number(setting("islandScale",100))/100 || 1))
    // Laptop battery from the sysfs reader in PeripheralMonitor; level -1 means no battery was found.
    property var laptopBattery: ({ level: -1, status: "" })
    // External AI agent activity (Antigravity / Claude / Codex) and local Ollama assistant status.
    property bool externalAiActive: false
    property string externalAiAgent: ""
    property string externalAiState: ""
    property string externalAiLabel: ""
    property var externalAiAgents: []
    readonly property var activeAiAgents: {
        const list = [];
        if (assistantBackend.busy) list.push({ agent: "Ollama", state: "thinking", label: "Thinking…" });
        const ext = externalAiAgents || [];
        for (let i = 0; i < ext.length; i++) {
            const e = ext[i];
            if (!e || !e.agent) continue;
            if (!list.some(x => x.agent === e.agent)) list.push(e);
        }
        if (!list.length && externalAiActive && externalAiAgent) {
            list.push({ agent: externalAiAgent, state: externalAiState || "working", label: externalAiLabel || "Working…" });
        }
        return list;
    }
    readonly property bool aiBusy: activeAiAgents.length > 0
    readonly property string aiStatusLabel: assistantBackend.busy ? "Thinking…" : (externalAiLabel || "Working…")
    // Closed pill. No CPU / RAM rings any more (they are in the opened home menu). Idle: clock and date.
    // Normal desktop contents never shrink on idle. Only explicit context modes may reduce the pill.
    // Media activity has its own compositor-driven timer. All widths come from CompactMetrics
    // (measured text, follows the font scale); the leaf, the assistant mark and the marker dots add to media widths.
    readonly property bool unreadDot: setting("showUnread",true) && unreadCount > 0
    readonly property bool cameraDot: setting("showPrivacyDots",true) && cameraActive
    readonly property bool microphoneDot: setting("showPrivacyDots",true) && micActive
    readonly property bool recordingDot: setting("showPrivacyDots",true) && (screenRecording || meetingRecordingActive)
    readonly property int pillDots: (unreadDot ? 1 : 0) + (cameraDot ? 1 : 0) + (microphoneDot ? 1 : 0) + (recordingDot ? 1 : 0)
    readonly property bool meetingMediaActive: root.meetingContextActive === true && root.compactQuiet !== true && root.isPlaying === true && root.setting("showMedia", true)
    readonly property string meetingMediaLabel: meetingMediaActive && root.currentPlayer
        ? String(root.currentPlayer.track || root.currentPlayer.identity || "Medya")
        : ""
    readonly property string meetingMediaTimeText: {
        if (!meetingMediaActive) return "";
        const live = (root.mediaIsLive === true) || MediaStatus.isLiveTitle(root.currentPlayer ? root.currentPlayer.track : "");
        if (live) return I18n.t(root, "media.live_badge");
        const len = (root.mediaLengthUs > 0) ? root.mediaLengthUs : (root.currentPlayer ? root.currentPlayer.length : 0);
        const pos = (root.mediaPositionUs >= 0) ? root.mediaPositionUs : (root.currentPlayer ? root.currentPlayer.position : 0);
        const timelineOk = root.mediaPositionKnown === true || root.mediaPositionEstimated === true;
        if (!(len > 0)) return (timelineOk && pos > 0 && root.formatMediaTime) ? root.formatMediaTime(pos) : "—";
        if (!timelineOk) return root.formatMediaTime ? root.formatMediaTime(len) : "—";
        if (pos > len + 5000000) return root.formatMediaTime ? root.formatMediaTime(pos) : "—";
        return root.formatMediaTime ? ("-" + root.formatMediaTime(Math.max(0, len - pos))) : "";
    }
    CompactMetrics {
        id: compactMetrics
        fontScale: root.setting("fontScale",115)
        showClock: root.setting("showClock",true)
        showDate: root.setting("showDate",true)
        dateText: root.shortDateString
        weather: !!root.weatherIcon
        leaf: root.compactPowerIcon.length > 0
        busy: root.aiBusy
        aiCount: root.activeAiAgents.length
        dots: root.pillDots
        minIdle: root.setting("idleWidth",130)
        gameCpuText: root.gameContextActive && !root.gameHudSplitActive && !root.isPlaying && root.gestureMinimized !== true ? root.gamePillCpuText : ""
        gameGpuText: root.gameContextActive && !root.gameHudSplitActive && !root.isPlaying && root.gestureMinimized !== true ? root.gamePillGpuText : ""
        gameModeBadge: root.gameHudSplitActive && !root.isPlaying && root.gestureMinimized !== true
        gamePowerIcon: (gameCpuText !== "" || gameModeBadge) && (root.gamePowerProfile === "performance" || root.gamePowerProfile === "balanced" || root.gamePowerProfile === "quiet" || root.gamePowerProfile === "power-saver")
        gameDiscordCount: (root.meetingRosterInGame || root.meetingDiscordInGame) && !root.isPlaying && root.gestureMinimized !== true ? root.meetingParticipantsList.length : 0
        gameDiscordTotalCount: (root.meetingRosterInGame || root.meetingDiscordInGame) && !root.isPlaying && root.gestureMinimized !== true && root.meetingPlatform === "call" ? root.meetingParticipantCount : 0
        gameMeetingControls: root.meetingInGameActive && !root.isPlaying && root.gestureMinimized !== true
        gameMeetingLabel: (root.meetingInGameActive && !root.meetingCallOnlyPill) ? (root.meetingAppsText || root.meetingPillTitleText || root.meetingAppName || "Toplantı") : ""
        gameMeetingDuration: root.meetingInGameActive ? root.meetingElapsedText : ""
        mediaMeetingControls: root.meetingInGameActive && root.isPlaying && root.gestureMinimized !== true
        meetingActive: root.meetingContextActive
        meetingLabel: root.meetingPillTitleText
        meetingDuration: root.meetingElapsedText
        pillHeight: root.compactHeight
        meetingParticipants: root.meetingParticipantCount
        meetingRosterCount: (root.meetingShowRoster || root.meetingShowDiscordRoster) ? root.meetingParticipantsList.length : 0
        meetingTotalCount: (root.meetingShowRoster || root.meetingShowDiscordRoster) && root.meetingPlatform === "call" ? root.meetingParticipantCount : 0
        meetingIsCall: root.meetingPlatform === "call"
        meetingDualLabel: (root.meetingShowRoster || root.meetingShowDiscordRoster) && root.meetingPlatform !== "discord" && root.meetingPlatform !== "call"
        meetingScreenShare: root.meetingScreenShareActive || root.screenRecording || root.meetingRecordingActive
        meetingMediaActive: root.meetingMediaActive
        meetingMediaLabel: root.meetingMediaLabel
        meetingMediaDuration: root.meetingMediaTimeText
        prayerNoticeActive: root.prayerPillVisible
        prayerText: root.prayerPillText
        prayerDoneButton: root.prayerDoneVisible
    }
    // The AI mark is a 16 px sparkle; CompactMetrics.busyWidth already covers it.
    readonly property real aiExtraWidth: 0
    readonly property real compactExtras: compactMetrics.extras + (root.aiExtraWidth || 0)
    readonly property bool mediaPill: isPlaying && setting("showMedia",true) && root.meetingContextActive !== true && root.meetingQuietRequested !== true
    readonly property bool detachedPassive: root.isPlaying === true || root.gameContextActive === true || root.gestureMinimized === true || root.meetingContextActive === true
    readonly property bool attachedIndicator: indicatorActive && !detachedPassive
    readonly property bool mediaFocusedHud: mediaPill && gestureStage === 0 && !gestureMinimized && (inMediaWindow ? !mediaFocusOverride : root.mediaHudOutside === true)
    readonly property real compactWidth: root.gestureMinimized === true ? 76 : root.meetingContextActive === true && root.compactQuiet !== true && root.attachedIndicator !== true ? compactMetrics.meetingWidth : (root.indicatorActive === true && root.isPlaying !== true && root.gameContextActive !== true && root.gestureMinimized !== true && root.meetingContextActive !== true) ? 340 : compactQuiet ? compactMetrics.restWidth : (mediaPill && root.gameCompactMediaMode === true && root.gameContextActive === true) ? (Math.max(210, compactMetrics.restWidth + 112) + compactMetrics.mediaCallExtras + (compactMetrics.busy ? compactMetrics.busyWidth + 6 : 0)) : mediaPill ? (root.mediaFocusedHud === true ? (Math.max(265, Math.round(setting("mediaWidth",320) * 0.68)) + compactExtras) : (Math.max(365, Math.round(setting("mediaWidth",320) * 0.72) + 84 + compactExtras))) : (pillResting ? compactMetrics.restWidth : compactMetrics.idleWidth + (root.aiExtraWidth || 0))
    // Legacy rest component remains disabled; its saved preferences cannot reduce normal desktop contents.
    property bool pillHovered: false
    CompactRest {
        id: compactRest
        allowed: false // Normal desktop must never shrink, including with legacy compactRest=true.
        delaySeconds: root.setting("compactRestDelay",8)
        blocked: root.pillHovered || root.hasAlert || root.indicatorActive || root.isPlaying || assistantBackend.busy || islandWindow.visible
    }
    readonly property bool pillResting: compactQuiet
    // Camera / microphone in use (read-only helper reader "privacy"), every 3 s, only while the island is idle
    // (closed, no banner). The green and orange marker dots on the pill follow these two flags.
    property bool cameraActive: false
    property bool micActive: false
    // Screen recording / screen sharing (Spectacle's tray item or a running PipeWire screen cast): red dot.
    // A Spectacle recording can be stopped from the dot (same as clicking its red tray icon).
    property bool screenRecording: false
    property bool screenStoppable: false
    property var screenRecordingApps: []
    readonly property string screenRecordingAppsText: (screenRecordingApps || []).filter(function(a) { return String(a || "").toLowerCase() !== "plasmashell"; }).join(" · ")
    Native.LinuxTools {
        id: recordingTools
        helper: Qt.resolvedUrl("../code/linux_tools.py")
        onChanged: if (!busy && !privacyTools.busy) privacyTools.refresh("privacy")
    }
    MeetingWindowRecorder {
        id: meetingRecorder
        rootItem: root
    }
    readonly property bool meetingRecordingActive: meetingRecorder.active === true
    readonly property bool meetingRecordingPaused: meetingRecorder.paused === true
    property bool _meetingRecordingFinalizing: false
    readonly property bool meetingRecordingStopping: meetingRecorder.stopping === true || root._meetingRecordingFinalizing === true
    property bool meetingRecordingDiscarding: false
    readonly property int meetingRecordingElapsedSec: Number(meetingRecorder.elapsedSec || 0)
    property string meetingRecordingSavedPath: ""
    property double _recStartedAtMs: 0
    readonly property string meetingRecordingTarget: String(meetingRecorder.targetTitle || "")
    function formatDurationSec(totalSec) {
        const s = Math.max(0, Math.floor(Number(totalSec) || 0));
        const hrs = Math.floor(s / 3600);
        const mins = Math.floor((s % 3600) / 60);
        const rem = s % 60;
        const pad = n => (n < 10 ? "0" : "") + n;
        return hrs > 0 ? (hrs + ":" + pad(mins) + ":" + pad(rem)) : (pad(mins) + ":" + pad(rem));
    }
    Native.LinuxTools {
        id: meetingRecordTools
        helper: Qt.resolvedUrl("../code/linux_tools.py")
        onChanged: {
            if (busy) return;
            const wasAuto = root._recPendingAuto === true;
            root._recPendingAuto = false;
            if (error) {
                if (!wasAuto) {
                    root.meetingCameraNotice = error;
                    meetingCameraNoticeTimer.restart();
                }
                return;
            }
            if (data && data.kind === "meeting_record_prepare" && data.path) {
                root.meetingRecordingSavedPath = "";
                root.meetingRecordingDiscarding = false;
                meetingRecorder.startRecording(String(data.path), wasAuto);
                if (!wasAuto && typeof showIndicator === "function") showIndicator("record", "Pencere kaydı başladı (ses + görüntü)", -1, 100);
            }
        }
    }
    Native.LinuxTools {
        id: meetingRecordFinalizeTools
        helper: Qt.resolvedUrl("../code/linux_tools.py")
        onChanged: {
            if (busy) return;
            root._meetingRecordingFinalizing = false;
            if (error) {
                root.meetingCameraNotice = error;
                meetingCameraNoticeTimer.restart();
                if (typeof showIndicator === "function") showIndicator("record", error, -1, 100);
                return;
            }
            if (data && data.kind === "meeting_record_finalize") {
                const finalPath = String(data.savedPath || data.path || "");
                if (finalPath !== "") {
                    root.meetingRecordingSavedPath = finalPath;
                    const base = finalPath.split("/").pop();
                    const msg = base ? ("Pencere kaydı kaydedildi: " + base) : "Pencere kaydı kaydedildi.";
                    root.meetingCameraNotice = msg;
                    meetingCameraNoticeTimer.restart();
                    if (typeof showIndicator === "function") showIndicator("record", "Pencere kaydı kaydedildi", -1, 100);
                }
            }
        }
    }
    Native.LinuxTools {
        id: meetingRecordFallbackTools
        helper: Qt.resolvedUrl("../code/linux_tools.py")
        onChanged: {
            if (busy) return;
            root.meetingRecordingDiscarding = false;
            if (error) {
                root.meetingCameraNotice = error;
                meetingCameraNoticeTimer.restart();
            } else if (data && data.kind === "meeting" && data.deleted) {
                root.meetingCameraNotice = "Ekran kaydı silindi.";
                meetingCameraNoticeTimer.restart();
                if (typeof showIndicator === "function") showIndicator("trash", "Ekran kaydı silindi", -1, 100);
            }
        }
    }
    property bool _recPendingAuto: false
    property string _recManagedSessionKey: ""
    function startMeetingWindowRecording(isAuto) {
        const auto = isAuto === true;
        if (!auto) markPillControlActivity();
        if (root.meetingRecordingActive || root.meetingRecordingStopping) return;
        root._recManagedSessionKey = root.currentBuzzSessionKey();
        root._recPendingAuto = auto;
        root._recStartedAtMs = Date.now();
        root.meetingRecordingDiscarding = false;
        if (typeof meetingRecordTools !== "undefined" && !meetingRecordTools.busy) {
            meetingRecordTools.query("meeting_record_prepare", JSON.stringify({
                meetingName: root.meetingNoteDisplayName,
                app: root.meetingAppName || "Toplantı",
                staged: true,
                startedAtMs: Math.round(root._recStartedAtMs),
                sessionKey: root.currentBuzzSessionKey()
            }));
        }
    }
    function toggleMeetingWindowRecording() {
        markPillControlActivity();
        if (root.meetingRecordingStopping || root.meetingRecordingDiscarding) return;
        if (root.meetingRecordingActive) {
            root._recManagedSessionKey = root.currentBuzzSessionKey();
            root.stopMeetingWindowRecording(false);
            return;
        }
        root.startMeetingWindowRecording(false);
    }
    function pauseMeetingWindowRecording() {
        togglePauseMeetingWindowRecording();
    }
    function togglePauseMeetingWindowRecording() {
        markPillControlActivity();
        if (!root.meetingRecordingActive || root.meetingRecordingStopping || root.meetingRecordingDiscarding) return;
        const wasPaused = root.meetingRecordingPaused === true;
        meetingRecorder.togglePauseRecording();
        if (typeof showIndicator === "function") showIndicator(wasPaused ? "record" : "pause", wasPaused ? "Ekran kaydı devam ediyor" : "Ekran kaydı duraklatıldı", -1, 100);
    }
    function deleteMeetingWindowRecording() {
        markPillControlActivity();
        if (root.meetingRecordingStopping || root.meetingRecordingDiscarding) return;
        root._recManagedSessionKey = root.currentBuzzSessionKey();
        if (root.meetingRecordingActive) {
            root.meetingRecordingDiscarding = true;
            meetingRecorder.discardRecording();
            return;
        }
        const saved = String(root.meetingRecordingSavedPath || "");
        if (saved !== "") {
            root.meetingRecordingSavedPath = "";
            if (typeof meetingRecordFallbackTools !== "undefined" && !meetingRecordFallbackTools.busy) {
                root.meetingRecordingDiscarding = true;
                meetingRecordFallbackTools.act("meeting", "record_delete", saved);
            }
        }
    }
    function stopMeetingWindowRecording(fromAutomation) {
        if (fromAutomation !== true) {
            markPillControlActivity();
            root._recManagedSessionKey = root.currentBuzzSessionKey();
        } else {
            root._recManagedSessionKey = "";
        }
        if (root.meetingRecordingActive && !root.meetingRecordingStopping) {
            meetingRecorder.stopRecording();
        }
    }
    function openMeetingRecordingsFolder(targetOverride) {
        markPillControlActivity();
        const targetArg = (typeof targetOverride === "string" && targetOverride !== "")
            ? targetOverride
            : (root.meetingRecordingSavedPath || "");
        if (typeof meetingRecordFallbackTools !== "undefined" && !meetingRecordFallbackTools.busy) {
            meetingRecordFallbackTools.act("meeting", "record_open_dir", targetArg);
        }
    }
    function handleMeetingRecordingStopped(savedPath, errText) {
        root.meetingRecordingDiscarding = false;
        if (errText) {
            root._meetingRecordingFinalizing = false;
            root.meetingCameraNotice = String(errText);
            meetingCameraNoticeTimer.restart();
            if (typeof showIndicator === "function") showIndicator("record", String(errText), -1, 100);
            return;
        }
        if (savedPath) {
            const sp = String(savedPath);
            if (sp.indexOf("/active-recordings/") >= 0 && typeof meetingRecordFinalizeTools !== "undefined" && !meetingRecordFinalizeTools.busy) {
                root._meetingRecordingFinalizing = true;
                meetingRecordFinalizeTools.query("meeting_record_finalize", JSON.stringify({
                    tempPath: sp,
                    startedAtMs: Math.round(Number(root._recStartedAtMs || 0)),
                    meetingName: root.meetingNoteDisplayName,
                    app: root.meetingAppName || "Toplantı",
                    buzzSavedPath: String(root.buzzLastSavedPath || ""),
                    sessionKey: root.currentBuzzSessionKey()
                }));
                return;
            }
            root.meetingRecordingSavedPath = sp;
            const base = sp.split("/").pop();
            const msg = base ? ("Pencere kaydı kaydedildi: " + base) : "Pencere kaydı kaydedildi.";
            root.meetingCameraNotice = msg;
            meetingCameraNoticeTimer.restart();
            if (typeof showIndicator === "function") showIndicator("record", "Pencere kaydı kaydedildi", -1, 100);
        }
    }
    function handleMeetingRecordingDiscarded(discardedPath, errText) {
        root.meetingRecordingSavedPath = "";
        if (discardedPath && typeof meetingRecordFallbackTools !== "undefined" && !meetingRecordFallbackTools.busy) {
            meetingRecordFallbackTools.act("meeting", "record_delete", String(discardedPath));
            return;
        }
        root.meetingRecordingDiscarding = false;
        const msg = errText ? String(errText) : "Ekran kaydı silindi.";
        root.meetingCameraNotice = msg;
        meetingCameraNoticeTimer.restart();
        if (typeof showIndicator === "function") showIndicator("trash", "Ekran kaydı silindi", -1, 100);
    }
    function handleMeetingRecordingFallback() {
        if (typeof root.closeIsland === "function") root.closeIsland();
        if (typeof meetingRecordFallbackTools !== "undefined" && !meetingRecordFallbackTools.busy) {
            meetingRecordFallbackTools.act("capture", "record_window", "");
        }
    }
    function stopRecording() {
        if (root.meetingRecordingActive && !root.meetingRecordingStopping) {
            root.stopMeetingWindowRecording();
            return;
        }
        if (root.screenStoppable && !recordingTools.busy) recordingTools.act("recording", "stop", "");
    }
    Native.LinuxTools { id: privacyTools; helper: Qt.resolvedUrl("../code/linux_tools.py") }
    Connections {
        target: privacyTools
        function onChanged() {
            if (privacyTools.busy) return;
            const data = privacyTools.data || {};
            const ok = !privacyTools.error && data.kind === "privacy";
            root.cameraActive = ok && data.camera === true;
            root.micActive = ok && data.microphone === true;
            root.screenRecording = ok && data.screen === true;
            root.screenStoppable = ok && data.screenStoppable === true;
            root.screenRecordingApps = (ok && Array.isArray(data.screenApps)) ? data.screenApps : [];
        }
    }
    Timer {
        interval: 3000; repeat: true; triggeredOnStart: true
        running: root.setting("showPrivacyDots",true) && (!islandWindow.visible || root.meetingContextActive || root.screenRecording)
        onTriggered: if (!privacyTools.busy) privacyTools.refresh("privacy")
    }
    Native.LinuxTools {
        id: cameraToggleTools
        helper: Qt.resolvedUrl("../code/linux_tools.py")
        onChanged: {
            if (busy) return;
            const msg = error ? error : message ? message : "";
            if (msg !== "") {
                root.meetingCameraNotice = msg;
                meetingCameraNoticeTimer.restart();
                const muted = (!error && ((data && data.cameraMuted === true) || /kapatıldı/i.test(msg))) || !!error;
                root.showIndicator(muted ? "camera-off" : "video", msg, -1, 100);
                dismiss();
                if (!meetingTools.busy) meetingTools.refresh("meeting");
            }
        }
    }
    Native.LinuxTools {
        id: meetingBrandTools
        helper: Qt.resolvedUrl("../code/linux_tools.py")
    }
    readonly property bool _isAutoRecordableMeetingPlatform: (
        root.meetingPlatform === "zoom"
        || root.meetingPlatform === "meet"
        || root.meetingPlatform === "teams"
        || root.meetingPlatform === "webex"
        || root.meetingPlatform === "jitsi"
        || root.meetingPlatform === "bbb"
        || root.meetingPlatform === "browser"
    )
    readonly property bool _meetingRecordWantAutoRun: !!(
        root.setting("autoRecordMeeting", true)
        && root.setting("contextMeetingEnabled", true)
        && root.meetingDetected
        && ((root.meetingState && root.meetingState.active === true)
            || (typeof contextBackend !== "undefined" && contextBackend && contextBackend.meetingWindowActive === true && root.meetingPlatform !== ""))
        && root._isAutoRecordableMeetingPlatform
    )
    on_MeetingRecordWantAutoRunChanged: if (typeof evaluateMeetingRecordAutomation === "function") evaluateMeetingRecordAutomation()
    function evaluateMeetingRecordAutomation() {
        if (typeof meetingRecordStartDelayTimer === "undefined" || typeof meetingRecordStopDelayTimer === "undefined") return;
        if (root._meetingRecordWantAutoRun) {
            meetingRecordStopDelayTimer.stop();
            const skey = root.currentBuzzSessionKey();
            const recAvail = typeof meetingRecorder === "undefined" || meetingRecorder.available !== false;
            if (recAvail && !root.meetingRecordingActive && !root.meetingRecordingStopping && root._recManagedSessionKey !== skey) {
                if (!meetingRecordStartDelayTimer.running) meetingRecordStartDelayTimer.restart();
            }
        } else {
            meetingRecordStartDelayTimer.stop();
            const isAutoRec = typeof meetingRecorder !== "undefined" && meetingRecorder && meetingRecorder.autoStarted === true;
            if (root.meetingRecordingActive && !root.meetingRecordingStopping) {
                const stPlat = String((root.meetingState && root.meetingState.active === true && root.meetingState.platform) || "").toLowerCase();
                if (root.meetingDetected && !root._isAutoRecordableMeetingPlatform && isAutoRec && (stPlat === "discord" || stPlat === "call")) {
                    meetingRecordStopDelayTimer.stop();
                    root.stopMeetingWindowRecording(true);
                } else if (!root.meetingDetected || !root._isAutoRecordableMeetingPlatform) {
                    if (!meetingRecordStopDelayTimer.running) meetingRecordStopDelayTimer.restart();
                }
            }
        }
    }
    property var _meetingRecordStartTimerObj: Timer {
        id: meetingRecordStartDelayTimer
        interval: 3500; repeat: false
        onTriggered: {
            if (root._meetingRecordWantAutoRun && !root.meetingRecordingActive && !root.meetingRecordingStopping) {
                if (typeof startMeetingWindowRecording === "function") root.startMeetingWindowRecording(true);
            }
        }
    }
    property var _meetingRecordStopTimerObj: Timer {
        id: meetingRecordStopDelayTimer
        interval: 1500; repeat: false
        onTriggered: {
            if ((!root.meetingDetected || !root._meetingRecordWantAutoRun) && root.meetingRecordingActive && !root.meetingRecordingStopping) {
                if (typeof stopMeetingWindowRecording === "function") root.stopMeetingWindowRecording(true);
            }
        }
    }
    readonly property bool _buzzWantAutoRun: !!(
        root.setting("autoBuzzMeeting", true)
        && root.setting("contextMeetingEnabled", true)
        && root.meetingDetected
        && ((root.meetingState && root.meetingState.active === true)
            || (typeof contextBackend !== "undefined" && contextBackend && contextBackend.meetingWindowActive === true && root.meetingPlatform !== ""))
        && !root.gameContextActive
        && root.meetingPlatform !== "discord"
        && root.meetingPlatform !== "call"
    )
    on_BuzzWantAutoRunChanged: if (typeof evaluateBuzzAutomation === "function") evaluateBuzzAutomation()
    onMeetingNoteDisplayNameChanged: {
        if (root.buzzActive && !root.buzzStopping && root.meetingDetected && typeof buzzTools !== "undefined" && !buzzTools.busy) {
            const sig = root.meetingAppName + "|" + root.meetingNoteDisplayName + "|" + String(root.setting("buzzNotesDir", "") || "");
            if (sig !== root._buzzMetaSig) {
                root._buzzMetaSig = sig;
                buzzTools.act("meeting", "buzz_update", root._buzzPayload());
            }
        }
    }
    property bool _buzzObservedActive: false
    property int _buzzOomRetries: 0
    property string _buzzManagedSessionKey: ""
    property string _buzzLastAnnouncedSaved: ""
    property string _buzzMetaSig: ""
    function currentBuzzSessionKey() {
        const client = String((meetingState && meetingState.clientApp) || meetingPlatform || "meeting");
        const started = Math.round(Number((meetingState && meetingState.startedAtMs) || meetingSessionStartMs || 0));
        const bucket = started > 0 ? Math.round(started / 10000) * 10000 : 0;
        return client + "|" + bucket;
    }
    function _buzzPayload() {
        return JSON.stringify({
            meetingName: root.meetingNoteDisplayName,
            app: root.meetingAppName || "Toplantı",
            platform: root.meetingPlatform,
            outputDir: String(root.setting("buzzNotesDir", "") || ""),
            startedAtMs: Math.round(Number(root.meetingSessionStartMs || Date.now())),
            sessionKey: root.currentBuzzSessionKey()
        });
    }
    function startBuzzMeetingNotes() {
        markPillControlActivity();
        if (root.meetingPlatform === "discord" || root.meetingPlatform === "call") return;
        root.buzzSummaryDismissed = false;
        root._buzzManagedSessionKey = root.currentBuzzSessionKey();
        root._buzzMetaSig = root.meetingAppName + "|" + root.meetingNoteDisplayName + "|" + String(root.setting("buzzNotesDir", "") || "");
        root._buzzObservedActive = true;
        if (typeof buzzTools !== "undefined" && !buzzTools.busy) buzzTools.act("meeting", "buzz_start", root._buzzPayload());
    }
    function stopBuzzMeetingNotes() {
        markPillControlActivity();
        root._buzzManagedSessionKey = root.currentBuzzSessionKey();
        if (typeof buzzTools !== "undefined" && !buzzTools.busy) buzzTools.act("meeting", "buzz_stop", root._buzzPayload());
    }
    function openBuzzNotesFolder() {
        markPillControlActivity();
        if (typeof buzzTools !== "undefined" && !buzzTools.busy) buzzTools.act("meeting", "buzz_open_dir", String(root.setting("buzzNotesDir", "") || ""));
    }
    function dismissBuzzSummary() {
        root.buzzSummaryDismissed = true;
        if (typeof buzzTools !== "undefined" && !buzzTools.busy) buzzTools.act("meeting", "buzz_ack", "");
    }
    function announceBuzzSaved(path, copied) {
        if (!path || path === root._buzzLastAnnouncedSaved) return;
        root._buzzLastAnnouncedSaved = path;
        const base = path.split("/").pop();
        const verb = copied ? "kopyalanıp kaydedildi" : "kaydedildi";
        const msg = base ? ("Not " + verb + ": " + base) : ("Toplantı notu " + verb);
        root.meetingCameraNotice = msg;
        meetingCameraNoticeTimer.restart();
        if (typeof showIndicator === "function") showIndicator("clipboard", copied ? "Not kopyalanıp kaydedildi" : "Buzz notu kaydedildi", -1, 100);
    }
    function handleBuzzPollUpdate(bz) {
        if (!bz) return;
        if (bz.active === true) {
            root._buzzObservedActive = true;
            root.buzzSummaryDismissed = false;
            if (bz.sessionKey || root.currentBuzzSessionKey()) {
                root._buzzManagedSessionKey = root.currentBuzzSessionKey();
            }
            if (root.meetingDetected && !buzzTools.busy) {
                const sig = root.meetingAppName + "|" + root.meetingNoteDisplayName + "|" + String(root.setting("buzzNotesDir", "") || "");
                if (sig !== root._buzzMetaSig) {
                    root._buzzMetaSig = sig;
                    buzzTools.act("meeting", "buzz_update", root._buzzPayload());
                }
            }
        } else if (root._buzzObservedActive || bz.status === "stopped" || bz.status === "error") {
            const errStr = String(bz.error || "");
            const isCudaOom = bz.status === "error" && /cuda|cublas|cudnn/i.test(errStr) && /out of memory|oom|alloc/i.test(errStr);
            const willRetryOom = isCudaOom && root._buzzOomRetries < 2;
            if (willRetryOom) {
                root._buzzOomRetries += 1;
                root._buzzManagedSessionKey = "";
            } else if (bz.status === "error") {
                root._buzzManagedSessionKey = root.currentBuzzSessionKey();
            }
            if (errStr && root._buzzObservedActive && !willRetryOom) {
                root.meetingCameraNotice = errStr;
                meetingCameraNoticeTimer.restart();
            } else if (bz.status === "stopped" && bz.savedPath) {
                if (bz.syncedVideoPath && root.meetingRecordingSavedPath !== "") {
                    root.meetingRecordingSavedPath = String(bz.syncedVideoPath);
                }
                root.announceBuzzSaved(String(bz.savedPath), bz.copied === true);
            }
            root._buzzObservedActive = false;
            if ((bz.status === "stopped" || bz.status === "error") && typeof buzzTools !== "undefined" && !buzzTools.busy) {
                buzzTools.act("meeting", "buzz_ack", "");
            }
        }
    }
    function evaluateBuzzAutomation() {
        if (root._buzzWantAutoRun) {
            buzzStopDelayTimer.stop();
            const skey = root.currentBuzzSessionKey();
            if (root.buzzAvailable && !root.buzzActive && !root.buzzStopping && root._buzzManagedSessionKey !== skey) {
                if (!buzzStartDelayTimer.running) buzzStartDelayTimer.restart();
            }
        } else {
            buzzStartDelayTimer.stop();
            if ((root.meetingPlatform === "discord" || root.meetingPlatform === "call") && root.buzzActive && !root.buzzStopping) {
                buzzStopDelayTimer.stop();
                root.stopBuzzMeetingNotes();
            } else if (!root.meetingDetected && root.buzzActive && !root.buzzStopping) {
                if (!buzzStopDelayTimer.running) buzzStopDelayTimer.restart();
            }
        }
    }
    Timer {
        id: buzzStartDelayTimer
        interval: 3500; repeat: false
        onTriggered: {
            if (root._buzzWantAutoRun && root.buzzAvailable && !root.buzzActive && !root.buzzStopping) {
                root.startBuzzMeetingNotes();
            }
        }
    }
    Timer {
        id: buzzStopDelayTimer
        interval: 5000; repeat: false
        onTriggered: {
            if ((!root.meetingDetected || root.meetingPlatform === "discord" || root.meetingPlatform === "call") && root.buzzActive && !root.buzzStopping) {
                root.stopBuzzMeetingNotes();
            }
        }
    }
    Native.LinuxTools {
        id: buzzTools
        helper: Qt.resolvedUrl("../code/linux_tools.py")
        onChanged: {
            if (busy) return;
            if (error) {
                root.meetingCameraNotice = error;
                meetingCameraNoticeTimer.restart();
                return;
            }
            if (data && data.kind === "meeting") {
                if (data.status === "stopped" && data.savedPath) root.announceBuzzSaved(String(data.savedPath), data.copied === true);
                if (!meetingTools.busy) meetingTools.refresh("meeting");
            }
        }
    }
    Native.LinuxTools {
        id: meetingTools
        helper: Qt.resolvedUrl("../code/linux_tools.py")
        onChanged: {
            if (busy || error || !data || data.kind !== "meeting") return;
            root.meetingState = data;
            root.syncMeetingBrand();
            root.handleBuzzPollUpdate(data.buzz);
            root.evaluateBuzzAutomation();
            root.evaluateMeetingRecordAutomation();
        }
    }
    Timer {
        interval: root.meetingDetected ? 1800 : 3200; repeat: true; triggeredOnStart: true
        running: root.setting("contextMeetingEnabled", true)
        onTriggered: if (!meetingTools.busy) meetingTools.refresh("meeting")
    }
    // Keep alerts suppressed for the entire popup lifetime. Only the full island blends back to the pill.
    readonly property bool compactSuppressed: islandWindow.visible || mediaOverlayVisible
    readonly property bool closedSurfaceInteractive: !islandWindow.visible || islandWindow.detachedAlert
    readonly property real closedSurfaceOpacity: islandWindow.visible ? ((islandWindow.detachedAlert || islandWindow.handoffClosingReady || islandWindow.handoffOpeningReady) ? 1 : 0) : 1
    readonly property real compactOpacity: islandWindow.compactOpacity * (mediaOverlayVisible ? 0 : 1)
    // Pill hover only; the island surface reports its own hover to IslandWindow separately.
    function hoverIsland(inside) { pillHovered = inside; islandWindow.pillPointerChanged(inside); }
    function openIsland(fromGesture) {
        gestureOpened = fromGesture === true;
        gestureStage = 0;
        gestureMinimized = false;
        gameHudHidden = false;
        metaOpened = false;
        controlCenterExpanded = true;
        controlCenterCustomize = false;
        controlCenterGroup = CCCatalog.activeGroupIdFor(root.activeTab, "home");
        islandWindow.openIsland();
        if (!fromGesture && root.setting("pairControlCenterWithIsland", false) && root.gameContextActive !== true) {
            triggerControlCenterDetach();
        }
    }
    property string shortDateString: root.turkishShortDate(new Date())
    function toggleIsland() { islandWindow.toggle(); }
    function closeIsland() {
        if (notifWebPreviewUrl !== "") clearNotifWebPreview();
        const curGid = CCCatalog.activeGroupIdFor(root.activeTab, root.controlCenterGroup);
        const curTab = root.activeTab;
        const aiActiveNow = !!(root.assistant && (root.assistant.busy === true || root.assistant.repairing === true || (curGid === "ai" && root.assistant.messages && root.assistant.messages.length > 0)));
        root.aiSessionPinned = aiActiveNow;
        if (curGid !== "home") {
            root.reopenLastGroupId = curGid;
            root.reopenLastTabId = curTab;
        } else if (root.lastVisitedGroupId !== "" && root.lastVisitedGroupId !== "home") {
            root.reopenLastGroupId = root.lastVisitedGroupId;
            root.reopenLastTabId = root.lastVisitedTabId;
        }
        root.assistantTerminalOpen = false;
        controlCenterCustomize = false;
        controlCenterExpanded = true;
        controlCenterGroup = "home";
        root.ccRevision += 1;
        islandWindow.closeIsland();
    }
    // Super+V opens the island on the Pano tab; pressing it again while Pano is open closes the island.
    // Plasmoid.globalShortcut is a QKeySequence; it is taken from a Shortcut item (whose sequence still holds
    // "Meta+V" and is converted by Qt's QString -> QKeySequence conversion). Re-applied on every applet load.
    Shortcut { id: panoShortcut; sequence: ""; enabled: false }
    // The applet's global shortcut (kglobalshortcutsrc "activate widget N", here Meta+V) emits
    // Plasmoid.activated. By default PlasmoidItem also toggles `expanded` on activation, and
    // onExpandedChanged below then ran islandWindow.toggle(), which reset activeTab to -1 (returnHome)
    // or closed the island: Meta+V showed the main menu instead of Pano. Activation now only runs the
    // handler below. A panel click does not go through activation (DynamicPill's TapHandler calls
    // openIsland directly), so it still opens the main menu.
    activationTogglesExpanded: false
    // Key auto-repeat / a double delivery of one press must not open and immediately close the island.
    property double lastActivation: 0
    Connections {
        target: Plasmoid
        function onActivated() {
            const now = Date.now();
            if (now - root.lastActivation < 350) return;
            root.lastActivation = now;
            // Open on Pano (tab 8); if the full island is already showing Pano, close it. A press during the
            // close animation (islandOpen is false then) reopens once; it cannot loop, because closeIsland
            // disarms hover while the pointer rests on the island/pill (IslandWindow.hoverArmed).
            if (islandWindow.islandOpen && root.activeTab === 8) root.closeIsland();
            else root.openTab(8);
        }
    }
    // Meta alone opens HOME; only that opening may route printable typing into app search.
    // A plasmoid has one global shortcut (Meta+V above, Pano), and Plasma's "activate application launcher"
    // emits the same Plasmoid.activated, so the two cannot be told apart there. The second entry is a config
    // key instead: a KWin script bound to Meta asks plasmashell (org.kde.PlasmaShell.evaluateScript) to write
    // a fresh value into this applet's "launcherRequest"; Plasma updates Plasmoid.configuration live, and the
    // change below opens the launcher. The key must exist in config/main.xml; without it nothing happens.
    // System side: wip-20261106/meta-arama-adimlari.md.
    // Keys typed while the search page is still on its way are kept in launcherSeed (IslandScene) and taken
    // over by LauncherView; launcherFocusRequest tells an already loaded LauncherView to start a new search.
    property int restoreGestureStage: -1
    function restoreClosedMode() {
        if (restoreGestureStage < 0) return;
        const stage = restoreGestureStage; restoreGestureStage = -1;
        gestureStage = stage; gestureMinimized = stage > 0;
    }
    property bool metaOpened: false
    property bool gestureOpened: false
    property var cachedLauncherApps: []
    Native.LinuxTools {
        id: appPreloader
        helper: Qt.resolvedUrl("../code/linux_tools.py")
        onChanged: if (!busy && !error && data && data.kind === "apps" && data.items) root.cachedLauncherApps = data.items
    }
    Timer {
        id: appPreloadTimer
        interval: 900; running: true; repeat: false
        onTriggered: if (!root.cachedLauncherApps.length && !appPreloader.busy) appPreloader.refresh("apps")
    }
    Native.LauncherBridge {
        id: launcherBridge
        onOpenRequested: root.openLauncher()
        onEmojiRequested: function(cursorX, cursorY) { root.openEmojiPicker(cursorX, cursorY); }
        onTabStepRequested: function(delta) { root.stepTabFromShortcut(delta); }
    }
    Native.LinuxTools {
        id: emojiTools
        helper: Qt.resolvedUrl("../code/linux_tools.py")
        onChanged: {
            if (!busy && !error && data && data.kind === "emoji_picker" && data.dir) {
                root.emojiRuntimeDir = String(data.dir);
            }
        }
    }
    property bool emojiPickerOpen: false
    property int emojiCursorX: -1
    property int emojiCursorY: -1
    property string emojiRuntimeDir: ""
    property var emojiRecentList: {
        try {
            var parsed = JSON.parse(String(setting("emojiRecent", "[]") || "[]"));
            return Array.isArray(parsed) ? parsed : [];
        } catch (e) { return []; }
    }
    property double lastEmojiOpen: 0
    function openEmojiPicker(cx, cy) {
        var now = Date.now();
        if (now - root.lastEmojiOpen < 220) return;
        root.lastEmojiOpen = now;
        if (root.emojiPickerOpen) {
            root.closeEmojiPicker();
            return;
        }
        root.emojiCursorX = (typeof cx === "number" && !isNaN(cx)) ? Math.round(cx) : -1;
        root.emojiCursorY = (typeof cy === "number" && !isNaN(cy)) ? Math.round(cy) : -1;
        if (root.emojiRuntimeDir === "" && !emojiTools.busy) {
            emojiTools.act("emoji_picker", "prepare_dir", "{}");
        }
        root.emojiPickerOpen = true;
    }
    function closeEmojiPicker() {
        root.emojiPickerOpen = false;
    }
    function _recordRecentEmoji(ch) {
        var list = root.emojiRecentList ? root.emojiRecentList.slice(0) : [];
        var idx = list.indexOf(ch);
        if (idx !== -1) list.splice(idx, 1);
        list.unshift(ch);
        if (list.length > 12) list = list.slice(0, 12);
        root.emojiRecentList = list;
        try {
            if (Plasmoid && Plasmoid.configuration && Plasmoid.configuration.hasOwnProperty("emojiRecent")) {
                Plasmoid.configuration.emojiRecent = JSON.stringify(list);
            }
        } catch (e) {}
    }
    function copyEmojiText(ch) {
        if (!ch) return;
        root._recordRecentEmoji(ch);
        emojiTools.act("emoji_picker", "copy_text", JSON.stringify({ text: String(ch) }));
    }
    function copyEmojiPng(path, title) {
        if (!path) return;
        emojiTools.act("emoji_picker", "copy_png", JSON.stringify({ path: String(path), title: String(title || "") }));
    }
    function copyEmojiGif(gifId, accent, title) {
        emojiTools.act("emoji_picker", "copy_gif", JSON.stringify({ id: String(gifId || "party"), accent: String(accent || "#f0c36d"), title: String(title || "") }));
    }
    property string launcherSeed: ""
    property bool launcherEnterPending: false
    property int launcherFocusRequest: 0
    property double lastLauncherOpen: 0
    function openLauncher() {
        const now = Date.now();
        if (now - root.lastLauncherOpen < 350) return;
        root.lastLauncherOpen = now;
        // Meta while the island is open (any tab: home, notifications, search, settings…) or still opening/closing
        // closes it, like Kickoff. Only a closed island opens on Meta.
        if (islandWindow.islandOpen) {
            root.launcherSeed = "";
            root.launcherEnterPending = false;
            root.closeIsland();
            return;
        }
        root.restoreGestureStage = root.gestureStage;
        root.launcherSeed = "";
        root.launcherEnterPending = false;
        // Keep the closed geometry while opening; resetting it here also moved the return anchor.
        root.activeTab = -1;
        root.metaOpened = true;
        islandWindow.openIsland();
        islandWindow.takeKeyboard();
    }
    property double lastTabStepShortcut: 0
    function stepTabFromShortcut(delta) {
        const now = Date.now();
        if (now - root.lastTabStepShortcut < 70) return;
        root.lastTabStepShortcut = now;
        const step = Number(delta) < 0 ? -1 : 1;
        if (islandWindow.alertOnly && (root.hasAlert || islandWindow.visible)) {
            root.dismissAlert();
        }
        if (!(islandWindow.visible && !islandWindow.passive && islandWindow.islandOpen)) {
            root.restoreGestureStage = root.gestureStage;
            root.launcherSeed = "";
            root.launcherEnterPending = false;
            root.activeTab = -1;
            root.controlCenterExpanded = true;
            root.metaOpened = true;
            islandWindow.openIsland();
            islandWindow.takeKeyboard();
            Qt.callLater(function() {
                if (islandWindow.visible && !islandWindow.passive) {
                    root.stepControlCenterGroup(step, true);
                }
            });
            return;
        }
        root.controlCenterExpanded = true;
        root.stepControlCenterGroup(step, true);
    }
    onIslandVisibleChanged: {
        if (islandVisible) {
            gameHoldReleaseTimer.stop();
            if (gameContextActive) gameContextHoldWhileOpen = true;
        } else {
            if (gameContextHoldWhileOpen) gameHoldReleaseTimer.restart();
            if (!islandWindow.remapping) { root.restoreClosedMode(); root.gestureOpened = false; root.metaOpened = false; root.launcherSeed = ""; root.launcherEnterPending = false; }
        }
    }
    readonly property string launcherRequest: String(setting("launcherRequest","") || "")
    // The value already stored when the applet loads is an old request, not a key press.
    property bool launcherRequestArmed: false
    property string launcherRequestSeen: ""
    // The request is a millisecond timestamp. Only a newer one opens the search: the settings dialog's Apply
    // can write back the older value it loaded, and that must not open the island.
    onLauncherRequestChanged: {
        const stamp = Number(root.launcherRequest);
        if (!root.launcherRequestArmed || !(stamp > (Number(root.launcherRequestSeen) || 0))) return;
        root.launcherRequestSeen = root.launcherRequest;
        root.openLauncher();
    }
    readonly property string emojiRequest: String(setting("emojiRequest", "") || "")
    property bool emojiRequestArmed: false
    property string emojiRequestSeen: ""
    onEmojiRequestChanged: {
        const raw = root.emojiRequest;
        if (!root.emojiRequestArmed || !raw || raw === root.emojiRequestSeen) return;
        root.emojiRequestSeen = raw;
        const parts = raw.split(":");
        const cx = parts.length >= 2 ? Number(parts[1]) : -1;
        const cy = parts.length >= 3 ? Number(parts[2]) : -1;
        root.openEmojiPicker(cx, cy);
    }
    readonly property string gestureRequest: String(setting("gestureRequest","") || "")
    property bool gestureRequestArmed: false
    property string gestureRequestSeen: ""
    property double lastGestureStep: 0
    function dismissAlert() {
        alertTimer.stop();
        root.hasAlert = false;
        if (islandWindow.alertOnly) islandWindow.closeIsland();
    }
    // Three-finger vertical touchpad swipe state machine:
    // Stage 2 (hidden) <-> Stage 1 (top-edge attached thin notch showing crisp clock without seconds) <-> Stage 0 (normal closed pill) <-> open (Home menu, no keyboard focus steal).
    // When in a media window (mediaFocusedHud), swipe up first transitions to normal closed mode (showing clock+weather+media title).
    // When a notification banner is active, swipe up dismisses only that banner (preserving archive history).
    // Top of the panel pill on its screen, measured (not guessed) so the notch animation starts exactly where
    // the pill is drawn. Updated whenever a gesture starts while the pill is shown.
    property real pillScreenTop: 8
    property real pillScreenCenter: -1
    function measurePillTop() {
        try {
            if (typeof contextBackend === "undefined" || !contextBackend || typeof mediaContextWindow === "undefined" || !mediaContextWindow) return;
            const compact = root.compactRepresentationItem;
            if (!compact || root.gestureStage !== 0 || root.islandVisible || contextBackend.fullscreen || mediaContextWindow.pillMorphing) return;
            if (typeof compact.bodyGlobalRect !== "function") return;
            const rect = compact.bodyGlobalRect();
            const screen = mediaContextWindow.screenRect;
            const top = Math.round(rect.y - screen.y);
            const rawCenter = Math.round(rect.x + rect.width / 2 - screen.x);
            const screenMid = Math.round(screen.width / 2);
            const center = screen.width > 0 && Math.abs(rawCenter - screenMid) <= 24 ? screenMid : rawCenter;
            if (top >= 0 && top < 120 && Math.abs(top - root.pillScreenTop) >= 1) root.pillScreenTop = top;
            if (screen.width > 0 && center > 0 && center < screen.width && (root.pillScreenCenter < 0 || Math.abs(center - root.pillScreenCenter) >= 1)) root.pillScreenCenter = center;
        } catch (e) { console.warn("Island anchor measurement:", e); }
    }
    property var pillTopMeasureTimer: Timer {
        interval: 250; repeat: true; running: typeof contextBackend !== "undefined" && contextBackend && !contextBackend.fullscreen && !root.islandVisible
        triggeredOnStart: true
        onTriggered: root.measurePillTop()
    }
    function gestureStep(direction) {
        if (!root.setting("touchpadGesturesEnabled", true)) return false;
        root.measurePillTop();
        const dir = String(direction || "").toLowerCase();
        // Left / right: only while the island menu is open, step through its pages
        // (home → sound → weather → calendar → notifications → clipboard), wrapping around.
        if (dir === "left" || dir === "right") {
            // Closed pill: switch between quiet context, normal pill, and media HUD views.
            if (!(islandWindow.visible && !islandWindow.passive)) {
                if (root.gestureStage !== 0 || root.gestureMinimized === true) return false;
                const prof = String((typeof contextBackend !== "undefined" && contextBackend) ? contextBackend.profile || "" : "");
                const isGame = prof === "game" || root.gameContextActive === true;
                const quietContext = prof === "study" || (isGame && !root.isPlaying);
                const studyAllowed = root.setting("contextStudyEnabled", true);
                const quietToggleable = quietContext || (studyAllowed && !isGame);
                if (!isGame && !(studyAllowed && root.setting("contextStudyManual", false)) && root.meetingDetected === true && root.setting("contextMeetingEnabled", true)) {
                    const stages = ["meeting", "study", "normal"];
                    let idx = stages.indexOf(root.meetingFaceMode);
                    if (idx < 0) idx = 0;
                    root.meetingFaceMode = stages[(idx + (dir === "right" ? 1 : -1) + stages.length) % stages.length];
                    return true;
                }
                if (root.mediaPill === true) {
                    const wantRight = dir === "right";
                    const hudNow = root.inMediaWindow === true ? !root.mediaFocusOverride : (root.mediaHudOutside === true);
                    const setHud = function(focused) {
                        if (root.inMediaWindow === true) root.mediaFocusOverride = !focused;
                        else root.mediaHudOutside = focused;
                    };
                    if (isGame) {
                        // 4-step cycle: Full Media <-> Focused Media <-> Game + Compact Media <-> Pure Game Mode (no media)
                        if (root.gamePureMode) {
                            root.gamePureMode = false;
                            root.gameCompactMediaMode = wantRight ? false : true;
                            if (wantRight) setHud(false);
                            return true;
                        }
                        if (root.gameCompactMediaMode) {
                            root.gameCompactMediaMode = false;
                            if (wantRight) {
                                root.gamePureMode = true;
                            } else {
                                setHud(true);
                            }
                            return true;
                        }
                        if (wantRight) {
                            if (!hudNow) setHud(true);
                            else root.gameCompactMediaMode = true;
                        } else {
                            if (hudNow) setHud(false);
                            else root.gamePureMode = true;
                        }
                        return true;
                    }
                    if (!quietToggleable) {
                        setHud(!hudNow);
                        return true;
                    }
                    const setQuiet = function(quiet) {
                        if (quietContext) root.contextOverride = !quiet;
                        else root.manualQuietOverride = quiet;
                    };
                    if (root.compactQuiet === true) {
                        setHud(!wantRight);
                        setQuiet(false);
                        return true;
                    }
                    if (wantRight ? !hudNow : hudNow) {
                        setHud(wantRight);
                        return true;
                    }
                    setQuiet(true);
                    return true;
                }
                if (quietContext) { root.contextOverride = !root.contextOverride; return true; }
                if (prof === "normal" && studyAllowed) { root.manualQuietOverride = !root.manualQuietOverride; return true; }
                return false;
            }
            if (islandWindow.visible && !islandWindow.passive && root.controlCenterExpanded === true) {
                root.stepControlCenterGroup(dir === "right" ? 1 : -1);
                return true;
            }
            const gamePages = (root.hasMedia === true && root.setting("showMedia", true)) ? [-1, 10, 0, 2, 3, 4, 1, 8] : [-1, 10, 2, 3, 4, 1, 8];
            const pages = root.gameContextActive ? gamePages : [-1, 2, 3, 4, 1, 8];
            let i = pages.indexOf(root.activeTab);
            if (i < 0) i = 0;
            root.activeTab = pages[(i + (dir === "right" ? 1 : -1) + pages.length) % pages.length];
            return true;
        }
        if (dir !== "up" && dir !== "down") return false;
        if (dir === "up") {
            if (root.hasAlert || (islandWindow.visible && islandWindow.alertOnly)) {
                root.markCurrentAlertRead();
                root.dismissAlert();
                return true;
            }
            if (islandWindow.visible && !islandWindow.passive && root.controlCenterCustomize === true) {
                root.controlCenterCustomize = false;
                return true;
            }
            if (islandWindow.visible && !islandWindow.passive) {
                root.closeIsland();
                return true;
            }
            if (root.gameHudSplitActive && !root.gameHudHidden && root.gestureStage === 0 && !root.gestureMinimized) {
                root.gameHudHidden = true;
                return true;
            }
            // (User: no "back to the normal pill" step in the media window; swipe up goes straight to the notch.)
            if (root.gestureStage === 0 && !root.gestureMinimized) {
                root.gestureStage = 1;
                root.gestureMinimized = true;
                return true;
            }
            if (root.gestureStage === 1 || (root.gestureMinimized && root.gestureStage < 2)) {
                root.gestureStage = 2;
                root.gestureMinimized = true;
                return true;
            }
            return false;
        }
        // When open, swipe down launches the main Control Center / Media app (or exits customize mode first).
        if (islandWindow.visible && !islandWindow.passive && islandWindow.islandOpen) {
            root.controlCenterExpanded = true;
            if (root.controlCenterCustomize === true) {
                root.controlCenterCustomize = false;
                return true;
            }
            root.triggerControlCenterDetach();
            return true;
        }
        // dir === "down"
        if (root.gestureStage >= 2) {
            root.gestureStage = 1;
            root.gestureMinimized = true;
            return true;
        }
        if (root.gestureStage === 1 || root.gestureMinimized) {
            root.gestureStage = 0;
            root.gestureMinimized = false;
            return true;
        }
        if (root.gameHudSplitActive && root.gameHudHidden) {
            root.gameHudHidden = false;
            return true;
        }
        if (!(islandWindow.visible && !islandWindow.passive && islandWindow.islandOpen)) {
            if (root.setting("returnHome", true)) root.activeTab = root.defaultOpenTab !== undefined ? root.defaultOpenTab : -1;
            root.openIsland(true);
            Qt.callLater(islandWindow.takeKeyboard);
            return true;
        }
        root.controlCenterExpanded = true;
        return true;
    }
    onGestureRequestChanged: {
        if (!root.gestureRequestArmed || !root.gestureRequest) return;
        const parts = root.gestureRequest.split(":");
        if (parts.length !== 2) return;
        const stamp = Number(parts[0]);
        const dir = parts[1];
        const prevStamp = Number(String(root.gestureRequestSeen || "").split(":")[0]) || 0;
        if (!(stamp > prevStamp)) return;
        root.gestureRequestSeen = root.gestureRequest;
        const now = Date.now();
        if (now - root.lastGestureStep < 180) return;
        root.lastGestureStep = now;
        root.gestureStep(dir);
    }
    PeripheralMonitor {rootItem:root}
    Loader { id: powerControlsLoader; source: Qt.resolvedUrl("PowerControls.qml") }
    // null when Plasma's battery module is unavailable; the island then falls back to its helper.
    readonly property var powerControls: powerControlsLoader.item
    // Same source as the home battery tile (HomeView.activeProfile): Plasma's control while power-profiles-daemon
    // answers there, otherwise the last profile the helper read (HomeView writes helperPowerProfile).
    readonly property bool plasmaPowerReady: !!powerControls && powerControls.profiles.isPowerProfileDaemonInstalled === true
        && !!powerControls.profiles.profiles && powerControls.profiles.profiles.length > 0
    property string helperPowerProfile: ""
    readonly property bool powerSaver: plasmaPowerReady ? powerControls.profiles.activeProfile === "power-saver" : helperPowerProfile === "power-saver"
    readonly property string compactPowerProfile: plasmaPowerReady ? powerControls.profiles.activeProfile : helperPowerProfile
    readonly property string compactPowerIcon: compactPowerProfile === "performance" ? "performance" : (compactPowerProfile === "power-saver" || compactPowerProfile === "quiet") ? "leaf" : ""

    property string mediaDetailMode: "lyrics"
    MediaExtrasBackend { id: mediaExtrasBackend; player: root.currentPlayer }
    readonly property var mediaExtras: mediaExtrasBackend
    TimerBackend { id: timerBackend; onFinished: root.triggerAlert("Zamanlayıcı", "Süre doldu.", "alarm-clock") }
    readonly property var timer: timerBackend
    Native.LinuxTools { id: linuxTools; helper: Qt.resolvedUrl("../code/linux_tools.py") }
    readonly property var tools: linuxTools
    // Wi-Fi / Bluetooth radios: own helper instance so the shared tools backend (ToolsView) is never blocked.
    // Contract: read "toggles" -> {wifi,bluetooth}; act "toggle" "set" {"target","state"}.
    Native.LinuxTools { id: radioTools; helper: Qt.resolvedUrl("../code/linux_tools.py") }
    // radioState holds only values the helper actually read: a key is present only when it is a boolean.
    // A radio the helper could not read (null) is left out, so its tile shows "durum okunamadı".
    property var radioState: ({})
    // Requested states not sent yet, one slot per radio (last write wins). Drained when the helper is free.
    property var radioQueue: ({})
    // Radio whose set command is running now ("" when none).
    property string radioPending: ""
    // Error text per radio; one radio's error never shows on the other tile.
    property var radioErrors: ({ wifi: "", bluetooth: "" })
    // Display names from the same read: connected SSID and Bluetooth device ("" when none or unknown).
    property var radioNames: ({ wifi: "", bluetooth: "" })
    // Extra panel height a home pop-up menu asks for while it is open.
    property real homeMenuExtra: 0
    // A connected Ethernet link, from the same read ("" name when the profile has none).
    property bool wiredConnected: false
    property string wiredName: ""
    // Radio whose act error must survive the one read that follows the act.
    property string radioKeepError: ""
    // A user asked for a read while the helper was busy; run it once the helper is free.
    property bool radioReadWanted: false
    readonly property var radioTargets: ["wifi", "bluetooth"]
    function radioKnown(target) { return typeof radioState[target] === "boolean"; }
    function setRadioError(target, text) {
        if ((radioErrors[target] || "") === text) return;
        const next = Object.assign({}, radioErrors); next[target] = text; radioErrors = next;
    }
    // The 8 s poll passes nothing and is skipped while busy; a click on an unknown tile passes true.
    function refreshRadios(wanted) {
        if (radioTools.busy) { if (wanted) radioReadWanted = true; return; }
        radioTools.refresh("toggles");
    }
    function setRadio(target, enable) {
        if (radioTargets.indexOf(target) < 0 || typeof enable !== "boolean") return;
        // Never send on/off for a radio whose state is unknown; read it again instead.
        if (!radioKnown(target)) { refreshRadios(true); return; }
        const next = Object.assign({}, radioQueue); next[target] = enable; radioQueue = next;
        radioDrain();
    }
    // Sends one queued command, or the wanted read, when the helper is idle.
    function radioDrain() {
        if (radioTools.busy || radioPending) return;
        while (Object.keys(radioQueue).length) {
            const target = Object.keys(radioQueue)[0];
            const enable = radioQueue[target];
            const rest = Object.assign({}, radioQueue); delete rest[target]; radioQueue = rest;
            // The read that ran while this click waited may have lost the radio; do not act blind.
            if (!radioKnown(target)) { setRadioError(target, "Durum okunamadı; istek gönderilmedi."); continue; }
            radioPending = target;
            radioTools.act("toggle", "set", JSON.stringify({ target: target, state: enable ? "on" : "off" }));
            return;
        }
        if (radioReadWanted) { radioReadWanted = false; radioTools.refresh("toggles"); }
    }
    Connections {
        target: radioTools
        function onChanged() {
            if (radioTools.busy) return;
            const failure = radioTools.error || "";
            if (root.radioPending) {
                // The set command finished. tools.h follows it with refresh("toggle"); read the real
                // state now (that one is then dropped as busy). Queued clicks go after this read.
                const target = root.radioPending;
                root.radioPending = "";
                if (failure) root.setRadioError(target, failure);
                root.radioKeepError = failure ? target : "";
                root.radioReadWanted = false;
                radioTools.refresh("toggles");
                return;
            }
            if (failure) {
                // The helper raises only when neither radio can be read (or its reply is broken).
                // Both are unknown now; never re-apply the stale data map.
                root.radioState = ({});
                root.radioNames = ({ wifi: "", bluetooth: "" });
                for (const target of root.radioTargets) {
                    if (root.radioKeepError !== target) root.setRadioError(target, failure);
                }
            } else {
                const data = radioTools.data || {};
                if (data.kind === "toggles" || data.kind === "toggle") {
                    const next = {};
                    const reasons = data.errors || {};
                    for (const target of root.radioTargets) {
                        if (typeof data[target] === "boolean") {
                            next[target] = data[target];
                            if (root.radioKeepError !== target) root.setRadioError(target, "");
                        } else if (root.radioKeepError !== target) {
                            root.setRadioError(target, String(reasons[target] || "Durum okunamadı."));
                        }
                    }
                    root.radioState = next;
                    root.radioNames = ({ wifi: next.wifi === true ? String(data.wifiName || "") : "",
                                         bluetooth: next.bluetooth === true ? String(data.bluetoothName || "") : "" });
                    root.wiredConnected = data.wired === true;
                    root.wiredName = String(data.wiredName || "");
                }
            }
            root.radioKeepError = "";
            root.radioDrain();
        }
    }
    // Persistent Wi-Fi & Bluetooth menu caches kept warm from startup in the background so hovering never waits 10s.
    Native.LinuxTools { id: netMenuTools; helper: Qt.resolvedUrl("../code/linux_tools.py") }
    Native.LinuxTools { id: btMenuTools; helper: Qt.resolvedUrl("../code/linux_tools.py") }
    readonly property var netTools: netMenuTools
    readonly property var btTools: btMenuTools
    function refreshConnectivityMenus() {
        if (!netMenuTools.busy) netMenuTools.refresh("netmenu");
        if (!btMenuTools.busy) btMenuTools.refresh("btmenu");
    }
    onRadioStateChanged: refreshConnectivityMenus()
    Timer {
        interval: root.islandVisible ? 25000 : 60000
        repeat: true
        running: true
        onTriggered: root.refreshConnectivityMenus()
    }
    Native.ScreenPower { id: screenPowerBackend }
    readonly property var screenPower: screenPowerBackend
    Native.SystemIndicators {
        id: systemIndicators
        routeOsd: root.setting("showIndicators", false) || root.setting("compactOsd", true)
        onIndicator: (icon, label, value, maximum) => { root.lastOsdAt = Date.now(); root.showIndicator(icon,label,value,maximum); }
    }
    property bool indicatorActive: false
    property string indicatorIcon: "audio-volume-high"
    property string indicatorLabel: "Ses"
    property int indicatorValue: 0
    property int indicatorMaximum: 100
    property bool compactOsdActive: false
    property string compactOsdIcon: "audio-volume-high"
    property string compactOsdLabel: ""
    property int compactOsdValue: -1
    property int compactOsdMaximum: 100
    property bool lockIndicatorActive: false
    property string lockIndicatorKind: "caps"
    property bool lockIndicatorOn: false
    property string lockIndicatorLabel: ""
    function showIndicator(icon,label,value,maximum) {
        const inIsland = setting("showIndicators", false);
        const compactOsd = setting("compactOsd", true);
        if (!inIsland && !compactOsd) return;
        const ic = String(icon || "").toLowerCase();
        const lb = String(label || "");
        const low = lb.toLowerCase();
        const isCaps = ic.indexOf("caps") >= 0 || low.indexOf("caps lock") >= 0 || low.indexOf("büyük harf") >= 0 || low.indexOf("buyuk harf") >= 0;
        const isNum = ic.indexOf("num-lock") >= 0 || ic.indexOf("input-num") >= 0 || low.indexOf("num lock") >= 0 || low.indexOf("sayı kilidi") >= 0 || low.indexOf("sayi kilidi") >= 0;
        if (isCaps || isNum) {
            if (!setting("indicatorCaps", true)) return;
            const iconOff = /-off\b|disabled|inactive/.test(ic);
            const iconOn = !iconOff && (/-on\b|enabled|active/.test(ic));
            const offMatch = iconOff || low.indexOf("kapal") >= 0 || /\boff\b/.test(low) || low.indexOf("disabled") >= 0 || low.indexOf("unlock") >= 0;
            const onMatch = !offMatch && (
                iconOn
                || low.indexOf("a\u00e7\u0131k") >= 0
                || low.indexOf("a\u00e7ik") >= 0
                || low.indexOf("acik") >= 0
                || low.indexOf("ac\u0131k") >= 0
                || /\bon\b/.test(low)
                || low.indexOf("active") >= 0
                || low.indexOf("enabled") >= 0
            );
            lockIndicatorKind = isNum ? "num" : "caps";
            lockIndicatorOn = onMatch;
            lockIndicatorLabel = lb;
            lockIndicatorActive = true;
            lockIndicatorTimer.restart();
            return;
        }
        const isCamera = ic === "video" || ic.indexOf("camera") >= 0;
        const key=isCamera ? "" : lb.indexOf("Fan")===0 ? "indicatorFan" : lb.indexOf("Aura")===0 ? "indicatorAura"
            : ic.indexOf("microphone")>=0 ? "indicatorMicrophone" : ic.indexOf("keyboard")>=0 ? "indicatorKeyboard"
            : ic.indexOf("brightness")>=0 ? "indicatorBrightness" : "indicatorVolume";
        if(inIsland && key !== "" && !setting(key,true))return;
        if (!inIsland) {
            compactOsdIcon = icon;
            compactOsdLabel = label;
            compactOsdValue = value;
            compactOsdMaximum = maximum;
            compactOsdActive = true;
            compactOsdTimer.restart();
            return;
        }
        compactOsdActive = false;
        // The opened island already shows the change (its own sliders and tiles), and a notification banner is
        // on screen in its own window: neither gets a second bar on top of it.
        if(islandWindow.visible)return;
        // No separate OSD bar: the change is shown inside the closed pill (DynamicPill "indicator" mode, the pill
        // widens for it) and the pill goes back to normal when indicatorTimer ends.
        indicatorIcon=icon;indicatorLabel=label;indicatorValue=value;indicatorMaximum=maximum;
        indicatorActive=true;indicatorTimer.restart();
    }
    Timer { id: indicatorTimer; interval: root.setting("indicatorDuration",1800); onTriggered: root.indicatorActive=false }
    Timer { id: compactOsdTimer; interval: Math.min(2400, Math.max(900, root.setting("indicatorDuration",1500))); onTriggered: root.compactOsdActive=false }
    Timer { id: lockIndicatorTimer; interval: 420; onTriggered: root.lockIndicatorActive=false }
    IslandWindow { id: islandWindow; rootItem: root }
    // Indicators (volume, brightness…) slide out under the pill in their own small capsule.
    IndicatorPopup { id: indicatorPopup; rootItem: root }
    CompactOsdPopup { id: compactOsdPopup; rootItem: root }
    Loader {
        id: emojiPickerLoader
        active: root.emojiPickerOpen
        sourceComponent: Component {
            EmojiPickerPopup { rootItem: root }
        }
    }
    LockIndicatorPopup { id: lockIndicatorPopup; rootItem: root }
    ScreenSharePreview { id: screenSharePreview; rootItem: root }
    onExpandedChanged: function(value) {
        if (value) {
            root.expanded = false;
            // Plasma 6.8 still sets `expanded` right after the global shortcut (Meta+V) even with
            // activationTogglesExpanded false; toggle() would then send the island home (returnHome).
            // The shortcut's own handler (onActivated) already opened the Pano tab.
            if (Date.now() - root.lastActivation < 800 || Date.now() - root.lastLauncherOpen < 800) return;
            islandWindow.toggle();
        }
    }

    Loader {
        id: notificationRouting
        source: Qt.resolvedUrl("NotificationRouting.qml")
    }

    // Weather Data
    property string weatherCity: I18n.t(root, "common.loading")
    property string weatherTemp: "--°"
    property string weatherDesc: I18n.t(root, "common.loading")
    property string weatherIcon: "weather-clouds"
    property string weatherApparent: "--°"
    property string weatherMinMax: "--° / --°"
    property string weatherHumidity: "--%"
    property string weatherWind: "-- km/h"
    property int weatherPrecipProb: -1
    property var forecastList: []
    property var _weatherRawData: null
    property var weatherGeoCache: ({ mode: "", lat: 0, lon: 0, city: "", ts: 0 })
    property int _weatherReqId: 0
    Timer {
        id: weatherConfigDebounce
        interval: 350
        repeat: false
        onTriggered: root.fetchWeather(true)
    }

    // Zaman Verileri
    property string dateString: ""
    property string timeString: ""
    property string shortTimeString: Qt.formatTime(new Date(), "HH:mm")
    // Seconds shown next to the clock in the closed pill (set by updateClock; was never declared).
    property string secondString: Qt.formatTime(new Date(), "ss")

    // MPRIS Medya Durumu
    Mpris.Mpris2Model {
        id: mprisModel
    }

    PlayerSelection {
        id: playerSelection
        model: mprisModel
        fallback: mprisModel.currentPlayer
        playingStatus: Mpris.PlaybackStatus.Playing
    }
    readonly property var currentPlayer: playerSelection.player
    // Pausing leaves the closed pill immediately; real paused media stays accessible inside HomeView / MediaView,
    // while stopped/empty MPRIS stubs (e.g. idle Chrome/Claude Electron windows) do not show up as media.
    readonly property bool hasMedia: {
        if (!currentPlayer) return false;
        const st = currentPlayer.playbackStatus;
        if (st === Mpris.PlaybackStatus.Playing) return true;
        if (st === Mpris.PlaybackStatus.Paused) {
            return String(currentPlayer.track || "").trim() !== ""
                || currentPlayer.canPlay === true
                || currentPlayer.canPause === true;
        }
        return false;
    }
    readonly property bool rawIsPlaying: currentPlayer ? (currentPlayer.playbackStatus === Mpris.PlaybackStatus.Playing) : false
    onHasMediaChanged: {
        if (!hasMedia) {
            gameCompactMediaMode = false;
            gamePureMode = false;
            if (activeTab === 0) activeTab = -1;
        }
    }
    readonly property bool isPlaying: rawIsPlaying
    readonly property string mediaIdentityKey: currentPlayer ? String(currentPlayer.track || "") + "|" + String(currentPlayer.artist || "") : ""
    property double fallbackMediaLengthUs: 0
    property bool fallbackMediaIsLive: false
    property bool mediaMetaPending: false
    property bool mediaMetaQueued: false
    property bool positionQueued: false
    property string fallbackMediaKey: ""
    property string fallbackArtUrl: ""
    onMediaIdentityKeyChanged: {
        fallbackMediaLengthUs = 0;
        fallbackMediaIsLive = false;
        fallbackMediaKey = mediaIdentityKey;
        if (!currentPlayer || !currentPlayer.artUrl) fallbackArtUrl = "";
        if (mediaIdentityKey !== "" && mediaIdentityKey !== "|") {
            mediaMetaPending = true;
            if (mediaMetaTools.busy) mediaMetaQueued = true;
            else mediaMetaTools.refresh("media_meta");
        } else {
            mediaMetaPending = false;
            mediaMetaQueued = false;
        }
    }
    readonly property string effectiveArtUrl: (currentPlayer && currentPlayer.artUrl) ? String(currentPlayer.artUrl) : fallbackArtUrl
    // A live stream's length is 0, negative or an overflowed huge value: anything outside 0..48 h counts as unknown.
    readonly property bool mediaIsLive: MediaStatus.isLiveTitle(currentPlayer ? currentPlayer.track : "") || fallbackMediaIsLive
    readonly property double mediaLengthUs: root.mediaIsLive ? 0 : (currentPlayer && currentPlayer.length > 0 && currentPlayer.length < 172800000000) ? currentPlayer.length : (fallbackMediaLengthUs > 0 && fallbackMediaLengthUs < 172800000000 ? fallbackMediaLengthUs : 0)
    MediaPosition {
        id: positionClock
        key: root.currentPlayer ? String(root.currentPlayer.track || "") + "|" + String(root.currentPlayer.artist || "") : ""
        playing: root.rawIsPlaying
        rate: root.currentPlayer && Number(root.currentPlayer.rate) > 0 ? Number(root.currentPlayer.rate) : 1.0
    }
    readonly property bool mediaPositionKnown: positionClock.known
    readonly property bool mediaPositionEstimated: !positionClock.known && positionClock.unsupportedSeen && positionClock.hasAnchor && root.mediaLengthUs > 0
    readonly property double mediaPositionUs: positionClock.known
        ? positionClock.positionUs
        : (mediaPositionEstimated ? Math.min(root.mediaLengthUs, positionClock.estimatedPositionUs) : 0)
    function seekMediaPosition(us) { positionClock.seekTo(us); }
    function applyTimelineSample(sampleKey, sample) {
        if (!sample) return;
        const rate = (typeof sample.rate === "number" && Number.isFinite(sample.rate) && sample.rate > 0) ? Number(sample.rate) : undefined;
        const seekTs = (typeof sample.seekTs === "number" && Number.isFinite(sample.seekTs) && sample.seekTs > 0) ? Number(sample.seekTs) : undefined;
        positionClock.acceptTimeline(sampleKey, Number(sample.positionUs), sample.positionKnown !== false, rate, seekTs);
    }
    Native.LinuxTools {
        id: positionReader
        helper: Qt.resolvedUrl("../code/linux_tools.py")
        onChanged: {
            if (busy) return;
            if (!error && data && data.kind === "media_position" && root.currentPlayer) {
                const title = String(root.currentPlayer.track || "");
                const artist = String(root.currentPlayer.artist || "");
                let matches = (data.players || []).filter(p => p.title === title && p.artist === artist);
                if (!matches.length) matches = (data.players || []).filter(p => p.title === title);
                if (matches.length === 1) root.applyTimelineSample(title + "|" + artist, matches[0]);
            }
            if (root.positionQueued && root.hasMedia) {
                root.positionQueued = false;
                refresh("media_position");
            }
        }
    }
    Timer {
        interval: root.rawIsPlaying ? 750 : 1500; repeat: true; triggeredOnStart: true; running: root.hasMedia
        onTriggered: if (!positionReader.busy) positionReader.refresh("media_position")
    }
    Connections {
        target: positionClock
        function onKeyChanged() {
            if (!positionReader.busy) positionReader.refresh("media_position");
            else root.positionQueued = true;
        }
    }
    function formatMediaTime(us) {
        const totalSec = Math.max(0, Math.floor((Number(us) || 0) / 1000000));
        const hrs = Math.floor(totalSec / 3600);
        const mins = Math.floor((totalSec % 3600) / 60);
        const secs = totalSec % 60;
        const secStr = (secs < 10 ? "0" : "") + secs;
        if (hrs > 0) {
            return hrs + ":" + (mins < 10 ? "0" : "") + mins + ":" + secStr;
        }
        return mins + ":" + secStr;
    }
    Native.LinuxTools {
        id: mediaMetaTools
        helper: Qt.resolvedUrl("../code/linux_tools.py")
        onChanged: {
            if (busy) return;
            if (!error && data) {
                if (data.kind === "media_meta") {
                    const expectedTitle = root.currentPlayer ? String(root.currentPlayer.track || "") : "";
                    const replyTitle = String(data.title || "");
                    if (!expectedTitle || replyTitle === expectedTitle) {
                        if (typeof data.artUrl === "string") root.fallbackArtUrl = data.artUrl;
                        if (Number(data.lengthUs) > 0) root.fallbackMediaLengthUs = Number(data.lengthUs);
                        root.fallbackMediaIsLive = (data.isLive === true);
                        if (root.currentPlayer && expectedTitle !== "" && typeof data.positionUs === "number" && data.positionUs >= 0
                            && (!positionClock.known || (typeof data.seekTs === "number" && Number(data.seekTs) > positionClock.lastSeekTs))) {
                            const artist = String(root.currentPlayer.artist || "");
                            root.applyTimelineSample(expectedTitle + "|" + artist, data);
                        }
                        root.mediaMetaPending = root.mediaMetaQueued;
                    }
                }
            } else if (root.mediaMetaPending) {
                root.mediaMetaPending = root.mediaMetaQueued;
            }
            if (root.mediaMetaQueued && root.hasMedia) {
                root.mediaMetaQueued = false;
                root.mediaMetaPending = true;
                refresh("media_meta");
            }
        }
    }
    Native.LinuxTools {
        id: aiStatusTools
        helper: Qt.resolvedUrl("../code/linux_tools.py")
        onChanged: {
            if (busy || error || !data || data.kind !== "ai_status") return;
            if (typeof data.active === "boolean") {
                root.externalAiActive = data.active;
                root.externalAiAgent = String(data.agent || "");
                root.externalAiState = String(data.state || "");
                root.externalAiLabel = String(data.label || "");
                root.externalAiAgents = AiStatus.normalizeAgents(data);
            }
        }
    }
    Timer {
        id: aiPollTimer
        interval: root.externalAiActive ? 950 : 2800; repeat: true; triggeredOnStart: true
        running: true
        onTriggered: if (!aiStatusTools.busy) aiStatusTools.refresh("ai_status")
    }
    Timer {
        id: mediaProgressTimer
        interval: 1000; repeat: true; triggeredOnStart: true
        running: root.isPlaying && !!root.currentPlayer
        property int tickCount: 0
        onTriggered: {
            if (!root.currentPlayer) return;
            tickCount += 1;
            if (root.currentPlayer.updatePosition) root.currentPlayer.updatePosition();
            const key = root.mediaIdentityKey;
            if (key !== root.fallbackMediaKey) {
                root.fallbackMediaKey = key;
                root.fallbackMediaLengthUs = 0;
                root.fallbackMediaIsLive = false;
                root.mediaMetaPending = true;
                if (mediaMetaTools.busy) root.mediaMetaQueued = true;
                else mediaMetaTools.refresh("media_meta");
            } else if ((!mediaMetaTools.busy && (tickCount % 2 === 0)) || (!(root.currentPlayer.length > 0) && root.fallbackMediaLengthUs <= 0 && !root.mediaMetaPending && !mediaMetaTools.busy)) {
                mediaMetaTools.refresh("media_meta");
            }

        }
    }

    // Bildirim ve Çağrı Durumu
    NotificationManager.Notifications {
        id: notifModel
        showExpired: true
        showDismissed: true
        showNotifications: true
        showJobs: false
        showAddedDuringInhibition: true
        groupMode: NotificationManager.Notifications.GroupDisabled
        limit: 100
    }

    Native.IslandData { id: archive; sourceModel: notifModel }
    readonly property var notificationArchive: archive
    readonly property int notifCount: archive.entries.length
    property var expandedReadIds: ({})
    function markAlertIdRead(id) {
        const key = String(id || "");
        if (!key || expandedReadIds[key]) return;
        const next = Object.assign({}, expandedReadIds);
        next[key] = true;
        expandedReadIds = next;
    }
    readonly property int expandedReadOffset: {
        let n = 0;
        const list = archive.entries || [];
        for (let i = 0; i < list.length; i++) {
            const e = list[i];
            if (e && !e.read && (expandedReadIds[String(e.key || "")] || expandedReadIds[String(e.id || "")])) n++;
        }
        return n;
    }
    readonly property int unreadCount: Math.max(0, archive.unreadCount - expandedReadOffset)
    readonly property var calendarData: archive.calendar
    readonly property bool calendarSatelliteVisible:calendarSatellite.visible && calendarSatellite.presence>.01
    readonly property bool calendarPopupOpening:islandWindow.islandOpen || islandWindow.calendarGateRunning
    readonly property bool calendarBlockedByPopup: (islandWindow.visible && !(islandWindow.passive && islandWindow.detachedAlert && !gameContextActive)) || (indicatorActive && !isPlaying && !gameContextActive && !gestureMinimized)
    readonly property rect closedPillScreenRect: mediaContextWindow.ready && mediaContextWindow.visible && mediaContextWindow.fullPillOverlay
        ? mediaContextWindow.bodyScreenRect : Qt.rect(0, 0, 0, 0)
    property double calendarFocusStart:0
    property string calendarSelectedEventId:""
    property int calendarSelectionRequest:0
    function openCalendarEvent(event) {
        if(!event)return;
        calendarFocusStart=Number(event.start);
        calendarSelectedEventId=String(event.id || "");
        calendarSelectionRequest+=1;
        root.openTab(4);
    }
    UpcomingEvent { id:upcomingEvent;calendarData:root.calendarData;enabled:root.setting("showUpcomingIsland",true) }
    CalendarSatellite {
        id:calendarSatellite;rootItem:root;agenda:upcomingEvent
        anchorRect:mediaContextWindow.bodyScreenRect
        displayRect:mediaContextWindow.screenRect
        anchorReady:mediaContextWindow.ready && mediaContextWindow.visible && !mediaContextWindow.calendarMorphBlocked
    }
    CalendarHoverCard {
        id: calendarHoverCard
        objectName: "calendarHoverCard"
        rootItem: root
        satellite: calendarSatellite
        agenda: upcomingEvent
    }
    GameHudWindow {
        id: gameHudLeft
        rootItem: root
        side: "left"
        screenReady: mediaContextWindow.ready
        screenRect: mediaContextWindow.screenRect
    }
    GameHudWindow {
        id: gameHudRight
        rootItem: root
        side: "right"
        screenReady: mediaContextWindow.ready
        screenRect: mediaContextWindow.screenRect
    }

    // NotificationsView marks read only when it is created; a page kept alive while the island is hidden
    // would never mark again. Mark whenever the Notifications tab is shown on the full island, and when new
    // entries arrive while it is shown. markRead() saves and emits entriesChanged; the unreadCount guard
    // stops that from looping.
    readonly property bool notifShown: islandWindow.islandOpen && activeTab === 1
    onNotifShownChanged: if (notifShown) {
        expandedReadIds = ({});
        notificationArchive.markRead();
        if (!waNotifMediaTools.busy) waNotifMediaTools.query("wa_meta", "{}");
    }
    Connections {
        target: archive
        function onEntriesChanged() {
            if (root.notifShown && archive.unreadCount > 0) {
                root.expandedReadIds = ({});
                archive.markRead();
            }
        }
    }

    // Notifications are not a telephony API; do not infer live calls from old text.
    readonly property bool isCallActive: false
    readonly property bool lowPowerBundleEnabled: setting("lowPowerBundleEnabled", true)
    readonly property bool lowPowerActive: setting("lowPowerActive", false)
    readonly property int lowPowerScreenPercent: Math.max(10, Math.min(80, setting("lowPowerScreenPercent", 30)))
    readonly property string lowPowerStepsJson: String(setting("lowPowerSteps", "{}") || "{}")
    readonly property int lowPowerEnabledCount: LowPower.enabledCount(lowPowerStepsJson)
    function lowPowerStepsMap() { return LowPower.parseSteps(lowPowerStepsJson); }
    function isLowPowerStepOn(stepId) { return LowPower.isStepEnabled(lowPowerStepsJson, stepId); }
    function setLowPowerStep(stepId, enabled) { setSetting("lowPowerSteps", LowPower.setStepJson(lowPowerStepsJson, stepId, enabled)); }
    function resetAllLowPowerSteps() { setSetting("lowPowerSteps", LowPower.allEnabledJson()); }
    readonly property bool glassEnabled: Plasmoid.configuration.glassEnabled && !(lowPowerActive && isLowPowerStepOn("visualEffects"))
    readonly property bool reduceMotion: !Plasmoid.configuration.animationsEnabled || (lowPowerActive && isLowPowerStepOn("visualEffects"))
    property double lastOsdAt: 0
    property int activeTab: -1
    onActiveTabChanged: {
        if (islandWindow && typeof islandWindow.beginTabSwitchGuard === "function") islandWindow.beginTabSwitchGuard(950);
        if (activeTab !== -1) metaOpened = false;
        if (activeTab !== 5 && assistantTerminalOpen) assistantTerminalOpen = false;
        if (activeTab !== 1 && notifWebPreviewUrl !== "") clearNotifWebPreview();
        _trackActiveTabVisit();
    }
    Connections {
        target: assistantBackend
        ignoreUnknownSignals: true
        function onBusyChanged() {
            if (assistantBackend.busy) {
                root.aiSessionPinned = true;
                root.ccRevision += 1;
            }
        }
        function onMessagesChanged() {
            if (!assistantBackend.busy && (!assistantBackend.messages || assistantBackend.messages.length === 0) && root.aiSessionPinned) {
                root.aiSessionPinned = false;
                root.ccRevision += 1;
            }
        }
    }
    property string toolsSection: ""
    readonly property var notifications: notifModel
    readonly property var audio: audioBackend
    AudioBackend { id: audioBackend; routeOsd: root.setting("showIndicators", false)
        // Volume keys send their own OSD with the new value; the sink's change signal can arrive a step behind
        // (100 showed as 95). When an OSD came in the last 400 ms it wins; otherwise read the value once settled.
        onFeedbackRequested: Qt.callLater(function() {
            if (!root.setting("showIndicators", false)) return;
            if (Date.now() - root.lastOsdAt < 400) return;
            root.showIndicator(audioBackend.muted ? "audio-volume-muted" : "audio-volume-high", audioBackend.muted ? (I18n.t(root, "sound.vol") + " · " + I18n.t(root, "sound.muted")) : I18n.t(root, "sound.vol"), audioBackend.muted ? 0 : audioBackend.percent, 100);
        })
    }
    // Server and model: configuredServer, savedModels and janKey are read from the config; only a pick in the
    // island (serverPicked) writes the server and its model back, so an automatic fallback never overwrites them.
    AssistantBackend {
        id: assistantBackend; activeTab: root.activeTab
        fileRoots: String(root.setting("assistantFolders","")).split("\n").map(line => line.trim()).filter(line => line)
        autonomousMode: root.setting("assistantAutonomous",false)
        thinkingMode: root.setting("assistantThinking",false)
        webMode: root.setting("assistantWeb",false)
        browserZoom: Number(root.setting("assistantBrowserZoom", 1.0)) || 1.0
        model: root.setting("assistantModel","qwen3.5:9b")
        configuredServer: String(root.setting("assistantServer","ollama") || "ollama")
        savedModels: root.parseModels(root.setting("assistantServerModels",""))
        janKey: String(root.setting("assistantJanKey","") || "")
        openclawToken: String(root.setting("assistantOpenClawToken","") || "")
        function defaultAssistantFolders() {
            const raw = [
                StandardPaths.writableLocation(StandardPaths.DesktopLocation),
                StandardPaths.writableLocation(StandardPaths.DocumentsLocation),
                StandardPaths.writableLocation(StandardPaths.DownloadLocation)
            ];
            const out = [];
            for (const item of raw) {
                const clean = decodeURIComponent(String(item || "").replace(/^file:\/\//, ""));
                if (clean && out.indexOf(clean) < 0) out.push(clean);
            }
            return out;
        }
        onQuickEnableFoldersRequested: {
            const defaults = defaultAssistantFolders();
            if (defaults.length) root.setSetting("assistantFolders", defaults.join("\n"));
        }
        onAutonomousToggled: function(enabled) {
            root.setSetting("assistantAutonomous", enabled === true);
            if (enabled === true && !String(root.setting("assistantFolders", "")).trim()) {
                const defaults = defaultAssistantFolders();
                if (defaults.length) root.setSetting("assistantFolders", defaults.join("\n"));
            }
        }
        onThinkingToggled: function(enabled) {
            root.setSetting("assistantThinking", enabled === true);
        }
        onWebToggled: function(enabled) {
            root.setSetting("assistantWeb", enabled === true);
        }
        onBrowserZoomChangedExternally: function(z) {
            root.setSetting("assistantBrowserZoom", z);
        }
        onModelChanged: if(model && serverId==="ollama")Plasmoid.configuration.assistantModel=model
        onServerPicked: function(server, model) {
            const next=Object.assign({}, root.parseModels(root.setting("assistantServerModels","")));
            if(model)next[server]=model;
            Plasmoid.configuration.assistantServerModels=JSON.stringify(next);
            Plasmoid.configuration.assistantServer=server;
        }
    }
    function parseModels(text) { try { const value=JSON.parse(String(text || "{}")); return value && typeof value === "object" ? value : {}; } catch (e) { return {}; } }
    readonly property var assistant: assistantBackend
    BrightnessBackend { id: brightnessBackend
        onFeedbackRequested: {
            if (!root.setting("showIndicators", false)) return;
            if (Date.now() - root.lastOsdAt < 400 || islandWindow.visible) return;
            root.showIndicator("video-display-brightness", I18n.t(root, "home.brightness"), percent, 100);
        }
    }
    readonly property var brightness: brightnessBackend
    KeyboardBrightnessBackend { id: keyboardBrightnessBackend
        onFeedbackRequested: {
            if (!root.setting("showIndicators", false)) return;
            if (Date.now() - root.lastOsdAt < 400 || islandWindow.visible) return;
            root.showIndicator("input-keyboard-brightness", I18n.t(root, "home.kb_brightness"), percent, 100);
        }
    }
    readonly property var keyboardBrightness: keyboardBrightnessBackend
    AppBrightnessManager {
        id: appBrightnessManager
        rootItem: root
        screenBackend: brightnessBackend
        keyboardBackend: keyboardBrightnessBackend
        rawState: contextBackend.state
        enabled: root.setting("perAppBrightnessEnabled", true)
        syncScreen: root.setting("perAppBrightnessSyncScreen", true)
        syncKeyboard: root.setting("perAppBrightnessSyncKeyboard", true)
        rawRulesJson: root.setting("perAppBrightnessRules", "{}")
        lowPowerActive: root.lowPowerActive
        lowPowerScreenCap: (root.lowPowerActive && root.isLowPowerStepOn("screenBrightness")) ? root.lowPowerScreenPercent : 100
        lowPowerKillKeyboard: root.lowPowerActive && root.isLowPowerStepOn("keyboardBrightness")
    }
    readonly property var appBrightness: appBrightnessManager
    PrayerBackend {
        id: prayerBackend
        rootItem: root
        reminderEnabled: root.setting("prayerReminderEnabled", true)
        city: String(root.setting("prayerCity", "İstanbul") || "İstanbul")
        latitudeText: String(root.setting("prayerLatitude", "41.0082") || "41.0082")
        longitudeText: String(root.setting("prayerLongitude", "28.9784") || "28.9784")
        approachMinutes: Number(root.setting("prayerApproachMinutes", 20) || 20)
        standbyEnabled: root.setting("prayerStandbyEnabled", true)
        standbyDurationSec: Number(root.setting("prayerStandbyDurationSec", 30) || 30)
        standbyAudio: root.setting("prayerStandbyAudio", true)
        penaltyEnabled: root.setting("prayerPenaltyEnabled", true)
    }
    PrayerStandbyPopup {
        id: prayerStandbyPopup
        rootItem: root
        backend: prayerBackend
    }
    readonly property var prayer: prayerBackend
    readonly property bool prayerEnabled: prayerBackend.reminderEnabled
    readonly property bool prayerPillVisible: prayerBackend.pillVisible && root.compactQuiet !== true && root.gestureMinimized !== true
    readonly property string prayerPillText: prayerBackend.pillText
    readonly property bool prayerDoneVisible: false
    readonly property int prayerOverdueHours: prayerBackend.overdueHours
    readonly property bool prayerStandbyActive: prayerBackend.standbyOpen
    readonly property bool prayerCardActive: false
    function markPrayerDone(key) { prayerBackend.markDone(key); }
    function togglePrayerKey(key) { prayerBackend.togglePrayerKey(key); }
    function previewPrayerStandby() { closeIsland(); prayerBackend.triggerStandbyPreview(); }
    function testPrayerPenalty() { closeIsland(); prayerBackend.triggerPenaltyNow(true); }
    NotificationManager.Settings { id: notificationSettings }
    readonly property bool dnd: NotificationManager.Server.inhibited
        || notificationSettings.notificationsInhibitedByApplication
        || (notificationSettings.notificationsInhibitedUntil.getTime() > Date.now())
    function toggleDnd() {
        if (root.dnd) {
            notificationSettings.revokeApplicationInhibitions();
            notificationSettings.notificationsInhibitedUntil = new Date(0);
            NotificationManager.Server.inhibited = false;
        } else {
            notificationSettings.notificationsInhibitedUntil = new Date(Date.now() + 3600000);
        }
        notificationSettings.save();
    }

    function openTab(tab) {
        gestureMinimized = false;
        metaOpened = false;
        if (islandWindow && typeof islandWindow.beginTabSwitchGuard === "function") islandWindow.beginTabSwitchGuard(950);
        activeTab = tab;
        islandWindow.openIsland();
        if (tab === 5 || tab === 6 || tab === 9) islandWindow.takeKeyboard();
    }

    LivePillState { id: sharedPillState; rootItem: root }
    readonly property var livePillState: sharedPillState

    // Ada Uyarı Banner Durumu (Yeni Bildirim veya Arama Geldiğinde)
    readonly property double appSessionStartMs: Date.now()
    property bool hasAlert: false
    property string alertTitle: ""
    property string alertMessage: ""
    property string alertIcon: ""
    property string alertId: ""
    property string alertDesktopEntry: ""
    property double alertCreatedAt: 0
    property bool alertIsPrivate: false
    property string alertSenderKey: ""
    property var alertStackIds: []
    property var alertStackEntries: []
    property string alertStackedText: ""
    property int alertStackCount: 1
    property bool alertCanReply: false
    property string alertReplyPlaceholder: "Yanıtla…"
    property string alertChatId: ""
    property string alertMsgId: ""
    property string alertQuoteSnippet: ""
    property string alertCustomReplyKind: ""
    property string alertReplyUnsupportedText: ""
    property bool waBridgeConnected: false
    property double _lastWaSoundAtMs: 0
    property var alertActionNames: []
    property var alertActionLabels: []
    property string _liveAlertPicture: ""
    property string _liveAlertAvatar: ""
    property bool _liveAlertHasMedia: false
    property string notifWebPreviewUrl: ""
    function clearAlertMetadata() {
        alertId = "";
        alertDesktopEntry = "";
        alertCreatedAt = 0;
        alertSenderKey = "";
        alertStackIds = [];
        alertStackEntries = [];
        alertStackedText = "";
        alertStackCount = 1;
        alertCanReply = false;
        alertReplyPlaceholder = "Yanıtla…";
        alertChatId = "";
        alertMsgId = "";
        alertQuoteSnippet = "";
        alertCustomReplyKind = "";
        alertReplyUnsupportedText = "";
        alertActionNames = [];
        alertActionLabels = [];
        _liveAlertPicture = "";
        _liveAlertAvatar = "";
        _liveAlertHasMedia = false;
    }
    Native.WebPreviewBridge {
        id: webPreviewEngine
        helper: Qt.resolvedUrl("../code/web_preview.py")
    }
    readonly property var webPreviewBridge: webPreviewEngine
    function openNotificationWebPreview(url) {
        const clean = String(url || "").trim();
        if (!LinkText.isValidWebUrl(clean)) return false;
        if (!root.setting("webPreviewEnabled", true)) {
            Qt.openUrlExternally(clean);
            return true;
        }
        notifWebPreviewUrl = clean;
        if (activeTab !== 1) activeTab = 1;
        webPreviewEngine.openUrl(clean, Math.max(240, expandedWidth - 56), 348);
        if (!islandWindow.visible || islandWindow.passive) islandWindow.openIsland();
        return true;
    }
    function clearNotifWebPreview() {
        notifWebPreviewUrl = "";
        webPreviewEngine.stopPreview();
    }
    property var _waMediaCheckedKeys: ({})
    property var _waMediaPending: null
    property bool _waMediaRetried: false
    Native.LinuxTools { id: waSoundTools; helper: Qt.resolvedUrl("../code/linux_tools.py") }
    Native.LinuxTools { id: waConfigTools; helper: Qt.resolvedUrl("../code/linux_tools.py") }
    Native.LinuxTools {
        id: waReplyTools
        helper: Qt.resolvedUrl("../code/linux_tools.py")
        onChanged: {
            if (busy) return;
            if (error !== "" || (data && data.kind === "wa_reply" && data.ok === false)) {
                const errCode = String(error || (data && data.error) || "");
                const msg = errCode === "bridge_not_running"
                    ? "WhatsApp yanıt köprüsü bağlı değil"
                    : "WhatsApp yanıtı gönderilemedi";
                if (typeof root.showIndicator === "function") root.showIndicator("whatsapp", msg, -1, 100);
            }
        }
    }
    readonly property string waConfigSig: String(Boolean(root.setting("muteWaDefaultSound", true))) + "|" + String(Boolean(root.setting("waBridgeEnabled", true)))
    onWaConfigSigChanged: syncWaBridgeConfig()
    function syncWaBridgeConfig() {
        if (waConfigTools.busy) return;
        waConfigTools.query("wa_config", JSON.stringify({
            muteDefaultSound: Boolean(root.setting("muteWaDefaultSound", true)),
            bridgeEnabled: Boolean(root.setting("waBridgeEnabled", true))
        }));
    }
    function playWhatsAppCustomSound() {
        if (root.dnd) return;
        const mode = Number(root.setting("waCustomSoundMode", 1));
        if (!(mode > 0)) return;
        const now = Date.now();
        if ((now - root._lastWaSoundAtMs) < 1100) return;
        root._lastWaSoundAtMs = now;
        waSoundTools.query("wa_sound", JSON.stringify({
            mode: mode,
            customPath: String(root.setting("waCustomSoundPath", "") || "")
        }));
    }
    function sendWhatsAppReply(chatId, msgId, sender, createdMs, body, text) {
        const clean = String(text || "").trim();
        if (!clean) return false;
        waReplyTools.query("wa_reply", JSON.stringify({
            chatId: String(chatId || ""),
            msgId: String(msgId || ""),
            sender: String(sender || ""),
            createdMs: Number(createdMs || 0),
            body: String(body || ""),
            text: clean
        }));
        return true;
    }
    Native.LinuxTools {
        id: waNotifMediaTools
        helper: Qt.resolvedUrl("../code/linux_tools.py")
        onChanged: {
            if (busy || error !== "") return;
            const res = data || ({});
            if (res.kind !== "wa_meta" && res.kind !== "wa_media") return;
            if (typeof res.bridgeRunning === "boolean") {
                root.waBridgeConnected = res.bridgeRunning;
            }
            const req = root._waMediaPending;
            if (!req) return;
            const matchesCurrent = root.hasAlert && root.alertId === req.id && (!root.alertCreatedAt || Math.abs(root.alertCreatedAt - req.createdMs) <= 5000);
            if (res.kind === "wa_meta" && matchesCurrent) {
                if (res.chatId) root.alertChatId = String(res.chatId);
                if (res.msgId) root.alertMsgId = String(res.msgId);
                if (res.quoteSnippet) root.alertQuoteSnippet = String(res.quoteSnippet);
                if (res.avatar && !root._liveAlertAvatar) root._liveAlertAvatar = String(res.avatar);
                if (res.richBody && (String(res.richBody).length > String(root.alertMessage || "").length || /BEGIN:VCARD/i.test(String(root.alertMessage || "")))) {
                    root.alertMessage = String(res.richBody);
                }
                if (res.canReply === true && root.setting("waBridgeEnabled", true) && !root.alertCanReply) {
                    root.alertCanReply = true;
                    root.alertCustomReplyKind = "wa";
                    root.alertReplyUnsupportedText = "";
                    root.alertReplyPlaceholder = (req.summary ? req.summary + " — alıntılı yanıtla…" : "Alıntılı yanıtla…");
                }
            }
            const pic = String(res.picture || "");
            if (res.hasMediaPreview === true && pic) {
                root._waMediaPending = null;
                waMediaRetryTimer.stop();
                const curMatch = archive.entries.find(e => String(e.id) === req.id && (!req.createdMs || Math.abs(new Date(e.created).getTime() - req.createdMs) <= 5000));
                const origPic = curMatch ? String(curMatch.avatar || curMatch.picture || "") : "";
                archive.setEntryMediaPreview(req.id, req.createdMs, pic);
                if (matchesCurrent) {
                    if (!root._liveAlertAvatar && (res.avatar || (origPic && origPic !== pic))) {
                        root._liveAlertAvatar = String(res.avatar || origPic);
                    }
                    root._liveAlertPicture = pic;
                    root._liveAlertHasMedia = true;
                }
            } else if (!root._waMediaRetried) {
                root._waMediaRetried = true;
                waMediaRetryTimer.restart();
            } else {
                root._waMediaPending = null;
            }
        }
    }
    Timer {
        id: waMediaRetryTimer
        interval: 600
        repeat: false
        onTriggered: {
            const req = root._waMediaPending;
            if (!req || waNotifMediaTools.busy) return;
            waNotifMediaTools.query("wa_meta", JSON.stringify(req));
        }
    }
    function requestWhatsAppMedia(id, createdMs, summary, body) {
        const sid = String(id || "");
        if (!sid) return;
        const ukey = sid + "|" + String(Math.round(createdMs || 0));
        if (_waMediaCheckedKeys[ukey]) return;
        const next = Object.assign({}, _waMediaCheckedKeys);
        const keys = Object.keys(next);
        if (keys.length > 60) delete next[keys[0]];
        next[ukey] = true;
        _waMediaCheckedKeys = next;
        _waMediaRetried = false;
        _waMediaPending = {
            id: sid,
            createdMs: Number(createdMs || 0),
            summary: String(summary || ""),
            body: String(body || "")
        };
        waMediaRetryTimer.stop();
        if (!waNotifMediaTools.busy) {
            waNotifMediaTools.query("wa_meta", JSON.stringify(_waMediaPending));
        } else {
            waMediaRetryTimer.restart();
        }
    }
    function clearAlertState() {
        alertTimer.stop();
        hasAlert = false;
        alertTitle = "";
        alertMessage = "";
        alertIcon = "";
        clearAlertMetadata();
    }
    function isCurrentAlertRow(idx) {
        if (String(notifModel.data(idx, NotificationManager.Notifications.IdRole)) !== root.alertId) return false;
        const created = new Date(notifModel.data(idx, NotificationManager.Notifications.CreatedRole)).getTime();
        return !root.alertCreatedAt || !Number.isFinite(created) || created <= 0 || created === root.alertCreatedAt;
    }
    function invokeAlertAction(actionId) {
        const key = String(actionId || "");
        if (!key) return false;
        if (key === "rg_menu") {
            dismissAlert();
            openQuickKillMenu();
            return true;
        }
        if (key === "rg_dismiss") {
            runResourceGuardAction("dismiss", "");
            dismissAlert();
            return true;
        }
        if (key.indexOf("rg_resume:") === 0) {
            runResourceGuardAction("resume", key.slice("rg_resume:".length));
            return true;
        }
        if (key.indexOf("rg_stop:") === 0) {
            runResourceGuardAction("stop", key.slice("rg_stop:".length));
            return true;
        }
        if (key.indexOf("rg_kill:") === 0) {
            runResourceGuardAction("kill", key.slice("rg_kill:".length));
            return true;
        }
        if (!root.alertId) return false;
        for (let row = 0; row < notifModel.count; row++) {
            const idx = notifModel.index(row, 0);
            if (root.isCurrentAlertRow(idx)) {
                notifModel.invokeAction(idx, key);
                markAlertIdsRead(root.alertStackIds && root.alertStackIds.length ? root.alertStackIds : [root.alertId]);
                dismissAlert();
                return true;
            }
        }
        return false;
    }
    function sendAlertReply(text) {
        const trimmed = String(text || "").trim();
        if (!trimmed) return false;
        if (root.alertCustomReplyKind === "wa" || ((root.alertIcon === "whatsapp" || /whatsapp/i.test(String(root.alertDesktopEntry || ""))) && root.waBridgeConnected && root.setting("waBridgeEnabled", true))) {
            root.sendWhatsAppReply(root.alertChatId, root.alertMsgId, root.alertTitle, root.alertCreatedAt, root.alertMessage, trimmed);
            if (root.alertId) {
                markAlertIdsRead(root.alertStackIds && root.alertStackIds.length ? root.alertStackIds : [root.alertId]);
            }
            dismissAlert();
            return true;
        }
        if (!root.alertId) return false;
        for (let row = 0; row < notifModel.count; row++) {
            const idx = notifModel.index(row, 0);
            if (root.isCurrentAlertRow(idx)) {
                if (notifModel.data(idx, NotificationManager.Notifications.HasReplyActionRole) === true) {
                    notifModel.reply(idx, trimmed, NotificationManager.Notifications.Close);
                    markAlertIdsRead(root.alertStackIds && root.alertStackIds.length ? root.alertStackIds : [root.alertId]);
                    dismissAlert();
                    return true;
                }
                break;
            }
        }
        return false;
    }
    function markAlertIdsRead(ids) {
        if (!ids || !ids.length) return;
        let changed = false;
        const next = Object.assign({}, expandedReadIds);
        for (let i = 0; i < ids.length; i++) {
            const k = String(ids[i] || "");
            if (k && !next[k]) { next[k] = true; changed = true; }
        }
        if (changed) expandedReadIds = next;
    }
    function markCurrentAlertRead() {
        const ids = [];
        if (root.alertStackIds && root.alertStackIds.length) {
            for (let i = 0; i < root.alertStackIds.length; i++) ids.push(String(root.alertStackIds[i] || ""));
        }
        if (root.alertId) ids.push(String(root.alertId));
        const list = archive.entries || [];
        for (let j = 0; j < list.length; j++) {
            const e = list[j];
            if (!e || e.read) continue;
            const eid = String(e.id || "");
            const ekey = String(e.key || "");
            const sameCreated = root.alertCreatedAt > 0 && e.created && Math.abs(new Date(e.created).getTime() - root.alertCreatedAt) <= 4000;
            if ((eid && ids.indexOf(eid) >= 0) || (ekey && ids.indexOf(ekey) >= 0) || sameCreated) {
                if (eid) ids.push(eid);
                if (ekey) ids.push(ekey);
            }
        }
        markAlertIdsRead(ids);
        if (root.unreadCount === 0 && archive.unreadCount > 0) {
            expandedReadIds = ({});
            archive.markRead();
        }
    }
    function isPrivateMessagingApp(appSource) {
        return /(whatsapp|discord|vesktop|armcord|webcord|dorion|telegram|signal|element|slack|teams|viber|messenger|instagram|messages|beeper|mattermost|rocketchat|zulip|skype)/i.test(String(appSource || ""));
    }
    function senderKeyFor(appName, originName, summary, desktopEntry) {
        const src = String(appName || "") + " " + String(originName || "") + " " + String(desktopEntry || "");
        const isWa = /whatsapp/i.test(src);
        const app = isWa ? "whatsapp" : String(appName || "Bildirim").trim().toLowerCase();
        const origin = String(originName || "").trim().toLowerCase();
        const cleanSum = cleanNotificationText(summary, false).toLowerCase();
        const priv = isWa || isPrivateMessagingApp(src);
        const genericSum = priv && (cleanSum === "" || cleanSum === app || cleanSum === origin || cleanSum === "whatsapp web");
        const sender = priv ? (genericSum ? "" : cleanSum) : (origin || cleanSum);
        if (!sender || sender === app) return "";
        return app + "|" + sender;
    }
    readonly property string activeAppFocusKey: {
        const st = contextBackend.state || {};
        return contextBackend.appId(st.desktopEntry) || contextBackend.appId(st.resourceClass) || "";
    }
    onActiveAppFocusKeyChanged: {
        const appKey = activeAppFocusKey;
        if (!appKey || /^(org\.kde\.)?plasmashell$/.test(appKey)) return;
        const messagingFocus = /(whatsapp|discord|vesktop|armcord|webcord|dorion|telegram|signal|element|slack|teams|viber|messenger|instagram|messages|beeper|mattermost|rocketchat|zulip|skype)/.test(appKey);
        const browserTag = /chrome|chromium/.test(appKey) ? "chrome" : /zen/.test(appKey) ? "zen" : /firefox/.test(appKey) ? "firefox" : /brave/.test(appKey) ? "brave" : /vivaldi/.test(appKey) ? "vivaldi" : "";
        if (!messagingFocus && !browserTag) return;
        const list = archive.entries || [];
        const matched = [];
        for (let i = 0; i < list.length; i++) {
            const e = list[i];
            if (!e || e.read) continue;
            const eid = String(e.key || e.id || "");
            if (expandedReadIds[eid] || (e.live === true && expandedReadIds[String(e.id || "")])) continue;
            const hay = (String(e.applicationName || "") + " " + String(e.applicationIconName || "") + " " + String(e.originName || "")).toLowerCase();
            if (messagingFocus && (hay.indexOf(appKey) >= 0 || appKey.indexOf(String(e.applicationName || "").toLowerCase()) >= 0)) {
                matched.push(eid);
            } else if (browserTag && /(web\.whatsapp\.com|whatsapp|discord\.com|web\.telegram\.org|app\.element\.io|app\.slack\.com|teams\.microsoft\.com|messenger\.com)/.test(hay) && hay.indexOf(browserTag) >= 0) {
                matched.push(eid);
            }
        }
        if (matched.length > 0) markAlertIdsRead(matched);
    }
    readonly property string alertPicture: { const entry = archive.entries.find(e => String(e.id) === alertId && (!alertCreatedAt || new Date(e.created).getTime() === alertCreatedAt)); return root.setting("showNotificationPictures", true) ? ((entry && entry.picture) ? String(entry.picture) : (_liveAlertPicture || "")) : ""; }
    readonly property bool alertHasMediaPreview: { const entry = archive.entries.find(e => String(e.id) === alertId && (!alertCreatedAt || new Date(e.created).getTime() === alertCreatedAt)); return root.setting("showNotificationPictures", true) && !!alertPicture && (!!(entry && entry.hasMediaPreview === true) || _liveAlertHasMedia === true); }

    readonly property string alertAvatar: {
        const entry = archive.entries.find(e => String(e.id) === alertId && (!alertCreatedAt || new Date(e.created).getTime() === alertCreatedAt));
        if (!root.setting("showNotificationPictures", true)) return "";
        if (entry && entry.avatar) return String(entry.avatar);
        if (_liveAlertAvatar) return _liveAlertAvatar;
        return alertPicture;
    }

    Native.LinuxTools { id: controlCenterLauncher; helper: Qt.resolvedUrl("../code/linux_tools.py") }
    property int controlCenterDetachSeq: 0
    Timer {
        id: controlCenterLaunchTimer
        interval: 165
        repeat: false
        onTriggered: controlCenterLauncher.act("control_center", "launch_detach", "")
    }
    function triggerControlCenterDetach() {
        controlCenterDetachSeq += 1;
        if (typeof islandWindow !== "undefined" && islandWindow && typeof islandWindow.beginPairedControlCenterGuard === "function") {
            islandWindow.beginPairedControlCenterGuard(2200);
        }
        controlCenterLaunchTimer.restart();
    }
    function openControlCenter() {
        if (typeof islandWindow !== "undefined" && islandWindow && (!islandWindow.visible || islandWindow.passive)) {
            gestureOpened = false;
            gestureStage = 0;
            gestureMinimized = false;
            gameHudHidden = false;
            metaOpened = false;
            islandWindow.openIsland();
        }
        if (root.setting("pairControlCenterWithIsland", false)) {
            triggerControlCenterDetach();
            return;
        }
        root.controlCenterExpanded = true;
        root.controlCenterCustomize = false;
        const nextGrp = (root.activeTab === -1 && root.controlCenterGroup === "connectivity") ? "home" : "connectivity";
        root.selectSidebarEntry(nextGrp, -1);
    }
    Native.LinuxTools { id: notificationLauncher; helper: Qt.resolvedUrl("../code/linux_tools.py") }
    function activateAlert() {
        markCurrentAlertRead();
        const isWaAlert = root.alertIcon === "whatsapp" || /whatsapp/i.test(String(root.alertDesktopEntry || ""));
        if (isWaAlert && root.waBridgeConnected) {
            waReplyTools.query("wa_open_chat", JSON.stringify({
                chatId: root.alertChatId,
                sender: root.alertTitle,
                createdMs: root.alertCreatedAt,
                body: root.alertMessage
            }));
            root.closeIsland();
            return true;
        }
        const opened = NotificationActivation.open(root.notifications, NotificationManager.Notifications, root.alertId,
            function(desktop) { notificationLauncher.act("apps", "launch", desktop); });
        if (opened) {
            root.closeIsland();
            return true;
        }
        if (typeof root.alertDesktopEntry === "string" && /^[A-Za-z0-9][A-Za-z0-9_.-]*\.desktop$/.test(root.alertDesktopEntry)) {
            notificationLauncher.act("apps", "launch", root.alertDesktopEntry);
            root.closeIsland();
            return true;
        }
        return false;
    }

    function triggerAlert(title, message, icon, isPrivate, fromModel) {
        if (islandWindow.alertReplying || root.dnd || !root.setting("showNotificationAlerts",true)) return;
        // A notification is transient; it must not change the user's closed-island stage.
        if (!fromModel && typeof root.clearAlertMetadata === "function") {
            root.clearAlertMetadata();
        }
        alertTitle = title;
        alertMessage = message;
        alertIcon = icon;
        alertIsPrivate = !!isPrivate;
        hasAlert = true;
        islandWindow.presentAlert();
        alertTimer.restart();
    }

    Timer {
        id: alertTimer
        interval: root.alertCustomReplyKind === "resource_guard"
            ? Math.max(12000, root.setting("notificationDuration", 5000))
            : root.setting("notificationDuration", 5000)
        repeat: false
        onTriggered: {
            root.hasAlert = false;
            islandWindow.endAlert();
        }
    }

    property int _lastRgSeq: 0
    readonly property var resourceGuardState: rgTools.data || ({})
    readonly property var resourceGuardProcesses: (resourceGuardState && Array.isArray(resourceGuardState.topProcesses)) ? resourceGuardState.topProcesses : []
    readonly property var resourceGuardPausedPids: (resourceGuardState && Array.isArray(resourceGuardState.pausedPids)) ? resourceGuardState.pausedPids : []
    Native.LinuxTools {
        id: rgTools
        helper: Qt.resolvedUrl("../code/linux_tools.py")
        onChanged: {
            if (!busy && data && data.kind === "resource_guard") {
                root._syncResourceGuardState(data);
            }
        }
    }
    Native.LinuxTools {
        id: rgActionTools
        helper: Qt.resolvedUrl("../code/linux_tools.py")
        onChanged: {
            if (!busy && data && data.kind === "resource_guard") {
                if (data.state) root._syncResourceGuardState(data.state);
                if (!rgTools.busy) rgTools.refresh("resource_guard");
            }
        }
    }
    readonly property string rgConfigSig: JSON.stringify({
        enabled: root.setting("resourceGuardEnabled", true),
        autoFreeze: root.setting("resourceGuardAutoFreeze", true),
        warnAvailMb: root.setting("resourceGuardWarnAvailMb", 2500),
        critAvailMb: root.setting("resourceGuardCritAvailMb", 1024),
        maxTempC: root.setting("resourceGuardMaxTempC", 98)
    })
    onRgConfigSigChanged: Qt.callLater(function() {
        if (!rgActionTools.busy) {
            rgActionTools.act("resource_guard", "rg_action", JSON.stringify({
                action: "save_config",
                config: JSON.parse(root.rgConfigSig)
            }));
        }
    })
    Timer {
        id: rgPollTimer
        interval: (root.alertCustomReplyKind === "resource_guard" || root.islandVisible) ? 2500 : 5000
        repeat: true
        running: root.setting("resourceGuardEnabled", true)
        onTriggered: if (!rgTools.busy) rgTools.refresh("resource_guard")
    }
    function openQuickKillMenu() {
        toolsSection = "processes";
        openTab(6);
    }
    function runResourceGuardAction(action, ident) {
        if (rgActionTools.busy) return false;
        rgActionTools.act("resource_guard", "rg_action", JSON.stringify({
            action: String(action || ""),
            id: String(ident || "")
        }));
        if (action === "dismiss") dismissAlert();
        return true;
    }
    function _syncResourceGuardState(st) {
        if (!st || typeof st !== "object") return;
        const seq = Number(st.seq || 0);
        if (st.alert === true && seq > root._lastRgSeq) {
            root._lastRgSeq = seq;
            triggerResourceGuardAlert(st);
        } else if (root.hasAlert && root.alertCustomReplyKind === "resource_guard" && st.alert !== true && !(Array.isArray(st.pausedPids) && st.pausedPids.length > 0)) {
            dismissAlert();
        }
    }
    function triggerResourceGuardAlert(st) {
        if (!st || islandWindow.alertReplying) return;
        const paused = Array.isArray(st.pausedPids) ? st.pausedPids : [];
        const top = Array.isArray(st.topProcesses) ? st.topProcesses : [];
        if (root.dnd && paused.length === 0) return;
        if (typeof root.clearAlertMetadata === "function") root.clearAlertMetadata();
        const names = [];
        const labels = [];
        if (paused.length > 0 && paused[0] && paused[0].id) {
            names.push("rg_resume:" + String(paused[0].id));
            labels.push(I18n.t(root, "rg.resume"));
            names.push("rg_kill:" + String(paused[0].id));
            labels.push(I18n.t(root, "rg.kill"));
        } else if (top.length > 0 && top[0] && top[0].id) {
            const shortName = String(top[0].name || "Process").slice(0, 14);
            names.push("rg_stop:" + String(top[0].id));
            labels.push(I18n.t(root, "common.stop") + " (" + shortName + ")");
            names.push("rg_kill:" + String(top[0].id));
            labels.push(I18n.t(root, "rg.kill"));
        }
        names.push("rg_menu");
        labels.push(I18n.t(root, "rg.menu"));
        names.push("rg_dismiss");
        labels.push(I18n.t(root, "common.hide"));

        alertId = "rg:" + String(st.seq || Date.now());
        alertTitle = String(st.title || I18n.t(root, "rg.pressure"));
        alertMessage = String(st.message || ("Free RAM: " + Math.round(Number(st.memAvailMb || 0) / 102.4) / 10 + " GB · CPU: " + Math.round(Number(st.cpuTempC || 0)) + "°C"));
        alertIcon = "utilities-system-monitor";
        alertIsPrivate = false;
        alertCustomReplyKind = "resource_guard";
        alertActionNames = names;
        alertActionLabels = labels;
        hasAlert = true;
        islandWindow.presentAlert();
        alertTimer.restart();
    }
    // The pointer resting on a banner keeps it up; its time starts again once the pointer leaves.
    function holdAlert() { alertTimer.stop(); }
    function releaseAlert() { if (hasAlert) alertTimer.restart(); }

    function cleanNotificationText(raw, preserveLines) {
        if (typeof LinkText !== "undefined" && LinkText && typeof LinkText.normalizeTextWithLinks === "function") {
            return LinkText.normalizeTextWithLinks(raw, preserveLines);
        }
        let s = String(raw || "");
        s = s.replace(/<br\s*\/?>/gi, preserveLines ? "\n" : " ");
        s = s.replace(/<\/(p|div|li)>/gi, preserveLines ? "\n" : " ");
        s = s.replace(/<[^>]*>/g, "");
        s = s.replace(/&nbsp;/gi, " ").replace(/&amp;/gi, "&").replace(/&lt;/gi, "<").replace(/&gt;/gi, ">").replace(/&quot;/gi, "\"").replace(/&#39;/gi, "'");
        return preserveLines ? s.replace(/[ \t]+\n/g, "\n").replace(/\n{3,}/g, "\n\n").trim() : s.replace(/\s+/g, " ").trim();
    }
    function updateModelAlert(row, present) {
        const idx = notifModel.index(row, 0);
        // Ordinary notifications still reach the archive while a reply owns the banner.
        if (islandWindow.alertReplying && !root.isCurrentAlertRow(idx)) return;
        const appName = String(notifModel.data(idx, NotificationManager.Notifications.ApplicationNameRole) || (typeof I18n !== "undefined" ? I18n.t(root, "nav.notifications") : "Notifications"));
        const summary = String(notifModel.data(idx, NotificationManager.Notifications.SummaryRole) || "");
        const body = String(notifModel.data(idx, NotificationManager.Notifications.BodyRole) || "");
        const icon = String(notifModel.data(idx, NotificationManager.Notifications.ApplicationIconNameRole) || "preferences-system-notifications");
        const originName = String(notifModel.data(idx, NotificationManager.Notifications.OriginNameRole) || "");
        const desktopEntry = String(notifModel.data(idx, NotificationManager.Notifications.DesktopEntryRole) || "");
        const isWhatsApp = /whatsapp/i.test(appName + " " + icon + " " + originName + " " + desktopEntry);
        const effectiveIcon = isWhatsApp ? "whatsapp" : icon;
        const isPrivateMessaging = isWhatsApp || isPrivateMessagingApp(appName + " " + icon + " " + originName + " " + desktopEntry);
        const cleanBody = cleanNotificationText(body, false);
        const cleanSummary = cleanNotificationText(summary, false);
        const systemSource = ["notify-send", "Sistem", "ASUS ROG"].indexOf(appName) >= 0;
        const systemFeedback = systemSource && (summary === "Caps Lock" || summary === "Num Lock" || summary.indexOf("Fan Profili:") === 0 || summary === "Aura Klavye Işığı");
        if (systemFeedback) {
            if (present) root.showIndicator(icon, cleanSummary + (cleanBody ? " · " + cleanBody : ""), -1, 100);
            return;
        }
        const newId = String(notifModel.data(idx, NotificationManager.Notifications.IdRole));
        const created = new Date(notifModel.data(idx, NotificationManager.Notifications.CreatedRole)).getTime();
        const createdMs = Number.isFinite(created) ? created : Date.now();
        const hasReply = notifModel.data(idx, NotificationManager.Notifications.HasReplyActionRole) === true;
        const replyHint = String(notifModel.data(idx, NotificationManager.Notifications.ReplyPlaceholderTextRole) || (typeof I18n !== "undefined" ? I18n.t(root, "notif.reply") : "Reply…"));
        const rawActNames = notifModel.data(idx, NotificationManager.Notifications.ActionNamesRole) || [];
        const rawActLabels = notifModel.data(idx, NotificationManager.Notifications.ActionLabelsRole) || [];
        const actNames = [];
        const actLabels = [];
        for (let i = 0; i < rawActNames.length; i++) {
            const aName = String(rawActNames[i] || "");
            if (!aName || aName === "inline-reply") continue;
            actNames.push(aName);
            actLabels.push(String((rawActLabels[i] !== undefined && rawActLabels[i]) ? rawActLabels[i] : aName));
        }
        const sKey = senderKeyFor(appName, originName, cleanSummary, desktopEntry);
        const keepExpandedStack = sKey !== "" && islandWindow.visible && islandWindow.alertOnly && islandWindow.alertExpanded && root.alertSenderKey === sKey;
        root.alertId = newId;
        let normDesktop = desktopEntry.trim();
        if (normDesktop && !normDesktop.endsWith(".desktop")) normDesktop += ".desktop";
        root.alertDesktopEntry = /^[A-Za-z0-9][A-Za-z0-9_.-]*\.desktop$/.test(normDesktop) ? normDesktop : "";
        root.alertCreatedAt = createdMs;
        root.alertSenderKey = sKey;
        const waDirectCapable = isWhatsApp && root.setting("waBridgeEnabled", true);
        root.alertChatId = "";
        root.alertMsgId = "";
        root.alertQuoteSnippet = isWhatsApp && cleanBody ? cleanBody.split("\n")[0].slice(0, 80) : "";
        root.alertCustomReplyKind = (isWhatsApp && waDirectCapable && root.waBridgeConnected) ? "wa" : "";
        root.alertReplyUnsupportedText = (isWhatsApp && waDirectCapable && !hasReply && !root.waBridgeConnected)
            ? "Open WhatsApp Web through the bridge for inline quoted replies"
            : "";
        root.alertCanReply = hasReply || (waDirectCapable && root.waBridgeConnected);
        root.alertReplyPlaceholder = isWhatsApp && !hasReply ? ((cleanSummary && !/^whatsapp/i.test(cleanSummary) ? cleanSummary + " — " : "") + (typeof I18n !== "undefined" ? I18n.t(root, "notif.reply") : "Reply…")) : replyHint;
        root.alertActionNames = actNames;
        root.alertActionLabels = actLabels;
        let urlPic = "";
        let hasUrlAttachment = false;
        const rawUrls = notifModel.data(idx, NotificationManager.Notifications.UrlsRole) || [];
        for (let ui = 0; ui < rawUrls.length; ui++) {
            const us = String(rawUrls[ui] || "");
            if (/^file:\/\/\/.+\.(png|jpe?g|webp|gif)(\?.*)?$/i.test(us)) { urlPic = us; hasUrlAttachment = true; break; }
        }
        if (!urlPic && NotificationManager.Notifications.HintsRole !== undefined) {
            const hints = notifModel.data(idx, NotificationManager.Notifications.HintsRole);
            const hPath = hints && hints["image-path"] ? String(hints["image-path"]) : "";
            if (/^(file:\/\/)?\/.+\.(png|jpe?g|webp|gif)$/i.test(hPath)) {
                urlPic = hPath.indexOf("file://") === 0 ? hPath : ("file://" + hPath);
            }
        }
        root._liveAlertPicture = urlPic;
        root._liveAlertHasMedia = hasUrlAttachment;
        if (isWhatsApp && present && typeof root.requestWhatsAppMedia === "function") {
            root.requestWhatsAppMedia(newId, createdMs, cleanSummary, cleanBody);
            root.playWhatsAppCustomSound();
        }
        const waSender = cleanSummary && !/^whatsapp(\s+web)?$/i.test(cleanSummary) ? cleanSummary : "";
        const title = isWhatsApp ? (waSender || "Yeni mesaj")
            : isPrivateMessaging ? (appName + (cleanSummary && cleanSummary.toLowerCase() !== appName.toLowerCase() ? " · " + cleanSummary : ""))
            : (cleanSummary && cleanSummary.toLowerCase() !== appName.toLowerCase() ? appName + " · " + cleanSummary : appName);
        const dupSum = !cleanSummary || cleanSummary.toLowerCase() === appName.toLowerCase();
        const message = isPrivateMessaging ? (cleanBody || "Yeni mesaj")
            : (dupSum ? (cleanBody || cleanSummary || appName) : cleanSummary + (cleanBody ? " · " + cleanBody : ""));
        const prevKeepIds = keepExpandedStack ? (root.alertStackIds || []) : [];
        const stackItems = [];
        const stackStructured = [];
        const stackIds = [];
        const seenEntryKeys = ({});
        const minCreatedMs = Math.max(root.appSessionStartMs - 2000, Date.now() - 15 * 60 * 1000);
        if (sKey !== "") {
            const list = archive.entries || [];
            for (let i = list.length - 1; i >= 0; i--) {
                const e = list[i];
                if (!e || e.live !== true) continue;
                const eCreatedMs = new Date(e.created).getTime();
                if (!Number.isFinite(eCreatedMs) || eCreatedMs < minCreatedMs) continue;
                const eId = String(e.id || "");
                const eEntryKey = String(e.key || "");
                const eKey = senderKeyFor(e.applicationName, e.originName, e.summary, e.applicationIconName);
                if (eKey !== sKey) continue;
                const unreadMatch = !e.read && !expandedReadIds[eId] && (!eEntryKey || !expandedReadIds[eEntryKey]);
                const inExpandedKeep = prevKeepIds.indexOf(eId) >= 0;
                if (eId !== newId && !unreadMatch && !inExpandedKeep) continue;
                const uniq = eId + "|" + String(e.created || "");
                if (seenEntryKeys[uniq]) continue;
                seenEntryKeys[uniq] = true;
                const eSum = cleanNotificationText(e.summary, false);
                const eBody = cleanNotificationText(e.body, false);
                const eApp = String(e.applicationName || "");
                const ePriv = isPrivateMessagingApp(eApp + " " + String(e.applicationIconName || "") + " " + String(e.originName || ""));
                const eDupSum = !eSum || eSum.toLowerCase() === eApp.toLowerCase();
                const eMsg = ePriv ? (eBody || "Yeni mesaj") : (eDupSum ? (eBody || eSum || eApp) : eSum + (eBody ? " · " + eBody : ""));
                const eSender = eSum || String(e.originName || e.applicationName || title);
                const eTime = Qt.formatDateTime(new Date(eCreatedMs), "HH:mm");
                if (eMsg) {
                    stackItems.push(eMsg);
                    stackStructured.push({ id: eId, sender: eSender, text: eMsg, time: eTime });
                }
                if (eId) stackIds.push(eId);
            }
        }
        if (stackIds.indexOf(newId) < 0) {
            const curSender = cleanSummary || originName || appName;
            const curTime = Qt.formatDateTime(new Date(createdMs), "HH:mm");
            if (message) {
                stackItems.push(message);
                stackStructured.push({ id: newId, sender: curSender, text: message, time: curTime });
            }
            if (newId) stackIds.push(newId);
        }
        if (keepExpandedStack && stackIds.indexOf(newId) >= 0) {
            markAlertIdsRead([newId]);
        }
        root.alertStackIds = stackIds;
        root.alertStackEntries = stackStructured;
        root.alertStackCount = Math.max(1, stackItems.length);
        root.alertStackedText = stackItems.join("\n");
        if (present) root.triggerAlert(title, message, effectiveIcon, isPrivateMessaging, true);
        else {
            root.alertTitle = title;
            root.alertMessage = message;
            root.alertIcon = effectiveIcon;
            root.alertIsPrivate = isPrivateMessaging;
        }
    }
    Connections {
        target: notifModel
        function onRowsInserted(parent, first, last) {
            if (first < notifModel.count) {
                root.updateModelAlert(first, true);
                notifModel.startTimeout(notifModel.index(first, 0));
            }
        }
        function onRowsAboutToBeRemoved(parent, first, last) {
            for (let row = first; row <= last; row++) {
                const idx = notifModel.index(row, 0);
                const id = String(notifModel.data(idx, NotificationManager.Notifications.IdRole) || "");
                const expired = !!notifModel.data(idx, NotificationManager.Notifications.ExpiredRole);
                if (id && !expired) {
                    root.markAlertIdRead(id);
                    if (root.hasAlert && root.alertId === id) root.dismissAlert();
                }
            }
        }
        function onDataChanged(topLeft, bottomRight, roles) {
            if (!root.hasAlert || !root.alertId) return;
            for (let row = topLeft.row; row <= bottomRight.row; row++) {
                const idx = notifModel.index(row, 0);
                if (root.isCurrentAlertRow(idx)) {
                    root.updateModelAlert(row, false);
                    break;
                }
            }
        }
    }

    // Ollama Çalıştırıcı
    function runOllama() {
        root.openTab(5);
    }

    // Clock & Date Update
    function localizedShortDate(value) {
        const ms = I18n.months(root);
        const mShort = String(ms[value.getMonth()] || "").slice(0, 3);
        return (I18n.langCode(root) === "tr") ? (value.getDate() + " " + mShort) : (mShort + " " + value.getDate());
    }
    function updateClock() {
        var now = new Date();
        if (root.gameSessionStartMs > 0) root.gameSessionTick += 1;
        if (root.meetingSessionStartMs > 0) root.meetingSessionTick += 1;
        root.shortDateString = root.localizedShortDate(now);
        root.dateString = I18n.formatDate(root, now);

        var h = now.getHours();
        var min = now.getMinutes();
        var sec = now.getSeconds();

        var hStr = (h < 10 ? "0" + h : h);
        var minStr = (min < 10 ? "0" + min : min);
        var secStr = (sec < 10 ? "0" + sec : sec);

        root.shortTimeString = hStr + ":" + minStr;
        root.secondString = secStr;
        root.timeString = hStr + ":" + minStr + ":" + secStr;
    }

    // Ticks just after each full second (re-aligned every tick), so the seconds never jump two or stall.
    Timer {
        id: clockTimer
        interval: 1000
        running: true
        repeat: false
        triggeredOnStart: true
        onTriggered: { root.updateClock(); interval = 1000 - (Date.now() % 1000) + 15; restart(); }
    }

    // WMO Kod İkon Eşleme
    function wmoToIcon(code, isDay) {
        if (code === 0) return (isDay === 0) ? "weather-clear-night" : "weather-clear";
        if (code === 1 || code === 2) return (isDay === 0) ? "weather-few-clouds-night" : "weather-few-clouds";
        if (code === 3) return "weather-clouds";
        if (code === 45 || code === 48) return "weather-fog";
        if (code >= 51 && code <= 57) return "weather-showers-scattered";
        if (code >= 61 && code <= 67) return "weather-showers";
        if (code >= 71 && code <= 77) return "weather-snow";
        if (code >= 80 && code <= 82) return "weather-showers";
        if (code >= 85 && code <= 86) return "weather-snow";
        if (code >= 95) return "weather-storm";
        return "weather-clouds";
    }

    // WMO Code Description Mapping (Localized via I18n)
    function wmoToDesc(code) {
        if (code === 0) return I18n.t(root, "weather.wmo.0");
        if (code === 1) return I18n.t(root, "weather.wmo.1");
        if (code === 2) return I18n.t(root, "weather.wmo.2");
        if (code === 3) return I18n.t(root, "weather.wmo.3");
        if (code === 45 || code === 48) return I18n.t(root, "weather.wmo.fog");
        if (code >= 51 && code <= 57) return I18n.t(root, "weather.wmo.drizzle");
        if (code === 61 || code === 66) return I18n.t(root, "weather.wmo.light_rain");
        if (code === 63) return I18n.t(root, "weather.wmo.rain");
        if (code === 65 || code === 67) return I18n.t(root, "weather.wmo.heavy_rain");
        if ((code >= 71 && code <= 77) || code === 85 || code === 86) return I18n.t(root, "weather.wmo.snow");
        if (code >= 80 && code <= 82) return I18n.t(root, "weather.wmo.showers");
        if (code >= 95) return I18n.t(root, "weather.wmo.storm");
        return I18n.t(root, "weather.wmo.3");
    }

    function _weatherGetJson(url, onDone) {
        var xhr = new XMLHttpRequest();
        xhr.open("GET", url, true);
        xhr.onreadystatechange = function() {
            if (xhr.readyState !== XMLHttpRequest.DONE) return;
            if (xhr.status >= 200 && xhr.status < 300) {
                try {
                    onDone(JSON.parse(xhr.responseText), true);
                    return;
                } catch (e) {}
            }
            onDone(null, false);
        };
        xhr.onerror = function() { onDone(null, false); };
        xhr.send();
    }

    function _timezoneFallbackCity() {
        try {
            var tz = Intl.DateTimeFormat().resolvedOptions().timeZone || "";
            if (tz.indexOf("/") >= 0) {
                var slug = tz.split("/").pop().replace(/_/g, " ").trim();
                if (slug && slug !== "UTC" && slug !== "GMT") return slug;
            }
        } catch (e) {}
        return "Istanbul";
    }

    function _parseLocalIsoDate(iso) {
        var parts = String(iso || "").split("-");
        if (parts.length === 3) {
            return new Date(Number(parts[0]), Number(parts[1]) - 1, Number(parts[2]));
        }
        return new Date(iso);
    }

    function rebuildWeatherFromRaw() {
        var data = root._weatherRawData;
        if (!data || !data.current || !data.daily) return;
        var cur = data.current;
        var daily = data.daily;
        var hourly = data.hourly || {};
        var hourlyHum = Array.isArray(hourly.relative_humidity_2m) ? hourly.relative_humidity_2m : [];

        root.weatherTemp = Math.round(cur.temperature_2m) + "°";
        root.weatherApparent = Math.round(cur.apparent_temperature) + "°";
        root.weatherHumidity = "%" + Math.round(cur.relative_humidity_2m);
        root.weatherWind = Math.round(cur.wind_speed_10m) + " km/h";
        root.weatherDesc = root.wmoToDesc(cur.weather_code);
        root.weatherIcon = root.wmoToIcon(cur.weather_code, cur.is_day);

        if (daily.temperature_2m_max && daily.temperature_2m_max.length > 0) {
            var maxT0 = Math.round(daily.temperature_2m_max[0]);
            var minT0 = Math.round(daily.temperature_2m_min[0]);
            root.weatherMinMax = minT0 + "° / " + maxT0 + "°";
        }
        var p0 = (daily.precipitation_probability_max && daily.precipitation_probability_max.length > 0)
            ? Number(daily.precipitation_probability_max[0]) : -1;
        root.weatherPrecipProb = isNaN(p0) ? -1 : Math.round(p0);

        var daysArr = I18n.weekdays(root);
        var monthsArr = I18n.months(root);
        var fList = [];
        var count = Math.min(5, (daily.time || []).length);
        for (var i = 0; i < count; i++) {
            var dObj = root._parseLocalIsoDate(daily.time[i]);
            var wdIdx = (dObj.getDay() + 6) % 7;
            var dayShort = daysArr[wdIdx] || daily.time[i];
            var monthShort = monthsArr[dObj.getMonth()] || "";
            var dateShort = dObj.getDate() + (monthShort ? (" " + monthShort) : "");
            var isToday = (i === 0);

            var dMax = Math.round(daily.temperature_2m_max[i]);
            var dMin = Math.round(daily.temperature_2m_min[i]);
            var dApp = (daily.apparent_temperature_max && daily.apparent_temperature_max.length > i)
                ? Math.round(daily.apparent_temperature_max[i]) : dMax;
            var dWind = (daily.wind_speed_10m_max && daily.wind_speed_10m_max.length > i)
                ? Math.round(daily.wind_speed_10m_max[i]) : Math.round(cur.wind_speed_10m);
            var dPrecip = (daily.precipitation_probability_max && daily.precipitation_probability_max.length > i)
                ? Number(daily.precipitation_probability_max[i]) : -1;

            // Average daytime humidity from hourly slice [i*24+9 .. i*24+18]
            var hSum = 0, hCnt = 0;
            for (var h = i * 24 + 9; h <= i * 24 + 18 && h < hourlyHum.length; h++) {
                if (typeof hourlyHum[h] === "number" && !isNaN(hourlyHum[h])) {
                    hSum += hourlyHum[h];
                    hCnt++;
                }
            }
            var dayHum = isToday
                ? Math.round(cur.relative_humidity_2m)
                : (hCnt > 0 ? Math.round(hSum / hCnt) : Math.round(cur.relative_humidity_2m));

            var wCode = isToday ? cur.weather_code : daily.weather_code[i];
            var isDayVal = isToday ? cur.is_day : 1;

            fList.push({
                dayIndex: i,
                isToday: isToday,
                dateIso: String(daily.time[i]),
                day: isToday ? I18n.t(root, "cal.today") : dayShort,
                fullDay: isToday ? (I18n.t(root, "cal.today") + " · " + dateShort) : (dayShort + " · " + dateShort),
                icon: root.wmoToIcon(wCode, isDayVal),
                temp: (isToday ? Math.round(cur.temperature_2m) : dMax) + "°",
                desc: root.wmoToDesc(wCode),
                apparent: (isToday ? Math.round(cur.apparent_temperature) : dApp) + "°",
                minMax: dMin + "° / " + dMax + "°",
                humidity: "%" + dayHum,
                wind: (isToday ? Math.round(cur.wind_speed_10m) : dWind) + " km/h",
                precipProb: isNaN(dPrecip) ? -1 : Math.round(dPrecip)
            });
        }
        root.forecastList = fList;
    }

    function _fetchForecastAt(lat, lon, cityName, reqId) {
        if (reqId !== root._weatherReqId) return;
        if (cityName && String(cityName).trim() !== "") {
            root.weatherCity = String(cityName).trim();
        }
        var url = "https://api.open-meteo.com/v1/forecast?latitude=" + encodeURIComponent(String(lat))
            + "&longitude=" + encodeURIComponent(String(lon))
            + "&current=temperature_2m,relative_humidity_2m,apparent_temperature,is_day,weather_code,wind_speed_10m"
            + "&hourly=relative_humidity_2m"
            + "&daily=weather_code,temperature_2m_max,temperature_2m_min,apparent_temperature_max,apparent_temperature_min,precipitation_probability_max,wind_speed_10m_max"
            + "&forecast_days=5&timezone=auto";
        root._weatherGetJson(url, function(data, ok) {
            if (reqId !== root._weatherReqId) return;
            if (!ok || !data || !data.current || !data.daily) return;
            root._weatherRawData = data;
            root.rebuildWeatherFromRaw();
        });
    }

    function _geocodeCityAndFetch(cityQuery, modeKey, reqId) {
        var lang = I18n.langCode(root) || "en";
        var geoUrl = "https://geocoding-api.open-meteo.com/v1/search?name=" + encodeURIComponent(cityQuery)
            + "&count=1&language=" + encodeURIComponent(lang) + "&format=json";
        root._weatherGetJson(geoUrl, function(res, ok) {
            if (reqId !== root._weatherReqId) return;
            if (ok && res && Array.isArray(res.results) && res.results.length > 0) {
                var r = res.results[0];
                var cName = String(r.name || cityQuery);
                root.weatherGeoCache = { mode: modeKey, lat: Number(r.latitude), lon: Number(r.longitude), city: cName, ts: Date.now() };
                root._fetchForecastAt(Number(r.latitude), Number(r.longitude), cName, reqId);
                return;
            }
            var tzFallback = root._timezoneFallbackCity();
            if (cityQuery.toLowerCase() !== tzFallback.toLowerCase()) {
                root._geocodeCityAndFetch(tzFallback, modeKey, reqId);
            } else {
                root.weatherGeoCache = { mode: modeKey, lat: 41.0082, lon: 28.9784, city: "Istanbul", ts: Date.now() };
                root._fetchForecastAt(41.0082, 28.9784, "Istanbul", reqId);
            }
        });
    }

    // Hava Durumu Verisi Çekici (Konuma Duyarlı GeoIP / Özel Şehir + Open-Meteo 5 Günlük)
    function fetchWeather(forceGeo) {
        var reqId = ++root._weatherReqId;
        var customCity = String(root.weatherCustomCity || "").trim();
        var useCustom = !root.weatherAutoLocation && customCity !== "";
        var modeKey = useCustom ? ("city:" + customCity.toLowerCase()) : "auto";
        var cache = root.weatherGeoCache || {};
        var cacheFresh = !forceGeo && cache.mode === modeKey && cache.city && (Date.now() - Number(cache.ts || 0)) < 30 * 60 * 1000;
        if (cacheFresh) {
            root._fetchForecastAt(cache.lat, cache.lon, cache.city, reqId);
            return;
        }
        if (useCustom) {
            root._geocodeCityAndFetch(customCity, modeKey, reqId);
            return;
        }
        root._weatherGetJson("https://ipwho.is/", function(geo1, ok1) {
            if (reqId !== root._weatherReqId) return;
            if (ok1 && geo1 && geo1.success !== false && isFinite(Number(geo1.latitude)) && isFinite(Number(geo1.longitude)) && geo1.city) {
                var c1 = String(geo1.city);
                root.weatherGeoCache = { mode: modeKey, lat: Number(geo1.latitude), lon: Number(geo1.longitude), city: c1, ts: Date.now() };
                root._fetchForecastAt(Number(geo1.latitude), Number(geo1.longitude), c1, reqId);
                return;
            }
            root._weatherGetJson("https://get.geojs.io/v1/ip/geo.json", function(geo2, ok2) {
                if (reqId !== root._weatherReqId) return;
                if (ok2 && geo2 && isFinite(Number(geo2.latitude)) && isFinite(Number(geo2.longitude)) && geo2.city) {
                    var c2 = String(geo2.city);
                    root.weatherGeoCache = { mode: modeKey, lat: Number(geo2.latitude), lon: Number(geo2.longitude), city: c2, ts: Date.now() };
                    root._fetchForecastAt(Number(geo2.latitude), Number(geo2.longitude), c2, reqId);
                    return;
                }
                root._geocodeCityAndFetch(root._timezoneFallbackCity(), modeKey, reqId);
            });
        });
    }

    Timer {
        id: weatherTimer
        interval: 15 * 60 * 1000
        running: true
        repeat: true
        triggeredOnStart: false
        onTriggered: root.fetchWeather(false)
    }

    preferredRepresentation: compactRepresentation
    compactRepresentation: Component {
        DynamicPill {
            rootItem: root
        }
    }

    fullRepresentation: Component { Item { implicitWidth: 1; implicitHeight: 1 } }

    Component.onCompleted: {
        Plasmoid.backgroundHints = PlasmaCore.Types.NoBackground;
        try {
            if (Plasmoid.containment) {
                Plasmoid.containment.backgroundHints = PlasmaCore.Types.NoBackground;
                if (Plasmoid.containment.plasmoid) {
                    Plasmoid.containment.plasmoid.backgroundHints = PlasmaCore.Types.NoBackground;
                }
            }
        } catch (e) {}
        root.fetchWeather();
        root.updateClock();
        root.launcherRequestSeen = root.launcherRequest;
        root.launcherRequestArmed = true;
        root.emojiRequestSeen = root.emojiRequest;
        root.emojiRequestArmed = true;
        root.gestureRequestSeen = root.gestureRequest;
        root.gestureRequestArmed = true;
        Qt.callLater(function() {
            if (root.setting("contextMeetingEnabled", true) && !meetingTools.busy) meetingTools.refresh("meeting");
            root.refreshConnectivityMenus();
            root.syncWaBridgeConfig();
            if (!waNotifMediaTools.busy) waNotifMediaTools.query("wa_meta", "{}");
        });
    }
}
