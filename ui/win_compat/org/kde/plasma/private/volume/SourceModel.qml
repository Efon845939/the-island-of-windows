import QtQml.Models
import QtQuick

ListModel {
    id: srcModel
    readonly property bool _hasBridge: typeof winAudioBridge !== "undefined" && winAudioBridge !== null
    property var _mainSource: QtObject {
        id: srcObj
        property bool _syncing: false
        property int index: 0
        property string name: "default-mic"
        property string description: "Mikrofon"
        property int volume: 65536
        property bool muted: false

        function _pull() {
            if (!srcModel._hasBridge) return;
            _syncing = true;
            volume = Math.round(winAudioBridge.micPercent / 100 * 65536);
            muted = winAudioBridge.micMuted;
            description = winAudioBridge.micDescription || "Mikrofon";
            _syncing = false;
        }

        Component.onCompleted: _pull()
        onVolumeChanged: if (!_syncing && srcModel._hasBridge) {
            const targetPct = Math.round(volume / 65536 * 100);
            if (Math.abs(targetPct - winAudioBridge.micPercent) >= 1) winAudioBridge.setMicPercent(targetPct);
        }
        onMutedChanged: if (!_syncing && srcModel._hasBridge) {
            if (muted !== winAudioBridge.micMuted) winAudioBridge.toggleMicMute();
        }
        property var _bridgeConn: Connections {
            target: srcModel._hasBridge ? winAudioBridge : null
            function onStateChanged() { srcObj._pull(); }
        }
    }
    property var defaultSource: _hasBridge && winAudioBridge.micAvailable ? _mainSource : null
    property var preferredSource: defaultSource
}
