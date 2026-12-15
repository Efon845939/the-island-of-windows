// SPDX-License-Identifier: GPL-3.0-or-later
// Idle state machine of the closed pill. `resting` turns true after `delaySeconds` without anything that asks
// for attention (`blocked`: pointer on the pill, alert, indicator, music, assistant, opened island) and false
// again the moment one of them returns. Turning `allowed` off also ends it. Pure logic, used by main.qml and
// tests/verify_compact_rest.py.
import QtQuick

Item {
    id: rest
    visible: false
    property bool allowed: true
    property real delaySeconds: 8
    property bool blocked: false
    property bool resting: false
    readonly property bool wanted: allowed && !blocked
    onWantedChanged: sync()
    function sync() {
        if (wanted) idleTimer.restart();
        else { idleTimer.stop(); resting = false; }
    }
    Timer {
        id: idleTimer
        interval: Math.max(1, isNaN(Number(rest.delaySeconds)) ? 8 : Number(rest.delaySeconds)) * 1000
        onTriggered: if (rest.wanted) rest.resting = true
    }
    Component.onCompleted: sync()
}
