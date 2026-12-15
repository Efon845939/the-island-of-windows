pragma Singleton
import QtQuick

QtObject {
    readonly property var configuration: typeof winCfg !== "undefined" ? winCfg : ({})
    property int backgroundHints: 0
    property int status: 1
    property var globalShortcut: ""
    property bool expanded: false
    property var containment: null
    signal activated()
    signal configureRequested()
    function internalAction(name) {
        if (name === "configure") {
            return { trigger: function() { configureRequested(); } };
        }
        return null;
    }
}
