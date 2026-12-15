// SPDX-License-Identifier: GPL-3.0-or-later
import QtQuick
import QtQml.Models

QtObject {
    id: selector
    required property var model
    property var fallback: null
    property int playingStatus: 2
    property int pausedStatus: 3
    property var player: null
    function select() {
        const all = [];
        for (let i = 0; i < rows.count; ++i) {
            const row = rows.objectAt(i);
            if (row && !row.isMultiplexer && row.container) all.push(row.container);
        }
        const playing = all.filter(p => p.playbackStatus === selector.playingStatus);
        // Keep a playing source stable when unrelated idle services appear/disappear.
        if (playing.indexOf(player) >= 0) return;
        if (playing.length) {
            player = playing.indexOf(fallback) >= 0 ? fallback : playing[0];
            return;
        }
        const paused = all.filter(p => p.playbackStatus === selector.pausedStatus);
        if (paused.indexOf(player) >= 0) return;
        if (paused.length) {
            player = paused.indexOf(fallback) >= 0 ? fallback : paused[0];
            return;
        }
        if (all.indexOf(player) < 0) {
            player = all.indexOf(fallback) >= 0 ? fallback : (all[0] || fallback);
        }
    }
    onFallbackChanged: Qt.callLater(select)
    Component.onCompleted: Qt.callLater(select)
    property var observers: Instantiator {
        id: rows
        model: selector.model
        delegate: QtObject {
            required property var container
            required property bool isMultiplexer
            readonly property int status: container ? container.playbackStatus : 0
            onStatusChanged: Qt.callLater(selector.select)
            onContainerChanged: Qt.callLater(selector.select)
        }
        onObjectAdded: Qt.callLater(selector.select)
        onObjectRemoved: Qt.callLater(selector.select)
    }
}
