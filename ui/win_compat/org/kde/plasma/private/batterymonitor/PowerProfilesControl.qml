import QtQuick

QtObject {
    readonly property bool isPowerProfileDaemonInstalled: true
    readonly property string activeProfile: (typeof winPowerBridge !== "undefined" && winPowerBridge) ? winPowerBridge.profile : "balanced"
    readonly property var profiles: (typeof winPowerBridge !== "undefined" && winPowerBridge) ? winPowerBridge.profiles : ["power-saver", "balanced", "performance"]
    function setProfile(p) { if (typeof winPowerBridge !== "undefined" && winPowerBridge) winPowerBridge.setProfile(p); }
}
