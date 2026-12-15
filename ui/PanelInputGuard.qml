// SPDX-License-Identifier: GPL-3.0-or-later
import QtQuick

// The top panel is now only a layout anchor. Its invisible window must not consume input.
// Restore its previous flag when the overlay is unavailable or the plasmoid is removed.
QtObject {
    id: guard
    property var targetWindow: null
    property bool active: false
    property var guardedWindow: null
    property bool originallyTransparent: false
    function restore() {
        if (guardedWindow) {
            const flags = guardedWindow.flags;
            guardedWindow.flags = originallyTransparent ? flags | Qt.WindowTransparentForInput : flags & ~Qt.WindowTransparentForInput;
        }
        guardedWindow = null;
    }
    function sync() {
        if (guardedWindow && (guardedWindow !== targetWindow || !active)) restore();
        if (!active || !targetWindow) return;
        if (!guardedWindow) {
            guardedWindow = targetWindow;
            originallyTransparent = (targetWindow.flags & Qt.WindowTransparentForInput) !== 0;
        }
        if (!(targetWindow.flags & Qt.WindowTransparentForInput)) {
            targetWindow.flags |= Qt.WindowTransparentForInput;
            console.info("Efon top panel passes input:", (targetWindow.flags & Qt.WindowTransparentForInput) !== 0);
        }
    }
    onTargetWindowChanged: sync()
    onActiveChanged: sync()
    Component.onCompleted: sync()
    Component.onDestruction: restore()
}
