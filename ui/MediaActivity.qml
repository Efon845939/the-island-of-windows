// SPDX-License-Identifier: GPL-3.0-or-later
// Receives only compositor idle transitions. A fresh entry always gets a full grace period.
import QtQuick

QtObject {
    id: activity
    property bool active: false
    property var player: null
    property bool cursorSupported: false
    property bool cursorIdle: false
    readonly property int timeoutMs: 3000
    property bool graceElapsed: false
    readonly property bool hidden: active && cursorSupported && cursorIdle && graceElapsed
    function reset() {
        graceElapsed = false;
        grace.stop();
        if (active && cursorSupported) grace.start();
    }
    onActiveChanged: reset()
    onPlayerChanged: reset()
    onCursorSupportedChanged: reset()
    onCursorIdleChanged: if (!cursorIdle) reset()
    property Timer grace: Timer {
        interval: activity.timeoutMs
        onTriggered: if (activity.active && activity.cursorSupported) activity.graceElapsed = true
    }
    Component.onCompleted: reset()
}
