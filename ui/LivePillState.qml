// SPDX-License-Identifier: GPL-3.0-or-later
import QtQuick
Item {
    id: live
    required property var rootItem
    visible: false
    property var bands: [0, 0, 0, 0]
    property var bands6: [0, 0, 0, 0, 0, 0]
    property var selfBands: [0, 0, 0, 0]
    property var peerBands: [0, 0, 0, 0]
    property var peerWeights: []
    property real level: 0
    property real selfLevel: 0
    property real peerLevel: 0
    property bool liveAudio: false
    property double epoch: Date.now()
    property double visualNow: epoch
    property double elapsedMs: 0
    property double lastTickMs: epoch
    property double startHoldMs: 0
    property bool ready: false
    property int frames: 0
    readonly property bool playing: !!rootItem && rootItem.isPlaying === true
    readonly property bool meetingActive: !!rootItem && (rootItem.meetingContextActive === true || rootItem.meetingInGameActive === true || rootItem.meetingDiscordInGame === true || rootItem.meetingCardActive === true)
    readonly property bool activeAudio: playing || meetingActive
    readonly property string mediaKey: rootItem.currentPlayer ? String(rootItem.currentPlayer.track || rootItem.currentPlayer.identity || "") + String(rootItem.currentPlayer.artist || "") : ""
    Component.onCompleted: ready = true
    onMediaKeyChanged: {
        epoch = Date.now();
        visualNow = epoch;
        lastTickMs = epoch;
        elapsedMs = 0;
        startHoldMs = (ready && mediaKey !== "") ? 2800 : 0;
    }
    onActiveAudioChanged: if (activeAudio) { lastTickMs = Date.now(); visualNow = lastTickMs; sample(); } else { bands = [0, 0, 0, 0]; bands6 = [0, 0, 0, 0, 0, 0]; selfBands = [0, 0, 0, 0]; peerBands = [0, 0, 0, 0]; peerWeights = []; level = 0; selfLevel = 0; peerLevel = 0; liveAudio = false; }
    function sample() {
        const archive = rootItem.notificationArchive;
        const d = archive && typeof archive.audioPeaks === "function" ? archive.audioPeaks() : null;
        function applyBand(src, curLevel) {
            if (src && src.length === 4) {
                const next = [src[0], src[1], src[2], src[3]];
                const avg = (next[0] + next[1] + next[2] + next[3]) * 0.25;
                return { bands: next, level: curLevel + (avg - curLevel) * (avg > curLevel ? 0.72 : 0.45), ok: true };
            }
            return { bands: [0, 0, 0, 0], level: curLevel * 0.55, ok: false };
        }
        const m = applyBand(d ? d.bars : null, level);
        level = m.level; bands = m.bands; liveAudio = m.ok;
        const b6 = d ? d.bars6 : null;
        if (b6 && b6.length === 6) {
            bands6 = [b6[0], b6[1], b6[2], b6[3], b6[4], b6[5]];
        } else if (m.ok) {
            bands6 = [
                m.bands[0],
                m.bands[0] * 0.5 + m.bands[1] * 0.5,
                m.bands[1],
                m.bands[2],
                m.bands[2] * 0.45 + m.bands[3] * 0.55,
                m.bands[3]
            ];
        } else {
            bands6 = [0, 0, 0, 0, 0, 0];
        }
        const s = applyBand(d ? d.selfBars : null, selfLevel);
        selfLevel = s.level; selfBands = s.bands;
        const p = applyBand(d ? d.peerBars : null, peerLevel);
        peerLevel = p.level; peerBands = p.bands;
        const pw = d && d.peerWeights && typeof d.peerWeights.length === "number" ? d.peerWeights : null;
        if (pw && pw.length > 0) {
            const nextW = [];
            for (let i = 0; i < pw.length; i++) {
                const target = Math.max(0, Math.min(1, Number(pw[i] || 0)));
                const prevW = (peerWeights && i < peerWeights.length) ? Number(peerWeights[i] || 0) : target;
                const wAlpha = target > prevW ? 0.80 : 0.48;
                const val = prevW + (target - prevW) * wAlpha;
                nextW.push(val < 0.05 && target === 0 ? 0.0 : val);
            }
            peerWeights = nextW;
        } else if (peerWeights.length > 0) {
            peerWeights = [];
        }
    }
    function titleOffset(textWidth, availableWidth) {
        if (rootItem.reduceMotion || !(textWidth > 0)) return 0;
        if (availableWidth !== undefined && availableWidth > 0 && textWidth <= availableWidth) return 0;
        if (elapsedMs < startHoldMs) return 0;
        const gap = 24;
        const distance = textWidth + gap;
        const scrollMs = Math.max(4200, Math.round(distance * 32));
        const holdMs = 2800;
        const cycleMs = scrollMs + holdMs;
        const phase = Math.max(0, elapsedMs - startHoldMs) % cycleMs;
        if (phase >= scrollMs) return 0;
        return -distance * (phase / scrollMs);
    }
    // Ownership stays in main.qml. Hidden/recreated faces never own a media clock or sampler.
    Timer {
        interval: 24; running: live.activeAudio; repeat: true
        onTriggered: {
            const now = Date.now();
            const dt = live.lastTickMs > 0 ? Math.max(0, Math.min(120, now - live.lastTickMs)) : 24;
            live.lastTickMs = now;
            live.visualNow = now;
            live.elapsedMs += dt;
            live.frames++;
            live.sample();
        }
    }
}
