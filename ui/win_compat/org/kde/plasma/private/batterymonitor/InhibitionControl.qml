import QtQuick

QtObject {
    readonly property bool isInhibited: (typeof winPowerBridge !== "undefined" && winPowerBridge) ? winPowerBridge.inhibiting : false
    function inhibit(reason) { if (typeof winPowerBridge !== "undefined" && winPowerBridge) winPowerBridge.setInhibit(true); }
    function uninhibit() { if (typeof winPowerBridge !== "undefined" && winPowerBridge) winPowerBridge.setInhibit(false); }
}
