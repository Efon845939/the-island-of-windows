// SPDX-License-Identifier: GPL-3.0-or-later
// Ultra-low-RAM rolling 60-second GPU screen replay ring buffer using KWin Screencasting + PipeWireRecord.
// Stores compressed ~15s H.264 segments in $XDG_RUNTIME_DIR and stitches the last 60s via ffmpeg -c copy on demand.
import QtQuick
import QtQuick.Window
import "native" as Native
import "I18n.js" as I18n

QtObject {
    id: replay
    required property var rootItem

    property bool armed: false
    property bool buffering: false
    property bool saving: false
    property bool available: true
    property int bufferedSec: 0
    property int bufferMb: 0
    property string lastSavedPath: ""
    property string statusNote: ""
    property string _currentSegPath: ""
    property bool _useSlotB: false
    property bool _pendingSaveAfterFlush: false

    property var reqObj: null
    property var recA: null
    property var recB: null
    property var _activeSlot: null
    property var _retiringSlot: null

    property var _capTools: Native.LinuxTools {
        helper: Qt.resolvedUrl("../code/linux_tools.py")
        onChanged: {
            if (busy) return;
            if (error) {
                replay.saving = false;
                replay._pendingSaveAfterFlush = false;
                replay.statusNote = String(error || "");
                return;
            }
            if (!data) return;
            if (data.kind === "capture") {
                if (data.nextPath) {
                    replay.bufferMb = Math.max(0, Math.round(Number(data.totalMb || 0)));
                    replay._startSegmentInStandby(String(data.nextPath));
                } else if (data.savedPath) {
                    replay.saving = false;
                    replay.lastSavedPath = String(data.savedPath || "");
                    replay.statusNote = String(data.message || I18n.t(replay.rootItem, "game.replay.saved"));
                }
            }
        }
    }

    property var _rotateTimer: Timer {
        interval: 15000
        repeat: true
        running: replay.armed && replay.buffering && !replay.saving
        onTriggered: replay._requestNextSegment()
    }

    property var _retireDelay: Timer {
        interval: 420
        repeat: false
        onTriggered: {
            if (replay._retiringSlot) {
                try {
                    if (replay._retiringSlot.state !== 0 && typeof replay._retiringSlot.stop === "function") {
                        replay._retiringSlot.stop();
                    }
                } catch (e) {}
                replay._retiringSlot = null;
            }
            if (replay._pendingSaveAfterFlush) {
                replay._pendingSaveAfterFlush = false;
                replay._flushSaveTimer.restart();
            }
        }
    }

    property var _flushSaveTimer: Timer {
        interval: 260
        repeat: false
        onTriggered: {
            replay._capTools.act("capture", "replay_save", JSON.stringify({
                activePath: replay._currentSegPath
            }));
        }
    }

    property var _secTimer: Timer {
        interval: 1000
        repeat: true
        running: replay.armed && replay.buffering
        onTriggered: {
            if (replay.bufferedSec < 60) replay.bufferedSec += 1;
        }
    }

    property var _startWatchdog: Timer {
        interval: 5000
        repeat: false
        onTriggered: {
            if (replay.armed && !replay.buffering) {
                replay.disarm();
                replay.statusNote = "Ekran yayını başlatılamadı (Wayland izni).";
            }
        }
    }

    function _primaryOutputName() {
        try {
            if (Qt.application && Qt.application.screens && Qt.application.screens.length > 0) {
                for (let i = 0; i < Qt.application.screens.length; i++) {
                    const nm = String(Qt.application.screens[i].name || "");
                    if (nm.indexOf("eDP") === 0 || nm.indexOf("DP-") === 0 || nm.indexOf("HDMI") === 0) return nm;
                }
                const first = String(Qt.application.screens[0].name || "");
                if (first) return first;
            }
        } catch (e) {}
        return "eDP-1";
    }

    function _ensureObjects() {
        try {
            if (!reqObj) {
                reqObj = Qt.createQmlObject(
                    'import org.kde.taskmanager as TM; TM.ScreencastingRequest {}',
                    replay, "GameReplayReq"
                );
                reqObj.nodeIdChanged.connect(function() {
                    const nid = Number(reqObj ? (reqObj.nodeId || 0) : 0);
                    if (nid > 0 && replay.armed && !replay.buffering) {
                        _startWatchdog.stop();
                        replay.buffering = true;
                        replay._requestNextSegment();
                    }
                });
            }
            if (!recA) {
                recA = Qt.createQmlObject(
                    'import org.kde.pipewire.record as PR; PR.PipeWireRecord { encoder: PR.PipeWireRecord.H264Main; recordSystemAudio: true; recordMicrophone: false }',
                    replay, "GameReplayRecA"
                );
            }
            if (!recB) {
                recB = Qt.createQmlObject(
                    'import org.kde.pipewire.record as PR; PR.PipeWireRecord { encoder: PR.PipeWireRecord.H264Main; recordSystemAudio: true; recordMicrophone: false }',
                    replay, "GameReplayRecB"
                );
            }
            return true;
        } catch (e) {
            replay.available = false;
            replay.statusNote = String(e || "PipeWire replay desteklenmiyor.");
            return false;
        }
    }

    function _requestNextSegment() {
        if (!armed) return;
        _capTools.act("capture", "replay_prepare", "");
    }

    function _startSegmentInStandby(nextPath) {
        if (!armed || !reqObj || Number(reqObj.nodeId || 0) <= 0 || !nextPath) return;
        const nid = Number(reqObj.nodeId || 0);
        const standby = _useSlotB ? recB : recA;
        const previous = _activeSlot;
        _useSlotB = !_useSlotB;
        if (!standby) return;
        try {
            if (standby.state !== 0 && typeof standby.stop === "function") standby.stop();
            standby.output = nextPath;
            standby.nodeId = nid;
            standby.start();
            _currentSegPath = nextPath;
            _activeSlot = standby;
            if (previous && previous !== standby) {
                _retiringSlot = previous;
                _retireDelay.restart();
            }
        } catch (e) {
            replay.statusNote = String(e || "Replay segment başlatılamadı.");
        }
    }

    function toggleArmed() {
        if (armed) disarm();
        else arm();
    }

    function arm() {
        if (armed) return;
        if (!_ensureObjects()) {
            armed = false;
            return;
        }
        statusNote = "";
        bufferedSec = 0;
        buffering = false;
        _pendingSaveAfterFlush = false;
        armed = true;
        _startWatchdog.restart();
        const outName = _primaryOutputName();
        reqObj.outputName = outName;
        if (Number(reqObj.nodeId || 0) > 0) {
            _startWatchdog.stop();
            buffering = true;
            _requestNextSegment();
        }
    }

    function disarm() {
        _startWatchdog.stop();
        _rotateTimer.stop();
        _retireDelay.stop();
        _flushSaveTimer.stop();
        _secTimer.stop();
        _pendingSaveAfterFlush = false;
        armed = false;
        buffering = false;
        saving = false;
        bufferedSec = 0;
        bufferMb = 0;
        _currentSegPath = "";
        _activeSlot = null;
        _retiringSlot = null;
        for (const r of [recA, recB]) {
            if (r) {
                try { if (typeof r.stop === "function") r.stop(); } catch (e) {}
                try { r.destroy(); } catch (e2) {}
            }
        }
        recA = null;
        recB = null;
        if (reqObj) {
            try { reqObj.destroy(); } catch (e3) {}
            reqObj = null;
        }
        _capTools.act("capture", "replay_cleanup", "");
    }

    function saveLastMinute() {
        if (saving) return;
        if (!armed) {
            arm();
            statusNote = I18n.t(rootItem, "game.replay.armed");
            return;
        }
        saving = true;
        _pendingSaveAfterFlush = true;
        _requestNextSegment();
    }

    function openFolder() {
        _capTools.act("capture", "replay_open_dir", "");
    }

    Component.onDestruction: disarm()
}
