// SPDX-License-Identifier: GPL-3.0-or-later
// Records a targeted external meeting window (Zoom, Meet, Teams, Discord, WebRTC) via KWin Screencasting + PipeWireRecord.
import QtQuick

QtObject {
    id: recorder
    required property var rootItem

    property bool active: false
    property bool paused: false
    property bool stopping: false
    property bool available: true
    property bool autoStarted: false
    property bool allowFallbackPicker: true
    property int elapsedSec: 0
    property string targetUuid: ""
    property string targetTitle: ""
    property string outputPath: ""
    property string lastSavedPath: ""
    property string lastError: ""

    property var taskModelObj: null
    property var reqObj: null
    property var recObj: null
    property string _pendingOutputPath: ""
    property bool _awaitingResolve: false
    property int _resolveRetries: 0
    property bool _fallbackTriggered: false
    property bool _streamStarted: false
    property bool _discardPending: false
    property double _elapsedAccumMs: 0
    property double _elapsedSinceMs: 0

    function _syncElapsed() {
        let total = _elapsedAccumMs;
        if (active && !stopping && !paused && _elapsedSinceMs > 0) {
            total += Math.max(0, Date.now() - _elapsedSinceMs);
        }
        elapsedSec = Math.max(0, Math.floor(total / 1000));
    }

    function _startElapsedClock() {
        if (!active || stopping || paused) return;
        if (_elapsedSinceMs <= 0) _elapsedSinceMs = Date.now();
        _syncElapsed();
        _elapsedTimer.restart();
    }

    function _pauseElapsedClock() {
        if (_elapsedSinceMs > 0) {
            _elapsedAccumMs += Math.max(0, Date.now() - _elapsedSinceMs);
            _elapsedSinceMs = 0;
        }
        _syncElapsed();
        _elapsedTimer.stop();
    }

    function _resetElapsedClock() {
        _elapsedTimer.stop();
        _elapsedAccumMs = 0;
        _elapsedSinceMs = 0;
        elapsedSec = 0;
    }

    function _clientTokens(raw) {
        const cleaned = String(raw || "").toLowerCase()
            .replace(/\.desktop$/g, "")
            .replace(/^app\.zen_browser\./g, "zen ")
            .replace(/^org\.mozilla\./g, "")
            .replace(/^com\./g, "");
        return cleaned.split(/[^a-z0-9]+/).filter(t => t.length >= 2 && t !== "app" && t !== "browser" && t !== "bin" && t !== "desktop");
    }

    function _hasTargetWindow() {
        if (!taskModelObj || targetUuid === "" || typeof taskModelObj.rowCount !== "function") return false;
        const winRole = _roleId(taskModelObj, "WinIdList", 262);
        try {
            const rows = taskModelObj.rowCount();
            for (let i = 0; i < rows; i++) {
                const wins = taskModelObj.data(taskModelObj.index(i, 0), winRole);
                if (wins && wins.length) {
                    for (let j = 0; j < wins.length; j++) {
                        if (String(wins[j] || "") === targetUuid) return true;
                    }
                }
            }
        } catch (e) {}
        return false;
    }

    function _checkTargetAlive() {
        if (recorder.active && !recorder.stopping && recorder.targetUuid !== "" && !recorder._hasTargetWindow()) {
            console.info("MeetingWindowRecorder: target window closed uuid=" + recorder.targetUuid);
            recorder.stopRecording();
        }
    }

    property var _taskModelWatch: Connections {
        target: recorder.taskModelObj
        ignoreUnknownSignals: true
        function onRowsInserted() {
            if (recorder._awaitingResolve && !recorder.active && !recorder.stopping) {
                recorder._tryResolveNow();
            }
        }
        function onRowsRemoved() {
            recorder._checkTargetAlive();
        }
        function onModelReset() {
            recorder._checkTargetAlive();
        }
        function onDataChanged() {
            if (recorder._awaitingResolve && !recorder.active && !recorder.stopping) {
                recorder._tryResolveNow();
            } else {
                recorder._checkTargetAlive();
            }
        }
    }

    function _ensureTaskModel() {
        if (taskModelObj) return true;
        try {
            taskModelObj = Qt.createQmlObject(
                'import org.kde.taskmanager as TM; TM.TasksModel { filterByScreen: false; filterByVirtualDesktop: false; filterByActivity: false }',
                recorder, "MeetingRecTasks"
            );
            return !!taskModelObj;
        } catch (e) {
            available = false;
            console.warn("MeetingWindowRecorder: TasksModel create failed:", e);
            return false;
        }
    }

    function _roleId(tm, wantedName, fallbackRole) {
        try {
            if (tm && typeof tm.roleNames === "function") {
                const roles = tm.roleNames();
                for (const key in roles) {
                    if (String(roles[key]) === wantedName) return Number(key);
                }
            }
        } catch (e) {}
        return fallbackRole;
    }

    function resolveMeetingWindow() {
        if (!_ensureTaskModel() || !taskModelObj || typeof taskModelObj.rowCount !== "function") {
            return { uuid: "", title: "" };
        }
        const winRole = _roleId(taskModelObj, "WinIdList", 262);
        const appIdRole = _roleId(taskModelObj, "AppId", 257);
        const appNameRole = _roleId(taskModelObj, "AppName", 258);
        const pidRole = _roleId(taskModelObj, "AppPid", 293);
        const activeRole = _roleId(taskModelObj, "IsActive", 272);

        const plat = String((rootItem && rootItem.meetingPlatform) || "").toLowerCase();
        const appName = String((rootItem && rootItem.meetingAppName) || "").toLowerCase();
        const clientApp = String((rootItem && rootItem.meetingClientApp) || "").toLowerCase();
        const cleanClient = clientApp.replace(/\.desktop$/g, "");
        const clientToks = _clientTokens(clientApp);
        const detail = String((rootItem && rootItem.meetingDetailText) || "").toLowerCase();
        const liveDetail = String((rootItem && rootItem.meetingLiveDetail) || "").toLowerCase();
        const stateTitle = String((rootItem && rootItem.meetingState && rootItem.meetingState.title) || "").toLowerCase();
        const winTitle = String((rootItem && rootItem.contextState && rootItem.contextState.windowMeetingTitle) || "").toLowerCase();
        const clues = [];
        for (const c of [detail, liveDetail, stateTitle, winTitle]) {
            if (c.length >= 3 && clues.indexOf(c) < 0) clues.push(c);
        }
        const winActive = !!(rootItem && rootItem.contextState && rootItem.contextState.meetingWindowActive === true);
        const ctxPid = winActive ? Number((rootItem && rootItem.contextState && rootItem.contextState.windowMeetingPid) || 0) : 0;
        const statePid = Number((rootItem && rootItem.meetingState && rootItem.meetingState.pid) || 0);
        const isChatOrCallPlat = (plat === "call" || plat === "discord");

        let bestUuid = "";
        let bestTitle = "";
        let bestScore = 0;

        try {
            const rows = taskModelObj.rowCount();
            for (let i = 0; i < rows; i++) {
                const idx = taskModelObj.index(i, 0);
                const cap = String(taskModelObj.data(idx, 0) || "");
                const aid = String(taskModelObj.data(idx, appIdRole) || "");
                const aname = String(taskModelObj.data(idx, appNameRole) || "");
                const pid = Number(taskModelObj.data(idx, pidRole) || 0);
                const wins = taskModelObj.data(idx, winRole);
                const isAct = taskModelObj.data(idx, activeRole) === true;

                if (!wins || !wins.length || typeof wins[0] !== "string" || wins[0].length < 8) continue;
                const capLow = cap.toLowerCase();
                const aidLow = aid.toLowerCase().replace(/\.desktop$/g, "");
                const anameLow = aname.toLowerCase();
                const hay = capLow + " " + aidLow + " " + anameLow;
                if (/^efon\s/.test(capLow) || aidLow.indexOf("plasmashell") >= 0) continue;
                // Messaging PWAs/apps (WhatsApp/Telegram/Discord/Signal) must never be picked as a web conference recording window.
                if (!isChatOrCallPlat && /\b(whatsapp|telegram|signal|skype|discord|vesktop)\b/.test(hay) && cleanClient.indexOf("whatsapp") < 0) continue;

                let score = 0;
                for (const clue of clues) {
                    if (capLow.indexOf(clue) >= 0) { score += 110; break; }
                }
                if (plat === "zoom" && (/\bzoom\b|personal\s+meeting\s+room|web['’]?de\s+zoom/.test(hay) || aidLow.indexOf("zoom") >= 0)) score += 75;
                else if (plat === "meet" && (hay.indexOf("meet -") >= 0 || hay.indexOf("meet.google") >= 0 || hay.indexOf("google meet") >= 0)) score += 75;
                else if (plat === "teams" && hay.indexOf("teams") >= 0) score += 75;
                else if (plat === "webex" && hay.indexOf("webex") >= 0) score += 75;
                else if (plat === "jitsi" && hay.indexOf("jitsi") >= 0) score += 75;
                else if (plat === "bbb" && hay.indexOf("bigbluebutton") >= 0) score += 75;
                else if (plat === "slack" && hay.indexOf("slack") >= 0) score += 75;
                else if (plat === "discord" && /(discord|vesktop|armcord|webcord|dorion)/.test(hay)) score += 75;
                else if (plat === "browser" && /(canlı\s*(?:ders|toplantı)|toplantı|whereby|gather\.town|zoom|meet|teams|personal\s+meeting\s+room)/.test(hay)) score += 70;

                if (appName.length >= 3 && appName !== "toplantı" && hay.indexOf(appName) >= 0) score += 35;
                if (cleanClient.length >= 2 && (aidLow === cleanClient || aidLow.indexOf(cleanClient) >= 0 || anameLow.indexOf(cleanClient) >= 0)) score += 55;
                else if (clientToks.length > 0 && clientToks.some(tok => (aidLow + " " + anameLow).indexOf(tok) >= 0)) score += 42;
                if ((ctxPid > 0 && pid === ctxPid) || (statePid > 0 && pid === statePid)) score += 60;
                if (score > 0 && isAct) score += 5;

                if (score > bestScore) {
                    bestScore = score;
                    bestUuid = wins[0];
                    bestTitle = cap || aname || "Toplantı";
                }
            }
        } catch (e) {}

        return bestScore >= 25 ? { uuid: bestUuid, title: bestTitle } : { uuid: "", title: "" };
    }

    function _teardownObjects() {
        _startWatchdog.stop();
        _stopGuardTimer.stop();
        _resetElapsedClock();
        if (recObj) { recObj.destroy(); recObj = null; }
        if (reqObj) { reqObj.destroy(); reqObj = null; }
    }

    function _finishRecording(saved, errText) {
        const discarded = _discardPending === true;
        const discardedPath = String(saved || outputPath || "");
        const finalPath = discarded ? "" : (saved || "");
        const err = errText || "";
        _discardPending = false;
        stopping = false;
        paused = false;
        active = false;
        autoStarted = false;
        allowFallbackPicker = true;
        _streamStarted = false;
        _resetElapsedClock();
        targetUuid = "";
        outputPath = "";
        if (finalPath !== "") lastSavedPath = finalPath;
        lastError = err;
        _teardownObjects();
        if (discarded) {
            if (rootItem && typeof rootItem.handleMeetingRecordingDiscarded === "function") {
                rootItem.handleMeetingRecordingDiscarded(discardedPath, err);
            } else if (rootItem && typeof rootItem.handleMeetingRecordingStopped === "function") {
                rootItem.handleMeetingRecordingStopped("", err);
            }
            return;
        }
        if (rootItem && typeof rootItem.handleMeetingRecordingStopped === "function") {
            rootItem.handleMeetingRecordingStopped(finalPath, err);
        }
    }

    function _beginWithWindow(winInfo, outFile) {
        try {
            targetUuid = winInfo.uuid;
            targetTitle = winInfo.title || (rootItem ? rootItem.meetingNoteDisplayName : "Toplantı");
            outputPath = outFile;
            lastError = "";
            _resetElapsedClock();
            paused = false;
            _discardPending = false;
            _streamStarted = false;
            active = true;
            stopping = false;

            reqObj = Qt.createQmlObject(
                'import org.kde.taskmanager as TM; TM.ScreencastingRequest {}',
                recorder, "MeetingRecReq"
            );
            recObj = Qt.createQmlObject(
                'import org.kde.pipewire.record as PR; PR.PipeWireRecord { encoder: PR.PipeWireRecord.H264Main; recordSystemAudio: true; recordMicrophone: true }',
                recorder, "MeetingRecStream"
            );
            recObj.output = outFile;

            let startedStream = false;
            reqObj.nodeIdChanged.connect(function() {
                if (!reqObj || !recObj) return;
                const nid = Number(reqObj.nodeId || 0);
                if (nid > 0 && recorder.active && !recorder.stopping && !startedStream) {
                    startedStream = true;
                    recorder._streamStarted = true;
                    _startWatchdog.stop();
                    recObj.nodeId = nid;
                    recObj.start();
                    _startElapsedClock();
                    console.info("MeetingWindowRecorder: PipeWire started nodeId=" + nid + " out=" + recorder.outputPath);
                }
            });
            recObj.stateChanged.connect(function() {
                if (!recObj) return;
                // State enum: Idle = 0, Recording = 1, Rendering = 2, Paused = 3
                const st = Number(recObj.state);
                if (st === 3) {
                    recorder.paused = true;
                    recorder._pauseElapsedClock();
                } else if (st === 1) {
                    recorder.paused = false;
                    recorder._startElapsedClock();
                }
                if ((recorder.stopping || recorder._streamStarted) && st === 0) {
                    recorder._finishRecording(recorder.outputPath, "");
                }
            });
            recObj.errorFound.connect(function(err) {
                console.warn("MeetingWindowRecorder: PipeWire error:", err);
                recorder._finishRecording("", String(err || "Pencere kaydı başlatılamadı."));
            });

            _startWatchdog.restart();
            reqObj.uuid = targetUuid;
            if (Number(reqObj.nodeId || 0) > 0 && !startedStream) {
                startedStream = true;
                recorder._streamStarted = true;
                _startWatchdog.stop();
                recObj.nodeId = Number(reqObj.nodeId);
                recObj.start();
                _startElapsedClock();
                console.info("MeetingWindowRecorder: PipeWire immediate nodeId=" + reqObj.nodeId + " out=" + outFile);
            }
        } catch (e) {
            console.warn("MeetingWindowRecorder: beginWithWindow failed:", e);
            available = false;
            _teardownObjects();
            active = false;
            stopping = false;
            targetUuid = "";
            if (allowFallbackPicker && rootItem && typeof rootItem.handleMeetingRecordingFallback === "function") {
                autoStarted = false;
                allowFallbackPicker = true;
                rootItem.handleMeetingRecordingFallback();
            } else {
                _finishRecording("", allowFallbackPicker ? "PipeWire pencere kaydı kullanılamıyor." : "");
            }
        }
    }

    function _tryResolveNow() {
        if (!_awaitingResolve || active || stopping) return;
        const match = resolveMeetingWindow();
        if (match.uuid !== "") {
            _awaitingResolve = false;
            _retryTimer.stop();
            console.info("MeetingWindowRecorder: matched window uuid=" + match.uuid + " title=" + match.title);
            _beginWithWindow(match, _pendingOutputPath);
        }
    }

    function startRecording(outFile, isAuto) {
        if (active || stopping || !outFile) return;
        autoStarted = isAuto === true;
        allowFallbackPicker = !autoStarted;
        _pendingOutputPath = String(outFile);
        _awaitingResolve = true;
        _resolveRetries = 0;
        _fallbackTriggered = false;
        if (!_ensureTaskModel()) {
            _awaitingResolve = false;
            if (allowFallbackPicker && rootItem && typeof rootItem.handleMeetingRecordingFallback === "function") {
                rootItem.handleMeetingRecordingFallback();
            } else {
                autoStarted = false;
                allowFallbackPicker = true;
                _finishRecording("", "");
            }
            return;
        }
        const match = resolveMeetingWindow();
        if (match.uuid !== "") {
            _awaitingResolve = false;
            console.info("MeetingWindowRecorder: immediate window uuid=" + match.uuid + " title=" + match.title);
            _beginWithWindow(match, _pendingOutputPath);
        } else {
            _retryTimer.restart();
        }
    }

    function pauseRecording() {
        if (!active || stopping || paused || !recObj) return;
        try {
            if (typeof recObj.pause === "function") {
                recObj.pause();
                paused = true;
                _pauseElapsedClock();
            }
        } catch (e) {}
    }

    function resumeRecording() {
        if (!active || stopping || !paused || !recObj) return;
        try {
            if (typeof recObj.resume === "function") {
                recObj.resume();
                paused = false;
                _startElapsedClock();
            }
        } catch (e) {}
    }

    function togglePauseRecording() {
        if (paused) resumeRecording();
        else pauseRecording();
    }

    function discardRecording() {
        stopRecording(true);
    }

    function stopRecording(discard) {
        _awaitingResolve = false;
        if (discard === true) _discardPending = true;
        if (!active && !stopping) {
            _discardPending = false;
            return;
        }
        _startWatchdog.stop();
        _retryTimer.stop();
        if (!recObj || (recObj.active !== true && Number(recObj.state || 0) === 0)) {
            _finishRecording(_streamStarted ? outputPath : "", "");
            return;
        }
        stopping = true;
        paused = false;
        _pauseElapsedClock();
        _stopGuardTimer.restart();
        try {
            recObj.stop();
        } catch (e) {
            _finishRecording(outputPath, "");
        }
    }

    property var _retryTimer: Timer {
        interval: 250; repeat: false
        onTriggered: {
            if (!recorder._awaitingResolve || recorder.active || recorder.stopping) return;
            const match = recorder.resolveMeetingWindow();
            if (match.uuid !== "") {
                recorder._awaitingResolve = false;
                console.info("MeetingWindowRecorder: delayed match uuid=" + match.uuid + " title=" + match.title);
                recorder._beginWithWindow(match, recorder._pendingOutputPath);
                return;
            }
            recorder._resolveRetries++;
            if (recorder._resolveRetries < 16) {
                recorder._retryTimer.restart();
            } else {
                recorder._awaitingResolve = false;
                console.warn("MeetingWindowRecorder: no matching window after retries; rows=" + (recorder.taskModelObj ? recorder.taskModelObj.rowCount() : -1));
                if (recorder.allowFallbackPicker && recorder.rootItem && typeof recorder.rootItem.handleMeetingRecordingFallback === "function") {
                    recorder.rootItem.handleMeetingRecordingFallback();
                } else {
                    recorder.autoStarted = false;
                    recorder.allowFallbackPicker = true;
                    recorder.lastError = "";
                }
            }
        }
    }

    property var _startWatchdog: Timer {
        interval: 3800; repeat: false
        onTriggered: {
            if (recorder.active && !recorder.stopping && (!recorder.recObj || recorder.recObj.active !== true)) {
                recorder._teardownObjects();
                recorder.active = false;
                recorder.stopping = false;
                recorder.targetUuid = "";
                if (recorder.allowFallbackPicker && !recorder._fallbackTriggered && recorder.rootItem && typeof recorder.rootItem.handleMeetingRecordingFallback === "function") {
                    recorder._fallbackTriggered = true;
                    recorder.rootItem.handleMeetingRecordingFallback();
                } else {
                    recorder._finishRecording("", recorder.allowFallbackPicker ? "Pencere akışı yanıt vermedi." : "");
                }
            }
        }
    }

    property var _stopGuardTimer: Timer {
        interval: 4500; repeat: false
        onTriggered: {
            if (recorder.stopping) {
                recorder._finishRecording(recorder.outputPath, "");
            }
        }
    }

    property var _elapsedTimer: Timer {
        interval: 500; repeat: true
        onTriggered: recorder._syncElapsed()
    }

    Component.onDestruction: {
        if (active && recObj && Number(recObj.state || 0) !== 0 && typeof recObj.stop === "function") {
            try { recObj.stop(); } catch (e) {}
        }
        _teardownObjects();
    }
}
