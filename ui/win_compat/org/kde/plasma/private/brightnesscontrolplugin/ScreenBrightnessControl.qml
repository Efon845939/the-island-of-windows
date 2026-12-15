import QtQuick

QtObject {
    id: brCtrl
    readonly property bool _hasBridge: typeof winBrightnessBridge !== "undefined" && winBrightnessBridge !== null
    property bool _syncing: false
    property bool isBrightnessAvailable: _hasBridge ? winBrightnessBridge.available : true
    property int brightnessMax: 100
    property int brightness: 80
    property bool isSilent: true

    function _pull() {
        if (!_hasBridge) return;
        _syncing = true;
        brightness = winBrightnessBridge.percent;
        _syncing = false;
    }

    Component.onCompleted: _pull()
    onBrightnessChanged: if (!_syncing && _hasBridge) {
        if (Math.round(brightness) !== winBrightnessBridge.percent) {
            winBrightnessBridge.setPercent(brightness);
        }
    }
    property var _bridgeConn: Connections {
        target: brCtrl._hasBridge ? winBrightnessBridge : null
        function onStateChanged() { brCtrl._pull(); }
    }
}
