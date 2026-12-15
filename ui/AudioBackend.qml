import QtQuick
import org.kde.plasma.private.volume as PA
import "native" as Native

QtObject {
    id: audio
    property bool routeOsd: false
    property var config: PA.GlobalConfig {}
    property bool routingApplied: false
    property bool originalVolumeOsd: true
    property bool originalMuteOsd: true
    function applyOsdRouting(enabled) {
        if (enabled) {
            if (!routingApplied) {
                originalVolumeOsd = true;
                originalMuteOsd = true;
                config.volumeOsd = false;
                config.muteOsd = false;
                config.save();
                routingApplied = true;
            }
        } else {
            config.volumeOsd = true;
            config.muteOsd = true;
            config.save();
            routingApplied = false;
        }
    }
    onRouteOsdChanged: applyOsdRouting(routeOsd)
    Component.onCompleted: {
        applyOsdRouting(routeOsd);
        refreshAppList();
    }
    Component.onDestruction: {
        if (routingApplied) {
            config.volumeOsd = originalVolumeOsd;
            config.muteOsd = originalMuteOsd;
            config.save();
        }
    }
    property var streams: PA.SinkInputModel { id: streamsModel }
    property var sinks: PA.SinkModel { id: sinks }
    property int revision: 0
    property int appRevision: 0

    readonly property var sink: {
        const dependency = revision;
        let fallback = null;
        for (let i = 0; i < sinks.count; ++i) {
            const idx = sinks.index(i, 0);
            const device = sinks.data(idx, sinks.role("PulseObject"));
            if (!fallback) fallback = device;
            if (sinks.data(idx, sinks.role("Default"))) return device;
        }
        return fallback;
    }
    readonly property bool available: sink !== null
    readonly property bool muted: available ? sink.muted : false
    readonly property int percent: available ? Math.round(sink.volume / PA.PulseAudio.NormalVolume * 100) : 0
    readonly property string description: available ? sink.description : "No audio output found"
    readonly property string defaultSinkName: available && sink.name ? String(sink.name) : _wpDefaultSinkName
    signal feedbackRequested()
    property bool feedback: false
    property var reset: Timer { interval: 1800; onTriggered: audio.feedback = false }
    property var changes: Connections {
        target: sinks
        function onDataChanged() { audio.revision++; }
        function onCountChanged() { audio.revision++; }
        function onModelReset() { audio.revision++; }
    }
    // Input (microphone): same pattern as the output sink. The native SystemIndicators already shows the mic OSD.
    property var sources: PA.SourceModel { id: sources }
    property int sourceRevision: 0
    readonly property var source: {
        const dependency = sourceRevision;
        let fallback = null;
        for (let i = 0; i < sources.count; ++i) {
            const idx = sources.index(i, 0);
            const device = sources.data(idx, sources.role("PulseObject"));
            if (sources.data(idx, sources.role("Default"))) return device;
            const name = String(sources.data(idx, sources.role("Name")) || "");
            if (!fallback && !name.endsWith(".monitor")) fallback = device;
        }
        return fallback;
    }
    readonly property bool micAvailable: source !== null
    readonly property bool micMuted: micAvailable ? source.muted : false
    readonly property int micPercent: micAvailable ? Math.round(source.volume / PA.PulseAudio.NormalVolume * 100) : 0
    readonly property string micDescription: micAvailable ? source.description : "No microphone found"
    property var sourceChanges: Connections {
        target: sources
        function onDataChanged() { audio.sourceRevision++; }
        function onCountChanged() { audio.sourceRevision++; }
        function onModelReset() { audio.sourceRevision++; }
    }
    function setMicPercent(value) {
        if (!micAvailable) return;
        source.volume = Math.round(Math.max(0, Math.min(100, value)) * PA.PulseAudio.NormalVolume / 100);
    }
    function toggleMicMute() { if (micAvailable) source.muted = !source.muted; }
    property var deviceChanges: Connections {
        target: audio.sink
        function onVolumeChanged() { audio.showFeedback(); }
        function onMutedChanged() { audio.showFeedback(); }
    }

    function _toJsList(raw) {
        if (!raw) return [];
        if (Array.isArray(raw)) return raw;
        if (typeof raw.length === "number") {
            const out = [];
            for (let i = 0; i < raw.length; i++) out.push(raw[i]);
            return out;
        }
        return [];
    }

    function _toJsObj(raw) {
        if (!raw || typeof raw !== "object") return ({});
        const out = {};
        for (const k in raw) out[k] = raw[k];
        return out;
    }

    property var _appAudioRaw: []
    property var _savedRoutesMap: ({})
    property string _wpDefaultSinkName: ""
    property var _localOverrides: ({})
    property var _pendingPropActs: ({})
    property var _queuedActs: []

    property var _audioAppsTools: Native.LinuxTools {
        helper: Qt.resolvedUrl("../code/linux_tools.py")
        onChanged: {
            if (busy || error || !data) return;
            if (data.kind === "audio_apps" || data.kind === "audio_route_app" || data.kind === "audio_set_app_props") {
                audio._applyAudioAppsPayload(data);
            }
        }
    }

    property var _audioActTools: Native.LinuxTools {
        helper: Qt.resolvedUrl("../code/linux_tools.py")
        onChanged: {
            if (busy) return;
            if (!error && data && (data.kind === "audio_apps" || data.kind === "audio_route_app" || data.kind === "audio_set_app_props")) {
                audio._applyAudioAppsPayload(data);
            }
            if (audio._queuedActs.length > 0) {
                const next = audio._queuedActs[0];
                audio._queuedActs = audio._queuedActs.slice(1);
                act(next.kind, next.op, next.payload);
            }
        }
    }

    function _sendAudioAct(op, payloadObj) {
        const json = JSON.stringify(payloadObj || {});
        if (!_audioActTools.busy) {
            _audioActTools.act("audio_apps", op, json);
        } else {
            _queuedActs = _queuedActs.concat([{ kind: "audio_apps", op: op, payload: json }]);
        }
    }

    function _applyAudioAppsPayload(data) {
        const list = _toJsList(data.items);
        const mapped = [];
        for (let i = 0; i < list.length; i++) {
            const it = list[i];
            if (!it) continue;
            const rk = _toJsList(it.routeKeys).map(x => String(x || "")).filter(Boolean);
            mapped.push({
                id: String(it.id || ""),
                label: String(it.label || it.appName || "Uygulama"),
                appName: String(it.appName || it.label || ""),
                binary: String(it.binary || ""),
                routeKeys: rk.length ? rk : [String(it.label || "")],
                icon: String(it.icon || "application-x-executable"),
                active: it.active === true,
                running: it.running === true,
                volumePercent: Number(it.volumePercent !== undefined ? it.volumePercent : 100),
                muted: it.muted === true,
                targetSinkName: String(it.targetSinkName || ""),
                pinnedSinkName: String(it.pinnedSinkName || "")
            });
        }
        _appAudioRaw = mapped;
        _savedRoutesMap = _toJsObj(data.savedRoutes);
        if (data.defaultSink) _wpDefaultSinkName = String(data.defaultSink);
        if (!_audioActTools.busy && _queuedActs.length === 0 && Object.keys(_pendingPropActs).length === 0) {
            _localOverrides = ({});
        }
        appRevision++;
        Qt.callLater(enforcePinnedRoutes);
    }

    function refreshAppList() {
        if (!_audioAppsTools.busy) {
            _audioAppsTools.refresh("audio_apps");
        }
    }

    property var _appsRefreshDebounce: Timer {
        interval: 250
        repeat: false
        onTriggered: audio.refreshAppList()
    }

    property var _propsActTimer: Timer {
        interval: 160
        repeat: false
        onTriggered: {
            const pend = audio._pendingPropActs;
            audio._pendingPropActs = ({});
            for (const cid in pend) {
                audio._sendAudioAct("audio_set_app_props", pend[cid]);
            }
        }
    }

    property var _streamChanges: Connections {
        target: streamsModel
        function onCountChanged() {
            audio.appRevision++;
            audio._appsRefreshDebounce.restart();
            Qt.callLater(audio.enforcePinnedRoutes);
        }
        function onModelReset() {
            audio.appRevision++;
            audio._appsRefreshDebounce.restart();
            Qt.callLater(audio.enforcePinnedRoutes);
        }
        function onDataChanged() {
            audio.appRevision++;
            Qt.callLater(audio.enforcePinnedRoutes);
        }
    }

    function sinkByIndex(index) {
        const dependency = revision;
        for (let i = 0; i < sinks.count; i++) {
            const idx = sinks.index(i, 0);
            const device = sinks.data(idx, sinks.role("PulseObject"));
            if (device && device.index === index) return device;
        }
        return null;
    }

    function sinkByName(name) {
        const dependency = revision;
        const target = String(name || "").trim();
        if (!target) return null;
        for (let i = 0; i < sinks.count; i++) {
            const idx = sinks.index(i, 0);
            const device = sinks.data(idx, sinks.role("PulseObject"));
            const n = String(sinks.data(idx, sinks.role("Name")) || (device ? device.name : "") || "");
            if (n === target) return device;
        }
        return null;
    }

    function sinkNameByIndex(index) {
        const dev = sinkByIndex(index);
        if (!dev) return "";
        return String(dev.name || "");
    }

    function sinkDescription(index) {
        const dev = sinkByIndex(index);
        return dev ? String(dev.description || dev.name || "") : "Select output";
    }

    function sinkDescriptionByName(name) {
        const dev = sinkByName(name);
        return dev ? String(dev.description || dev.name || "") : "";
    }

    function shortSinkLabel(sinkName, desc, isPinned) {
        if (!isPinned) return "Output ⌄";
        const d = String(desc || sinkName || "").toLowerCase();
        const s = String(sinkName || "").toLowerCase();
        if (s.indexOf("pci-") >= 0 && (s.indexOf("analog") >= 0 || d.indexOf("analog") >= 0)) return "Speakers ⌄";
        if (d.indexOf("sohbet") >= 0 || d.indexOf("chat") >= 0 || s.indexOf("chat") >= 0) return "Chat ⌄";
        if (d.indexOf("oyun") >= 0 || d.indexOf("game") >= 0 || s.indexOf("game") >= 0) return "Game ⌄";
        if (d.indexOf("hdmi") >= 0 || d.indexOf("displayport") >= 0 || s.indexOf("hdmi") >= 0) return "Monitor ⌄";
        const cleaned = String(desc || "Custom")
            .replace(/\b(Analog Stereo|Controller|High Definition|Audio|Digital Stereo)\b/gi, "")
            .replace(/\s+/g, " ")
            .trim();
        const shortTxt = cleaned.length > 9 ? (cleaned.slice(0, 8) + "…") : (cleaned || "Custom");
        return shortTxt + " ⌄";
    }

    function _findRawMatch(appName, binary, portalId) {
        const lowA = String(appName || "").trim().toLowerCase();
        const lowB = String(binary || "").trim().toLowerCase();
        const lowP = String(portalId || "").trim().toLowerCase();
        for (let i = 0; i < _appAudioRaw.length; i++) {
            const it = _appAudioRaw[i];
            if (!it) continue;
            if (lowB && lowB !== "wine-preloader" && it.binary && it.binary.toLowerCase() === lowB) return it;
            for (let j = 0; j < it.routeKeys.length; j++) {
                const k = String(it.routeKeys[j] || "").toLowerCase();
                if (k && (k === lowA || (lowP && k === lowP))) return it;
            }
        }
        return null;
    }

    function _savedRouteForProps(appName, binary, portalId) {
        const lowA = String(appName || "").trim().toLowerCase();
        const lowB = String(binary || "").trim().toLowerCase();
        const lowP = String(portalId || "").trim().toLowerCase();
        for (const cid in _savedRoutesMap) {
            const rule = _savedRoutesMap[cid];
            if (!rule || !rule.sinkName) continue;
            const rBin = String(rule.binary || "").toLowerCase();
            if (lowB && lowB !== "wine-preloader" && rBin === lowB) return String(rule.sinkName);
            const rKeys = _toJsList(rule.routeKeys);
            for (let j = 0; j < rKeys.length; j++) {
                const k = String(rKeys[j] || "").toLowerCase();
                if (k && (k === lowA || (lowP && k === lowP))) return String(rule.sinkName);
            }
        }
        return "";
    }

    function enforcePinnedRoutes() {
        if (!streamsModel || !sinks) return;
        for (let i = 0; i < streamsModel.count; i++) {
            const idx = streamsModel.index(i, 0);
            const st = streamsModel.data(idx, streamsModel.role("PulseObject"));
            if (!st) continue;
            const props = (streamsModel.data(idx, streamsModel.role("Properties")) || (st.properties ? st.properties : {})) || {};
            const appName = String(props["application.name"] || "");
            const binary = String(props["application.process.binary"] || "");
            const portalId = String(props["pipewire.access.portal.app_id"] || props["application.id"] || "");
            const targetSinkName = _savedRouteForProps(appName, binary, portalId);
            if (!targetSinkName) continue;
            const targetSink = sinkByName(targetSinkName);
            if (targetSink && st.deviceIndex !== targetSink.index) {
                st.deviceIndex = targetSink.index;
            }
        }
    }

    readonly property var appEntries: {
        const _rev = revision;
        const _appRev = appRevision;
        const result = [];
        const claimedIds = {};
        const defName = defaultSinkName;
        const defDesc = available && sink ? String(sink.description || sink.name || "") : "Varsayılan çıkış";

        if (streamsModel && streamsModel.count !== undefined) {
            for (let i = 0; i < streamsModel.count; i++) {
                const idx = streamsModel.index(i, 0);
                const st = streamsModel.data(idx, streamsModel.role("PulseObject"));
                if (!st) continue;
                const props = (streamsModel.data(idx, streamsModel.role("Properties")) || (st.properties ? st.properties : {})) || {};
                const clientObj = streamsModel.data(idx, streamsModel.role("Client"));
                const rawName = String(props["application.name"] || (clientObj ? clientObj.name : "") || streamsModel.data(idx, streamsModel.role("Name")) || "Uygulama");
                if (rawName === "Efon Audio Control") continue;
                const binary = String(props["application.process.binary"] || "");
                const portalId = String(props["pipewire.access.portal.app_id"] || props["application.id"] || "");
                const rawMatch = _findRawMatch(rawName, binary, portalId);
                const cid = rawMatch ? rawMatch.id : ("stream:" + i + ":" + rawName.toLowerCase());
                claimedIds[cid] = true;

                const ov = _localOverrides[cid] || null;
                const devIdx = st.deviceIndex;
                const liveSinkName = ov && ov.sinkName !== undefined ? ov.sinkName : sinkNameByIndex(devIdx);
                const explicitSaved = !!(ov ? ov.pinned : (_savedRoutesMap[cid] && _savedRoutesMap[cid].sinkName));
                const pinned = explicitSaved || (!!rawMatch && !!rawMatch.pinnedSinkName && rawMatch.pinnedSinkName !== defName) || (!!liveSinkName && !!defName && liveSinkName !== defName);
                const fullDesc = (liveSinkName ? sinkDescriptionByName(liveSinkName) : "") || sinkDescription(devIdx) || defDesc;
                const icon = (rawMatch && rawMatch.icon)
                    || String(props["application.icon_name"] || streamsModel.data(idx, streamsModel.role("IconName")) || "application-x-executable");
                const rk = rawMatch ? rawMatch.routeKeys : [rawName];

                result.push({
                    id: cid,
                    label: rawMatch ? rawMatch.label : rawName,
                    appName: rawMatch ? rawMatch.appName : rawName,
                    binary: rawMatch ? rawMatch.binary : binary,
                    routeKeys: rk,
                    iconName: icon,
                    device: st,
                    active: true,
                    running: true,
                    volumePercent: Math.round(st.volume / PA.PulseAudio.NormalVolume * 100),
                    muted: st.muted === true,
                    deviceIndex: devIdx,
                    effectiveSinkName: liveSinkName || defName,
                    effectiveSinkDesc: fullDesc,
                    shortSinkLabel: shortSinkLabel(liveSinkName || defName, fullDesc, pinned),
                    pinned: pinned
                });
            }
        }

        for (let j = 0; j < _appAudioRaw.length; j++) {
            const it = _appAudioRaw[j];
            if (!it || claimedIds[it.id]) continue;
            const ov = _localOverrides[it.id] || null;
            const hasSavedRule = !!(_savedRoutesMap[it.id] && _savedRoutesMap[it.id].sinkName);
            const effSinkName = (ov && ov.sinkName !== undefined)
                ? (ov.sinkName || defName)
                : (it.targetSinkName || defName);
            const pinned = ov
                ? (ov.pinned === true)
                : (hasSavedRule || (!!it.pinnedSinkName && !!defName && it.pinnedSinkName !== defName));
            const devObj = sinkByName(effSinkName);
            const fullDesc = (devObj ? String(devObj.description || devObj.name || "") : "") || defDesc;

            result.push({
                id: it.id,
                label: it.label,
                appName: it.appName,
                binary: it.binary,
                routeKeys: it.routeKeys,
                iconName: it.icon || "application-x-executable",
                device: null,
                active: false,
                running: it.running,
                volumePercent: ov && ov.volumePercent !== undefined ? ov.volumePercent : it.volumePercent,
                muted: ov && ov.muted !== undefined ? ov.muted : it.muted,
                deviceIndex: devObj ? devObj.index : -1,
                effectiveSinkName: effSinkName,
                effectiveSinkDesc: fullDesc,
                shortSinkLabel: shortSinkLabel(effSinkName, fullDesc, pinned),
                pinned: pinned
            });
        }
        return result;
    }

    property var preservedStreamRoutes: []
    property var preserveRoutesTimer: Timer {
        interval: 80
        repeat: false
        onTriggered: {
            const list = audio.preservedStreamRoutes || [];
            for (let i = 0; i < list.length; i++) {
                const entry = list[i];
                if (entry && entry.stream && entry.devIdx >= 0 && entry.stream.deviceIndex !== entry.devIdx) {
                    entry.stream.deviceIndex = entry.devIdx;
                }
            }
            audio.preservedStreamRoutes = [];
        }
    }
    function setDefaultSink(sinkObj) {
        if (!sinkObj) return;
        const snapshot = [];
        if (streams) {
            for (let i = 0; i < streams.count; i++) {
                const idx = streams.index(i, 0);
                const st = streams.data(idx, streams.role("PulseObject"));
                if (st && st.deviceIndex >= 0) {
                    snapshot.push({ stream: st, devIdx: st.deviceIndex });
                }
            }
        }
        sinkObj.default = true;
        if (snapshot.length > 0) {
            preservedStreamRoutes = snapshot;
            preserveRoutesTimer.restart();
        }
        _appsRefreshDebounce.restart();
    }
    function routeStream(stream, sinkObj) {
        if (!stream || !sinkObj) return;
        // PulseAudioQt moves this sink input; the system default is unchanged.
        stream.deviceIndex = sinkObj.index;
    }

    function _matchesEntryProps(entry, props) {
        if (!entry || !props) return false;
        const sApp = String(props["application.name"] || "");
        const sBin = String(props["application.process.binary"] || "");
        const sId = String(props["pipewire.access.portal.app_id"] || props["application.id"] || "");
        if (entry.binary && entry.binary !== "wine-preloader" && sBin === entry.binary) return true;
        const keys = entry.routeKeys || [];
        for (let i = 0; i < keys.length; i++) {
            if (keys[i] === sApp || (sId && keys[i] === sId)) return true;
        }
        return false;
    }

    function routeApp(appEntry, sinkObj, clearOverride) {
        if (!appEntry) return;
        const isClear = clearOverride === true || !sinkObj;
        const sinkName = isClear ? "" : String(sinkObj.name || "");
        if (!isClear && sinkObj) {
            if (appEntry.device) {
                appEntry.device.deviceIndex = sinkObj.index;
            }
            if (streamsModel) {
                for (let i = 0; i < streamsModel.count; i++) {
                    const idx = streamsModel.index(i, 0);
                    const st = streamsModel.data(idx, streamsModel.role("PulseObject"));
                    const props = (streamsModel.data(idx, streamsModel.role("Properties")) || (st && st.properties ? st.properties : {})) || {};
                    if (st && _matchesEntryProps(appEntry, props)) {
                        st.deviceIndex = sinkObj.index;
                    }
                }
            }
        } else if (isClear && available && sink && appEntry.device) {
            appEntry.device.deviceIndex = sink.index;
        }

        const nextOv = _toJsObj(_localOverrides);
        nextOv[appEntry.id] = Object.assign({}, nextOv[appEntry.id] || {}, {
            sinkName: isClear ? defaultSinkName : sinkName,
            pinned: !isClear
        });
        _localOverrides = nextOv;
        const nextSaved = _toJsObj(_savedRoutesMap);
        if (isClear) {
            delete nextSaved[appEntry.id];
        } else {
            nextSaved[appEntry.id] = {
                sinkName: sinkName,
                appName: appEntry.appName,
                binary: appEntry.binary,
                routeKeys: appEntry.routeKeys
            };
        }
        _savedRoutesMap = nextSaved;
        appRevision++;

        _sendAudioAct("audio_route_app", {
            id: appEntry.id,
            appName: appEntry.appName,
            binary: appEntry.binary,
            routeKeys: appEntry.routeKeys,
            sinkName: sinkName,
            clear: isClear
        });
    }

    function setAppVolume(appEntry, pct) {
        if (!appEntry) return;
        const clamped = Math.max(0, Math.min(200, Math.round(Number(pct) || 0)));
        if (appEntry.device) {
            appEntry.device.volume = Math.round(clamped / 100 * PA.PulseAudio.NormalVolume);
            return;
        }
        const nextOv = _toJsObj(_localOverrides);
        nextOv[appEntry.id] = Object.assign({}, nextOv[appEntry.id] || {}, { volumePercent: clamped });
        _localOverrides = nextOv;
        appRevision++;

        const pend = _toJsObj(_pendingPropActs);
        pend[appEntry.id] = {
            appName: appEntry.appName,
            binary: appEntry.binary,
            routeKeys: appEntry.routeKeys,
            volumePercent: clamped
        };
        _pendingPropActs = pend;
        _propsActTimer.restart();
    }

    function toggleAppMute(appEntry) {
        if (!appEntry) return;
        if (appEntry.device) {
            appEntry.device.muted = !appEntry.device.muted;
            return;
        }
        const nextMuted = !(appEntry.muted === true);
        const nextOv = _toJsObj(_localOverrides);
        nextOv[appEntry.id] = Object.assign({}, nextOv[appEntry.id] || {}, { muted: nextMuted });
        _localOverrides = nextOv;
        appRevision++;

        _sendAudioAct("audio_set_app_props", {
            appName: appEntry.appName,
            binary: appEntry.binary,
            routeKeys: appEntry.routeKeys,
            muted: nextMuted
        });
    }

    function showFeedback() { feedback = true; reset.restart(); feedbackRequested(); }
    function setPercent(value) {
        if (!available) return;
        sink.volume = Math.round(Math.max(0, Math.min(100, value)) * PA.PulseAudio.NormalVolume / 100);
    }
    function toggleMute() { if (available) sink.muted = !sink.muted; }
}
