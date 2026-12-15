import QtQml.Models
import QtQuick

ListModel {
    id: sinkModel
    readonly property bool _hasBridge: typeof winAudioBridge !== "undefined" && winAudioBridge !== null
    property var _mainSink: QtObject {
        id: sinkObj
        property bool _syncing: false
        property int index: 0
        property string name: "default"
        property string description: "Hoparlör"
        property int volume: 32768
        property bool muted: false
        property bool hasVolume: true

        function _pull() {
            if (!sinkModel._hasBridge) return;
            _syncing = true;
            volume = Math.round(winAudioBridge.percent / 100 * 65536);
            muted = winAudioBridge.muted;
            description = winAudioBridge.description || "Hoparlör";
            _syncing = false;
        }

        Component.onCompleted: _pull()
        onVolumeChanged: if (!_syncing && sinkModel._hasBridge) {
            const targetPct = Math.round(volume / 65536 * 100);
            if (Math.abs(targetPct - winAudioBridge.percent) >= 1) winAudioBridge.setPercent(targetPct);
        }
        onMutedChanged: if (!_syncing && sinkModel._hasBridge) {
            if (muted !== winAudioBridge.muted) winAudioBridge.toggleMute();
        }
        property var _bridgeConn: Connections {
            target: sinkModel._hasBridge ? winAudioBridge : null
            function onStateChanged() { sinkObj._pull(); }
        }
    }
    property var defaultSink: _hasBridge && winAudioBridge.available ? _mainSink : null
    property var preferredSink: defaultSink
}
