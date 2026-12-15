import QtQuick

QtObject {
    id: backend
    readonly property var _bridge: (typeof winBrightnessBridge !== "undefined" && winBrightnessBridge) ? winBrightnessBridge : null
    signal feedbackRequested()

    readonly property bool available: _bridge ? Boolean(_bridge.available) : false
    readonly property int percent: _bridge ? Math.max(5, Math.min(100, Number(_bridge.percent || 80))) : 80
    readonly property int stepPercent: 5
    property double suppressFeedbackUntilMs: 0

    function clampPercent(value) {
        return Math.max(5, Math.min(100, Math.round(Number(value) || 0)));
    }
    function setPercent(value) {
        if (!available || !_bridge) return;
        const pct = clampPercent(value);
        _bridge.setPercent(pct);
    }
    function setPercentSilent(value) {
        if (!available || !_bridge) return;
        suppressFeedbackUntilMs = Date.now() + 500;
        const pct = clampPercent(value);
        _bridge.setPercentSilent(pct);
    }

    property var _bridgeConn: Connections {
        target: backend._bridge
        function onFeedbackRequested() {
            if (Date.now() >= backend.suppressFeedbackUntilMs) {
                backend.feedbackRequested();
            }
        }
    }
}
