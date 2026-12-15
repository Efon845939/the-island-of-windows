import QtQuick
import org.kde.plasma.private.brightnesscontrolplugin as Brightness

QtObject {
    id: backend
    property var control: Brightness.KeyboardBrightnessControl { isSilent: true }
    property int lastRaw: -1
    property int lastNonZeroPercent: 100
    property double suppressFeedbackUntilMs: 0
    signal feedbackRequested()
    readonly property bool available: control.isBrightnessAvailable === true && control.brightnessMax > 0
    readonly property int maxLevel: available ? control.brightnessMax : 0
    readonly property int rawValue: available ? control.brightness : 0
    readonly property int percent: available ? percentForLevel(rawValue) : 0
    readonly property int stepPercent: available && maxLevel > 0 ? Math.max(1, Math.ceil(100 / maxLevel)) : 10
    function levelForPercent(value) {
        if (!available || maxLevel <= 0) return 0;
        return Math.round(Math.max(0, Math.min(100, Number(value) || 0)) / 100 * maxLevel);
    }
    function percentForLevel(level) {
        if (!available || maxLevel <= 0) return 0;
        return Math.round(Math.max(0, Math.min(maxLevel, Number(level) || 0)) / maxLevel * 100);
    }
    function clampPercent(value) {
        const clamped = Math.max(0, Math.min(100, Math.round(Number(value) || 0)));
        if (!available || maxLevel <= 0) return clamped;
        return percentForLevel(levelForPercent(clamped));
    }
    function setPercent(value) {
        if (!available) return;
        const level = levelForPercent(value);
        const pct = percentForLevel(level);
        if (pct > 0) lastNonZeroPercent = pct;
        control.brightness = level;
    }
    function setPercentSilent(value) {
        suppressFeedbackUntilMs = Date.now() + 500;
        setPercent(value);
    }
    function toggle() {
        if (!available) return;
        if (percent > 0) setPercent(0);
        else setPercent(lastNonZeroPercent > 0 ? lastNonZeroPercent : 100);
    }
    property var changes: Connections {
        target: backend.control
        function onIsBrightnessAvailableChanged() {
            if (!backend.available) {
                backend.lastRaw = -1;
                return;
            }
            const cur = backend.control.brightness;
            if (backend.lastRaw < 0) backend.lastRaw = cur;
            const curPct = backend.percentForLevel(cur);
            if (curPct > 0) backend.lastNonZeroPercent = curPct;
        }
        function onBrightnessChanged() {
            if (!backend.available) {
                backend.lastRaw = -1;
                return;
            }
            const next = backend.control.brightness;
            const pct = backend.percentForLevel(next);
            if (pct > 0) backend.lastNonZeroPercent = pct;
            if (backend.lastRaw >= 0 && backend.lastRaw !== next && Date.now() >= backend.suppressFeedbackUntilMs) {
                backend.feedbackRequested();
            }
            backend.lastRaw = next;
        }
    }
    Component.onCompleted: {
        if (available) {
            lastRaw = control.brightness;
            const pct = percentForLevel(lastRaw);
            if (pct > 0) lastNonZeroPercent = pct;
        }
    }
}
