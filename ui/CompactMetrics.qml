// SPDX-License-Identifier: GPL-3.0-or-later
// Width arithmetic of the closed pill, shared by main.qml and the offscreen harness so the two cannot drift.
// The idle pill is a clock (+ date), optional leaf / assistant mark and the marker dots; the resting pill is
// the clock and the dots only. Widths come from measured text, so they follow the font scale (100 - 135 %).
import QtQuick
import "IslandStyle.js" as Style

Item {
    id: metrics
    visible: false
    property real fontScale: 115
    property bool showClock: true
    property bool weather: true
    property bool showDate: true
    property string dateText: ""
    property bool leaf: false          // power-saver leaf
    property bool busy: false          // assistant answering
    property int aiCount: busy ? 1 : 0 // number of simultaneously active AI agents
    property int dots: 0               // visible markers: unread, camera, microphone
    property real minIdle: 130         // Settings "Kapalı ada genişliği": minimum width of the idle pill
    property string gameCpuText: ""
    property string gameGpuText: ""
    property bool gameModeBadge: false
    property bool gamePowerIcon: false
    property real pillHeight: 34
    property bool meetingActive: false
    property string meetingLabel: ""
    property string meetingDuration: ""
    property int meetingParticipants: 0
    property int meetingRosterCount: 0
    property int meetingTotalCount: 0
    property bool meetingIsCall: false
    property bool meetingDualLabel: false
    property int gameDiscordCount: 0
    property int gameDiscordTotalCount: 0
    property bool gameMeetingControls: false
    property string gameMeetingLabel: ""
    property string gameMeetingDuration: ""
    property bool mediaMeetingControls: false
    property bool meetingScreenShare: false
    property bool meetingMediaActive: false
    property string meetingMediaLabel: ""
    property string meetingMediaDuration: ""
    property bool prayerNoticeActive: false
    property string prayerText: ""
    property bool prayerDoneButton: false
    // Layout constants; DynamicPill's idle row uses the same spacing and the same side padding.
    readonly property real spacing: 6
    readonly property real sidePadding: 11
    readonly property real dotCell: 12
    readonly property real leafWidth: 14
    readonly property real busyWidth: Math.max(22, aiCount * 18 + Math.max(0, aiCount - 1) * 4 + 2)
    TextMetrics { id: clockProbe; text: "88:88"; font.family: Style.fontNumbers; font.pixelSize: Style.px(11, metrics.fontScale); font.weight: Font.DemiBold; font.features: ({ "tnum": 1 }) }
    TextMetrics { id: dateProbe; text: metrics.dateText || "88 Mar"; font.family: Style.fontText; font.pixelSize: Style.px(10, metrics.fontScale); font.weight: Font.Normal }
    TextMetrics { id: secondsProbe; text: ":88"; font.family: Style.fontNumbers; font.pixelSize: Style.px(9, metrics.fontScale); font.weight: Font.DemiBold; font.features: ({ "tnum": 1 }) }
    TextMetrics { id: gameCpuProbe; text: metrics.gameCpuText; font.family: Style.fontNumbers; font.pixelSize: Style.px(9.5, metrics.fontScale); font.weight: Font.DemiBold; font.features: ({ "tnum": 1 }) }
    TextMetrics { id: gameGpuProbe; text: metrics.gameGpuText; font.family: Style.fontNumbers; font.pixelSize: Style.px(9.5, metrics.fontScale); font.weight: Font.DemiBold; font.features: ({ "tnum": 1 }) }
    TextMetrics { id: meetingLabelProbe; text: metrics.meetingLabel || "Toplantı"; font.family: Style.fontText; font.pixelSize: Style.px(10.5, metrics.fontScale); font.weight: Font.Medium }
    TextMetrics { id: meetingDurProbe; text: metrics.meetingDuration || "00:00"; font.family: Style.fontNumbers; font.pixelSize: Style.px(10, metrics.fontScale); font.weight: Font.DemiBold; font.features: ({ "tnum": 1 }) }
    TextMetrics { id: meetingPartProbe; text: String(metrics.meetingParticipants || 0); font.family: Style.fontNumbers; font.pixelSize: Style.px(10, metrics.fontScale); font.weight: Font.DemiBold; font.features: ({ "tnum": 1 }) }
    TextMetrics { id: meetingMediaLabelProbe; text: metrics.meetingMediaLabel || "Medya"; font.family: Style.fontText; font.pixelSize: Style.px(10, metrics.fontScale); font.weight: Font.Medium }
    TextMetrics { id: meetingMediaDurProbe; text: metrics.meetingMediaDuration || ""; font.family: Style.fontNumbers; font.pixelSize: Style.px(9.5, metrics.fontScale); font.weight: Font.DemiBold; font.features: ({ "tnum": 1 }) }
    TextMetrics { id: gameMeetingLabelProbe; text: metrics.gameMeetingLabel || "Toplantı"; font.family: Style.fontText; font.pixelSize: Style.px(10, metrics.fontScale); font.weight: Font.Medium }
    TextMetrics { id: gameMediaLabelProbe; text: metrics.gameMeetingLabel || "Toplantı"; font.family: Style.fontText; font.pixelSize: Style.px(9.5, metrics.fontScale); font.weight: Font.Medium }
    TextMetrics { id: gameMeetingDurProbe; text: metrics.gameMeetingDuration || "00:00"; font.family: Style.fontNumbers; font.pixelSize: Style.px(10, metrics.fontScale); font.weight: Font.DemiBold; font.features: ({ "tnum": 1 }) }
    TextMetrics { id: prayerTextProbe; text: metrics.prayerText; font.family: Style.fontNumbers; font.pixelSize: Style.px(10, metrics.fontScale); font.weight: Font.DemiBold; font.features: ({ "tnum": 1 }) }
    function probeWidth(probe) { return Math.ceil(Math.max(probe.advanceWidth, probe.boundingRect.width)); }
    readonly property real prayerChipWidth: {
        if (!prayerNoticeActive || prayerText === "") return 0;
        const iconW = 13;
        const textW = Math.min(144, Math.max(24, probeWidth(prayerTextProbe) + 2));
        return iconW + 4 + textW;
    }
    readonly property real clockWidth: showClock ? Math.ceil(clockProbe.advanceWidth + secondsProbe.advanceWidth) : 0
    readonly property real dotsWidth: dots * dotCell
    function rosterClusterWidth(count, chipW, chipGap, ovW, totalCount, maxChips) {
        const cap = (maxChips !== undefined && maxChips > 0) ? maxChips : 3;
        const shown = Math.min(cap, Math.max(0, count));
        if (shown <= 0) return 0;
        const ov = Math.max(0, Math.max(count, totalCount || 0) - shown);
        return shown * chipW + Math.max(0, shown - 1) * chipGap + (ov > 0 ? chipGap + ovW : 0);
    }
    readonly property real meetingWidth: {
        if (!meetingActive) return 0;
        const wxW = weather ? 17 : 0;
        const dateW = showDate ? Math.ceil(dateProbe.advanceWidth) : 0;
        const clockGroupW = (clockWidth > 0 && dateW > 0) ? (clockWidth + 6 + dateW) : (clockWidth + dateW);
        const leadDivW = (wxW > 0 || clockGroupW > 0) ? 1 : 0;
        const rawLabelW = (meetingRosterCount > 0 && !meetingDualLabel) ? 0 : Math.max(40, probeWidth(meetingLabelProbe) + 2);
        const labelW = meetingMediaActive && rawLabelW > 0 ? Math.min(rawLabelW, 148) : rawLabelW;
        const partW = (meetingRosterCount <= 0 && meetingParticipants > 0) ? (10 + 2 + probeWidth(meetingPartProbe) + 1) : 0;
        const rosterW = rosterClusterWidth(meetingRosterCount, 33, 5, 25, meetingTotalCount, meetingIsCall ? 6 : 3);
        const durW = Math.max(30, probeWidth(meetingDurProbe) + 2);
        const ctrlBtnsW = (meetingScreenShare ? 22 : 0) + 44;
        const trailDivW = (leaf || busy || dots > 0) ? 1 : 0;
        const barsW = meetingRosterCount > 0 ? 0 : 14;
        const mediaDivW = meetingMediaActive ? 1 : 0;
        const mediaTitleW = meetingMediaActive ? Math.min(104, Math.max(24, probeWidth(meetingMediaLabelProbe) + 2)) : 0;
        const mediaTimeW = (meetingMediaActive && meetingMediaDuration !== "") ? (probeWidth(meetingMediaDurProbe) + 2) : 0;
        const mediaClusterW = meetingMediaActive ? (16 + 4 + mediaTitleW + (mediaTimeW > 0 ? 4 + mediaTimeW : 0)) : 0;
        const leafW = leaf ? leafWidth : 0;
        const busyW = busy ? busyWidth : 0;
        const items = [
            wxW,
            clockGroupW,
            leadDivW,
            15,
            rosterW,
            labelW,
            partW,
            durW,
            barsW,
            mediaDivW,
            mediaClusterW,
            1,
            ctrlBtnsW,
            prayerChipWidth > 0 ? 1 : 0,
            prayerChipWidth,
            trailDivW,
            leafW,
            busyW,
            dotsWidth
        ];
        let total = 0, n = 0;
        for (const w of items) if (w > 0) { total += w; n++; }
        return Math.round(total + Math.max(0, n - 1) * 4 + 22);
    }
    readonly property real gameMeetingMetaW: {
        const rosterW = rosterClusterWidth(gameDiscordCount, 29, 4, 23, gameDiscordTotalCount, meetingIsCall ? 6 : 3);
        if (!gameMeetingControls) return rosterW;
        const nameW = gameMeetingLabel !== "" ? Math.min(82, Math.max(28, probeWidth(gameMeetingLabelProbe) + 2)) : 0;
        const durW = gameMeetingDuration !== "" ? Math.max(30, probeWidth(gameMeetingDurProbe) + 2) : 0;
        const barsW = gameDiscordCount > 0 ? 0 : 14;
        const parts = [13, rosterW, nameW, durW, barsW];
        let total = 0, n = 0;
        for (const w of parts) if (w > 0) { total += w; n++; }
        return total + Math.max(0, n - 1) * 4;
    }
    readonly property real gameWidth: {
        const gCtrlW = gameMeetingControls ? 42 : 0;
        const needDiv = (gameMeetingMetaW > 0 || gCtrlW > 0) ? 1 : 0;
        if (gameCpuText !== "") {
            return rowWidth([12, 1, probeWidth(gameCpuProbe), gameGpuText !== "" ? probeWidth(gameGpuProbe) : 0, gamePowerIcon ? 12 : 0, needDiv, gameMeetingMetaW, gCtrlW]);
        }
        if (gameModeBadge || gameMeetingMetaW > 0 || gCtrlW > 0) {
            return rowWidth([12, gamePowerIcon ? 12 : 0, needDiv, gameMeetingMetaW, gCtrlW]);
        }
        return 0;
    }
    function rowWidth(items) {
        let total = 0, n = 0;
        for (const w of items) if (w > 0) { total += w; n++; }
        return total + Math.max(0, n - 1) * spacing;
    }
    // Closed pill, idle: clock, date, optional prayer countdown/button, leaf, assistant mark, markers.
    readonly property real idleContent: rowWidth([weather ? 19 : 0, clockWidth, showDate ? Math.ceil(dateProbe.advanceWidth) : 0, prayerChipWidth > 0 ? 1 : 0, prayerChipWidth, leaf ? leafWidth : 0, busy ? busyWidth : 0, dotsWidth])
    readonly property real idleWidth: Math.round(Math.max(minIdle, idleContent + 2 * sidePadding))
    // Resting: the clock (+ compact game telemetry in Game Mode) and the markers.
    readonly property real restContent: rowWidth([clockWidth, gameWidth, dotsWidth])
    readonly property real restWidth: Math.round(Math.max(54, restContent + 2 * sidePadding))
    // Inline game call summary + toggles appended inside media pills when a call/meeting is active in Game Mode.
    readonly property real mediaCallExtras: {
        if (!mediaMeetingControls) return 0;
        const nameW = gameMeetingLabel !== "" ? Math.min(60, Math.max(26, probeWidth(gameMediaLabelProbe) + 2)) : 0;
        const durW = gameMeetingDuration !== "" ? Math.max(28, probeWidth(gameMeetingDurProbe) + 2) : 0;
        const parts = [1, 13, nameW, durW, 13, 40];
        let total = 0, n = 0;
        for (const w of parts) if (w > 0) { total += w; n++; }
        return total + Math.max(0, n - 1) * 4 + spacing;
    }
    // What the media / banner layouts add on top of their own width: prayer badge, leaf, assistant mark, markers, and in-game call cluster.
    readonly property real extras: (prayerChipWidth > 0 ? (1 + spacing + prayerChipWidth + spacing) : 0) + (busy ? (aiCount > 1 ? aiCount * 22 + 12 : 36) : 0) + (leaf ? 20 : 0) + (dots > 0 ? dotsWidth + spacing : 0) + mediaCallExtras
}
