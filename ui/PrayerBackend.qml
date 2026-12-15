// SPDX-License-Identifier: GPL-3.0-or-later
// Prayer schedule tracker, StandBy adhan trigger, "Kıldım" persistence, and per-missed-hour screen blackout penalty.
import QtQuick
import "native" as Native

Item {
    id: prayer
    visible: false

    property var rootItem: null
    property bool reminderEnabled: true
    property string city: "İstanbul"
    property string latitudeText: "41.0082"
    property string longitudeText: "28.9784"
    property int approachMinutes: 20
    property bool standbyEnabled: true
    property int standbyDurationSec: 30
    property bool standbyAudio: true
    property bool penaltyEnabled: true

    // Testing & isolation overrides (0 / "" in production).
    property string statePathOverride: ""
    property string cachePathOverride: ""
    property bool offlineOnly: false
    property double testNowMsOverride: 0

    readonly property real latitude: {
        const v = Number(String(latitudeText || "").replace(",", "."));
        return Number.isFinite(v) && Math.abs(v) <= 90 && String(latitudeText || "").trim() !== "" ? v : 41.0082;
    }
    readonly property real longitude: {
        const v = Number(String(longitudeText || "").replace(",", "."));
        return Number.isFinite(v) && Math.abs(v) <= 180 && String(longitudeText || "").trim() !== "" ? v : 28.9784;
    }

    property bool loaded: false
    property string sourceName: ""
    property string todayIso: ""
    property double trackingSinceMs: 0
    property var schedule: []
    property var fardSchedule: []
    property var completedKeys: []
    property var standbyShownKeys: []

    property var currentPrayer: null
    property var nextPrayer: null
    property var primaryPending: null
    property int pendingCount: 0
    property int overdueHours: 0
    property int overdueMinutes: 0
    property string overdueLabel: ""
    property int secondsToNext: -1
    property bool approaching: false
    property bool pendingActive: false

    property bool standbyOpen: false
    property bool standbyIsPreview: false
    property string standbyKey: ""
    property string standbyPrayerLabel: ""
    property string standbyPrayerTime: ""
    property int standbyRemainingSec: 0

    property double nextPenaltyAtMs: 0
    property int penaltyTriggerCount: 0
    property int lastScheduledHours: 0
    property bool _blackoutOwned: false

    signal standbyTriggered(bool preview, string prayerLabel)
    signal penaltyBlackoutExecuted(int hoursOverdue, bool manualTest)

    readonly property bool penaltyActive: reminderEnabled && penaltyEnabled && pendingActive && overdueHours >= 1
    readonly property int penaltyDelayRemainingSec: penaltyActive && nextPenaltyAtMs > 0
        ? Math.max(0, Math.ceil((nextPenaltyAtMs - currentNowMs()) / 1000))
        : -1

    readonly property bool pillVisible: reminderEnabled && approaching
    readonly property bool doneButtonVisible: false
    readonly property string pillText: {
        if (!reminderEnabled || !approaching || !nextPrayer) return "";
        const sec = Math.max(0, Math.floor(secondsToNext));
        const m = Math.floor(sec / 60);
        const s = sec % 60;
        const mmss = String(m).padStart(2, "0") + ":" + String(s).padStart(2, "0");
        return String(nextPrayer.dative || nextPrayer.label || "Ezana") + " " + mmss;
    }

    readonly property string cardTitleText: {
        if (pendingActive && primaryPending) {
            if (overdueHours >= 1) {
                return String(primaryPending.label || "Namaz") + " · " + overdueHours + " saattir kılınmadı";
            }
            return String(primaryPending.label || "Namaz") + " vakti girdi (" + String(primaryPending.time || "") + ")";
        }
        if (approaching && nextPrayer) {
            const mins = Math.max(1, Math.ceil(Math.max(1, secondsToNext) / 60));
            return String(nextPrayer.dative || nextPrayer.label || "Ezana") + " " + mins + " dk · " + String(nextPrayer.time || "");
        }
        if (nextPrayer) {
            return "Sıradaki " + String(nextPrayer.label || "Vakit") + " · " + String(nextPrayer.time || "");
        }
        return "Namaz Vakitleri · " + String(city || "İstanbul");
    }

    readonly property string cardSubtitleText: {
        if (pendingActive && primaryPending) {
            if (overdueHours >= 1) {
                return penaltyEnabled
                    ? ("Saatte bir rastgele ekran kapanır (~" + (penaltyDelayRemainingSec >= 0 ? Math.max(1, Math.ceil(penaltyDelayRemainingSec / 60)) : 5) + " dk)")
                    : "Namazını kılmayı unutma";
            }
            return "Kılınca Kıldım'a dokun · 1sa gecikmede ceza başlar";
        }
        if (nextPrayer && secondsToNext > 0) {
            const h = Math.floor(secondsToNext / 3600);
            const m = Math.floor((secondsToNext % 3600) / 60);
            const durText = h > 0 ? (h + " sa " + m + " dk kaldı") : (Math.max(1, m) + " dk kaldı");
            return (currentPrayer && isKeyDone(currentPrayer.key) ? String(currentPrayer.label) + " kılındı ✓ · " : "") + durText;
        }
        return city + (sourceName ? " · " + sourceName : "");
    }

    function currentNowMs() {
        return testNowMsOverride > 0 ? testNowMsOverride : Date.now();
    }

    function isKeyDone(key) {
        return !!key && completedKeys.indexOf(String(key)) >= 0;
    }

    function _payloadJson(extra) {
        const obj = Object.assign({
            city: String(city || "İstanbul"),
            lat: latitude,
            lon: longitude,
            approachMinutes: Math.max(5, Math.min(120, approachMinutes || 20)),
            standbyWindowSec: 300,
            offlineOnly: offlineOnly
        }, extra || {});
        if (statePathOverride) obj.statePath = statePathOverride;
        if (cachePathOverride) obj.cachePath = cachePathOverride;
        if (testNowMsOverride > 0) obj.nowMs = Math.round(testNowMsOverride);
        return JSON.stringify(obj);
    }

    Native.LinuxTools {
        id: prayerTools
        helper: Qt.resolvedUrl("../code/linux_tools.py")
        onChanged: {
            if (busy || error || !data || data.kind !== "prayer") return;
            prayer._applyResponse(data);
        }
    }

    property var _queuedActs: []
    Native.LinuxTools {
        id: prayerActTools
        helper: Qt.resolvedUrl("../code/linux_tools.py")
        onChanged: {
            if (busy) return;
            if (!error && data && data.kind === "prayer" && prayer._toJsList(data.schedule).length > 0) {
                prayer._applyResponse(data);
            }
            if (prayer._queuedActs.length > 0) {
                const next = prayer._queuedActs[0];
                prayer._queuedActs = prayer._queuedActs.slice(1);
                act(next.kind, next.op, next.payload);
            } else if (!prayerTools.busy) {
                prayerTools.query("prayer", prayer._payloadJson());
            }
        }
    }

    function _sendAct(op, payloadJson) {
        if (prayerActTools.busy) {
            _queuedActs = _queuedActs.concat([{ kind: "prayer", op: op, payload: payloadJson }]);
            return;
        }
        prayerActTools.act("prayer", op, payloadJson);
    }

    function _toJsList(raw) {
        if (!raw || typeof raw !== "object" || typeof raw.length !== "number") return [];
        const out = [];
        for (let i = 0; i < raw.length; i++) out.push(raw[i]);
        return out;
    }

    function _normalizePrayerObj(raw) {
        if (!raw || typeof raw !== "object") return null;
        return Object.assign({}, raw);
    }

    function refresh() {
        if (!reminderEnabled) return;
        if (prayerTools.busy) return;
        prayerTools.query("prayer", _payloadJson());
    }

    function _applyResponse(data) {
        loaded = true;
        sourceName = String(data.source || "");
        todayIso = String(data.today || "");
        trackingSinceMs = Number(data.trackingSinceMs || currentNowMs());
        const schedRaw = _toJsList(data.schedule);
        const fardRaw = _toJsList(data.fardSchedule);
        schedule = schedRaw.map(s => Object.assign({}, s));
        fardSchedule = fardRaw.map(s => Object.assign({}, s));
        completedKeys = _toJsList(data.completedKeys).map(String);
        standbyShownKeys = _toJsList(data.standbyShownKeys).map(String);
        recomputeNow();
    }

    function computeRandomPenaltyMs(hoursOverdue) {
        const h = Math.max(1, Math.floor(hoursOverdue || 1));
        let minMs = 600000;
        let maxMs = 1080000;
        if (h === 2) {
            minMs = 360000;
            maxMs = 660000;
        } else if (h >= 3) {
            minMs = Math.max(180000, Math.round(600000 / h));
            maxMs = Math.max(360000, Math.round(1080000 / h));
        }
        return minMs + Math.floor(Math.random() * Math.max(1, maxMs - minMs + 1));
    }

    function _cancelPenaltyTimers() {
        penaltyScheduleTimer.stop();
        penaltyWarnStepTimer.stop();
        nextPenaltyAtMs = 0;
        lastScheduledHours = 0;
    }

    function _schedulePenalty(forceReschedule) {
        if (!penaltyActive) {
            _cancelPenaltyTimers();
            return;
        }
        if (!forceReschedule && penaltyScheduleTimer.running && overdueHours <= lastScheduledHours) return;
        const delayMs = computeRandomPenaltyMs(overdueHours);
        lastScheduledHours = overdueHours;
        nextPenaltyAtMs = currentNowMs() + delayMs;
        penaltyScheduleTimer.interval = delayMs;
        penaltyScheduleTimer.restart();
    }

    function recomputeNow() {
        if (!reminderEnabled) {
            approaching = false;
            pendingActive = false;
            primaryPending = null;
            overdueHours = 0;
            overdueMinutes = 0;
            overdueLabel = "";
            secondsToNext = -1;
            _cancelPenaltyTimers();
            return;
        }
        const nowMs = currentNowMs();
        const dtNow = new Date(nowMs);
        const isoNow = dtNow.getFullYear() + "-" + String(dtNow.getMonth() + 1).padStart(2, "0") + "-" + String(dtNow.getDate()).padStart(2, "0");
        if (loaded && todayIso && isoNow !== todayIso && !prayerTools.busy && testNowMsOverride <= 0) {
            refresh();
        }
        const slots = fardSchedule || [];
        if (!slots.length) return;

        let cur = null;
        let nxt = null;
        const pending = [];
        for (let i = 0; i < slots.length; i++) {
            const s = slots[i];
            if (!s) continue;
            const st = Number(s.startMs || 0);
            const en = Number(s.endMs || 0);
            if (st <= nowMs && nowMs < en) cur = s;
            if (!nxt && st > nowMs) nxt = s;
            if (st <= nowMs && en > trackingSinceMs && completedKeys.indexOf(String(s.key)) < 0) {
                pending.push(s);
            }
        }

        let pri = null;
        if (cur && completedKeys.indexOf(String(cur.key)) < 0 && Number(cur.endMs || 0) > trackingSinceMs) {
            pri = cur;
        } else if (pending.length > 0) {
            pri = pending[pending.length - 1];
        }

        let oh = 0;
        let om = 0;
        let oLabel = "";
        if (pending.length > 0) {
            let earliestEff = Number.MAX_VALUE;
            let earliestSlot = null;
            for (let i = 0; i < pending.length; i++) {
                const eff = Math.max(Number(pending[i].startMs || 0), trackingSinceMs);
                if (eff < earliestEff) {
                    earliestEff = eff;
                    earliestSlot = pending[i];
                }
            }
            const elapsedMs = Math.max(0, nowMs - earliestEff);
            oh = Math.floor(elapsedMs / 3600000);
            om = Math.floor(elapsedMs / 60000);
            if (earliestSlot) oLabel = String(earliestSlot.label || "");
        }

        const secNext = nxt ? Math.max(0, Math.floor((Number(nxt.startMs || 0) - nowMs) / 1000)) : -1;
        const appMin = Math.max(5, Math.min(120, approachMinutes || 20));
        const appNow = !!(nxt && secNext > 0 && secNext <= appMin * 60);

        currentPrayer = cur;
        nextPrayer = nxt;
        primaryPending = pri;
        pendingCount = pending.length;
        pendingActive = !!pri;
        overdueHours = oh;
        overdueMinutes = om;
        overdueLabel = oLabel;
        secondsToNext = secNext;
        approaching = appNow;

        // Sync active/done status inside today's display schedule without waiting for Python round-trip.
        if (schedule && schedule.length > 0) {
            const nextSched = [];
            for (let i = 0; i < schedule.length; i++) {
                const item = schedule[i];
                const k = String(item.key || "");
                const req = item.required === true;
                nextSched.push(Object.assign({}, item, {
                    passed: Number(item.startMs || 0) <= nowMs,
                    active: !!(cur && String(cur.key) === k),
                    next: !!(nxt && String(nxt.key) === k),
                    done: req && completedKeys.indexOf(k) >= 0
                }));
            }
            schedule = nextSched;
        }

        // Trigger 30s mosque StandBy automatically within first 5 min after adhan starts.
        if (standbyEnabled && cur && completedKeys.indexOf(String(cur.key)) < 0) {
            const curKey = String(cur.key || "");
            const sinceAdhanSec = (nowMs - Number(cur.startMs || 0)) / 1000.0;
            if (sinceAdhanSec >= 0 && sinceAdhanSec <= 300 && Number(cur.startMs || 0) >= trackingSinceMs - 60000) {
                if (standbyShownKeys.indexOf(curKey) < 0 && !standbyOpen) {
                    _openStandbyInternal(curKey, String(cur.label || "Ezan"), String(cur.time || ""), false);
                }
            }
        }

        if (penaltyActive) {
            _schedulePenalty(false);
        } else {
            _cancelPenaltyTimers();
        }
    }

    function _openStandbyInternal(key, label, timeStr, isPreview) {
        if (!isPreview && key && standbyShownKeys.indexOf(key) < 0) {
            standbyShownKeys = standbyShownKeys.concat([key]);
            _sendAct("prayer_mark_standby_shown", _payloadJson({ key: key }));
        }
        standbyIsPreview = isPreview;
        standbyKey = key || (primaryPending ? String(primaryPending.key) : (nextPrayer ? String(nextPrayer.key) : ""));
        standbyPrayerLabel = label || (primaryPending ? String(primaryPending.label) : (nextPrayer ? String(nextPrayer.label) : "Namaz"));
        standbyPrayerTime = timeStr || (primaryPending ? String(primaryPending.time) : (nextPrayer ? String(nextPrayer.time) : ""));
        standbyRemainingSec = Math.max(10, Math.min(90, standbyDurationSec || 30));
        standbyOpen = true;
        standbyCountdownTimer.restart();
        standbyTriggered(isPreview, standbyPrayerLabel);
    }

    function triggerStandbyPreview() {
        const lbl = primaryPending ? String(primaryPending.label) : (nextPrayer ? String(nextPrayer.label) : "Akşam");
        const tm = primaryPending ? String(primaryPending.time) : (nextPrayer ? String(nextPrayer.time) : "");
        const k = primaryPending ? String(primaryPending.key) : (nextPrayer ? String(nextPrayer.key) : "");
        _openStandbyInternal(k, lbl, tm, true);
    }

    function closeStandby() {
        standbyCountdownTimer.stop();
        standbyOpen = false;
        standbyRemainingSec = 0;
    }

    function markDone(optionalKey) {
        const key = String(optionalKey || (primaryPending ? primaryPending.key : (standbyKey || ""))).trim();
        if (!key) {
            closeStandby();
            return;
        }
        if (completedKeys.indexOf(key) < 0) {
            completedKeys = completedKeys.concat([key]);
        }
        if (standbyOpen && (!optionalKey || key === standbyKey || (primaryPending && key === primaryPending.key))) {
            closeStandby();
        }
        recomputeNow();
        if (!penaltyActive) restoreScreenAfterPenalty();
        _sendAct("prayer_mark_done", _payloadJson({ key: key }));
        if (rootItem && typeof rootItem.showIndicator === "function" && (!rootItem.islandVisible)) {
            rootItem.showIndicator("check-circle", "Allah kabul etsin · Kılındı", -1, 100);
        }
    }

    function markUndone(key) {
        const targetKey = String(key || "").trim();
        if (!targetKey) return;
        completedKeys = completedKeys.filter(k => k !== targetKey);
        recomputeNow();
        _sendAct("prayer_mark_undone", _payloadJson({ key: targetKey }));
    }

    function togglePrayerKey(key) {
        if (!key) return;
        if (isKeyDone(key)) markUndone(key);
        else markDone(key);
    }

    function restoreScreenAfterPenalty() {
        penaltyRestoreTimer.stop();
        if (_blackoutOwned) {
            _blackoutOwned = false;
            if (rootItem && rootItem.screenPower && rootItem.screenPower.available && rootItem.screenPower.off) {
                rootItem.screenPower.toggle();
            }
        }
    }

    function triggerPenaltyNow(manualTest) {
        const isManual = manualTest === true;
        if (!isManual) {
            const busyMedia = !!(rootItem && (rootItem.screenRecording === true || rootItem.meetingRecordingActive === true));
            if (busyMedia || standbyOpen) {
                penaltyScheduleTimer.interval = 45000;
                nextPenaltyAtMs = currentNowMs() + 45000;
                penaltyScheduleTimer.restart();
                return;
            }
        }
        const hours = Math.max(1, overdueHours);
        const prayerName = primaryPending ? String(primaryPending.label || "Namaz") : "Namaz";
        if (rootItem && typeof rootItem.showIndicator === "function") {
            const msg = isManual
                ? ("Ceza testi · " + prayerName + " kılınmadıysa ekran kapanır!")
                : (prayerName + " " + hours + " saattir kılınmadı · Namazını kıl!");
            rootItem.showIndicator("prayer", msg, -1, 100);
        }
        penaltyTriggerCount += 1;
        penaltyBlackoutExecuted(hours, isManual);
        penaltyWarnStepTimer.restart();
    }

    Connections {
        target: prayer.rootItem ? prayer.rootItem.screenPower : null
        function onOffChanged() {
            if (prayer.rootItem && prayer.rootItem.screenPower && !prayer.rootItem.screenPower.off && prayer._blackoutOwned) {
                prayer._blackoutOwned = false;
                penaltyRestoreTimer.stop();
            }
        }
    }

    Timer {
        id: standbyCountdownTimer
        interval: 1000
        repeat: true
        onTriggered: {
            if (prayer.standbyRemainingSec > 1) {
                prayer.standbyRemainingSec -= 1;
            } else {
                prayer.closeStandby();
            }
        }
    }

    Timer {
        id: recomputeTimer
        interval: (prayer.standbyOpen || prayer.approaching || prayer.pendingActive) ? 1000 : 15000
        repeat: true
        running: prayer.reminderEnabled
        onTriggered: prayer.recomputeNow()
    }

    Timer {
        id: backendSyncTimer
        interval: 20 * 60 * 1000
        repeat: true
        running: prayer.reminderEnabled && prayer.testNowMsOverride <= 0
        onTriggered: prayer.refresh()
    }

    Timer {
        id: penaltyScheduleTimer
        repeat: false
        onTriggered: {
            if (prayer.penaltyActive) prayer.triggerPenaltyNow(false);
        }
    }

    Timer {
        id: penaltyWarnStepTimer
        interval: 1300
        repeat: false
        onTriggered: {
            const sp = prayer.rootItem ? prayer.rootItem.screenPower : null;
            if (sp && sp.available && !sp.off) {
                prayer._blackoutOwned = true;
                sp.toggle();
                penaltyRestoreTimer.interval = 3800 + Math.floor(Math.random() * 1400);
                penaltyRestoreTimer.restart();
            }
            if (prayer.penaltyActive) {
                prayer._schedulePenalty(true);
            }
        }
    }

    Timer {
        id: penaltyRestoreTimer
        repeat: false
        onTriggered: prayer.restoreScreenAfterPenalty()
    }

    onReminderEnabledChanged: {
        if (reminderEnabled) refresh();
        else {
            closeStandby();
            _cancelPenaltyTimers();
            restoreScreenAfterPenalty();
            recomputeNow();
        }
    }
    onCityChanged: if (loaded) refresh()
    onLatitudeChanged: if (loaded) refresh()
    onLongitudeChanged: if (loaded) refresh()
    onApproachMinutesChanged: recomputeNow()
    onPenaltyEnabledChanged: {
        if (!penaltyEnabled) {
            _cancelPenaltyTimers();
            restoreScreenAfterPenalty();
        } else {
            recomputeNow();
        }
    }

    Component.onCompleted: if (reminderEnabled) refresh()
}
