// SPDX-License-Identifier: GPL-3.0-or-later
import QtQuick
import QtQuick.Layouts
import QtQuick.Controls as QQC2
import QtQuick.Effects
import "native" as Native
import "IslandStyle.js" as Style
import "I18n.js" as I18n

ColumnLayout {
    id: view
    objectName: "gameView"
    required property var rootItem

    readonly property real textScale: rootItem.setting("fontScale", 115)
    readonly property var gt: rootItem.gameTelemetry || ({})
    readonly property int cpuPercent: gt && Number(gt.cpuPercent) >= 0 ? Math.round(Number(gt.cpuPercent)) : -1
    readonly property int cpuTemp: gt && Number(gt.cpuTemp) > 0 ? Math.round(Number(gt.cpuTemp)) : -1
    readonly property int gpuPercent: gt && Number(gt.gpuPercent) >= 0 ? Math.round(Number(gt.gpuPercent)) : -1
    readonly property int gpuTemp: gt && Number(gt.gpuTemp) > 0 ? Math.round(Number(gt.gpuTemp)) : -1
    readonly property real fps: rootItem && rootItem.gameFps !== undefined ? Number(rootItem.gameFps) : (gt && Number(gt.fps) >= 0 ? Number(gt.fps) : -1)
    readonly property real frameTimeMs: rootItem && rootItem.gameFrameTimeMs !== undefined ? Number(rootItem.gameFrameTimeMs) : (gt && Number(gt.frameTimeMs) > 0 ? Number(gt.frameTimeMs) : 0)
    readonly property real low1Fps: rootItem && rootItem.gameLow1Fps !== undefined ? Number(rootItem.gameLow1Fps) : (gt && Number(gt.low1Fps) >= 0 ? Number(gt.low1Fps) : -1)
    readonly property int pingMs: rootItem && rootItem.gamePingMs !== undefined ? Math.round(Number(rootItem.gamePingMs)) : (gt && gt.pingMs !== undefined && Number(gt.pingMs) >= 0 ? Math.round(Number(gt.pingMs)) : -1)
    readonly property string rawGameServer: rootItem && rootItem.gameServerLabel !== undefined && String(rootItem.gameServerLabel) !== "" ? String(rootItem.gameServerLabel) : String((gt && gt.gameServer) || (gt && gt.pingTarget) || "")
    readonly property bool showGameServerIp: !!(rootItem && rootItem.setting && rootItem.setting("showGameServerIp", false) === true)
    readonly property string gameServer: I18n.maskServerLabel(rootItem, rawGameServer, showGameServerIp)
    readonly property int vramUsedMb: gt && Number(gt.vramUsedMb) >= 0 ? Math.round(Number(gt.vramUsedMb)) : -1
    readonly property int vramTotalMb: gt && Number(gt.vramTotalMb) > 0 ? Math.round(Number(gt.vramTotalMb)) : -1
    readonly property int vramPercent: (vramUsedMb >= 0 && vramTotalMb > 0) ? Math.max(0, Math.min(100, Math.round((vramUsedMb / vramTotalMb) * 100))) : -1
    readonly property int ramPercent: gt && Number(gt.ramPercent) >= 0 ? Math.round(Number(gt.ramPercent)) : -1
    function rowMetricHeight(row) {
        if (!row || !row.visible) return 0;
        return row.Layout.preferredHeight > 0 ? row.Layout.preferredHeight : row.implicitHeight;
    }
    readonly property real naturalHeight: {
        const rows = [gameHeaderRow, gameTelemetryCardsRow, gameRamStrip, gamePowerRow, gameQuickRow, gameReplayRow, gameHudLayoutRow, gameMeetingLoader, gameMiniMediaLoader];
        let total = 0;
        let visibleCount = 0;
        for (let i = 0; i < rows.length; i++) {
            const h = rowMetricHeight(rows[i]);
            if (h > 0) {
                total += h;
                visibleCount++;
            }
        }
        return total + Math.max(0, visibleCount - 1) * view.spacing;
    }
    readonly property string shortGpuName: {
        let name = String((gt && gt.gpuName) || "");
        name = name.replace(/^NVIDIA\s+GeForce\s+/i, "").replace(/\s+Laptop\s+GPU$/i, "").trim();
        return name || I18n.t(rootItem, "game.gpu_fallback");
    }
    readonly property bool gamemodeActive: !!(gt && (gt.gamemodeFocused === true || gt.gamemodeActive === true))
    readonly property bool autoGameDetected: !!(rootItem.contextBackend && rootItem.contextBackend.profile === "game" && !rootItem.manualGameMode)
    readonly property var profileChoices: {
        const fromHelper = gt && gt.platformChoices && gt.platformChoices.length ? gt.platformChoices : null;
        if (fromHelper) return fromHelper;
        const pc = rootItem.powerControls && rootItem.powerControls.profiles;
        if (pc && pc.profiles && pc.profiles.length) return pc.profiles;
        return ["power-saver", "balanced", "performance"];
    }
    readonly property string serverProfile: String((gt && gt.platformProfile) || rootItem.compactPowerProfile || "balanced")
    property string pendingProfile: ""
    readonly property string displayedProfile: pendingProfile || serverProfile
    property string pendingCaptureOp: ""

    onServerProfileChanged: {
        if (pendingProfile && serverProfile === pendingProfile) pendingProfile = "";
    }
    function heatColor(temp, warn, crit) {
        if (temp < 0) return Style.textSecondary;
        if (temp >= crit) return "#ff453a";
        if (temp >= warn) return "#ff9f0a";
        return Style.textPrimary;
    }
    function profileLabel(key) {
        if (key === "low-power" || key === "quiet" || key === "power-saver") return I18n.t(rootItem, "home.quiet");
        if (key === "balanced") return I18n.t(rootItem, "home.balanced");
        if (key === "balanced-performance") return I18n.t(rootItem, "home.balanced_plus");
        if (key === "performance") return I18n.t(rootItem, "home.perf");
        return key;
    }
    function profileIconName(key) {
        return (key === "performance") ? "performance"
            : (key === "power-saver" || key === "quiet" || key === "low-power") ? "leaf"
            : "balanced";
    }
    function applyProfile(target) {
        if (!target || target === view.displayedProfile) return;
        view.pendingProfile = target;
        profileTimeout.restart();
        if (rootItem.plasmaPowerReady && rootItem.powerControls && rootItem.powerControls.profiles) {
            rootItem.powerControls.profiles.setProfile(target);
        } else {
            gameActionTools.act("powermenu", "profile", target);
        }
        delayedRefresh.restart();
    }
    function triggerCapture(op) {
        view.pendingCaptureOp = op;
        rootItem.closeIsland();
        captureDelay.restart();
    }

    spacing: 10

    Native.LinuxTools {
        id: gameActionTools
        helper: Qt.resolvedUrl("../code/linux_tools.py")
        onChanged: {
            if (busy) return;
            if (view.pendingProfile && error) view.pendingProfile = "";
            if (rootItem.refreshGameTelemetry) rootItem.refreshGameTelemetry();
        }
    }
    Timer { id: delayedRefresh; interval: 450; repeat: false; onTriggered: if (rootItem.refreshGameTelemetry) rootItem.refreshGameTelemetry() }
    Timer { id: profileTimeout; interval: 4000; repeat: false; onTriggered: view.pendingProfile = "" }
    Timer {
        id: captureDelay
        interval: 230
        repeat: false
        onTriggered: {
            if (view.pendingCaptureOp !== "") {
                gameActionTools.act("capture", view.pendingCaptureOp, "");
                view.pendingCaptureOp = "";
            }
        }
    }

    // Top row: active game emblem + title + GameMode/timer + Manual Game Mode switch
    RowLayout {
        id: gameHeaderRow
        Layout.fillWidth: true
        spacing: 10
        Rectangle {
            Layout.preferredWidth: 36; Layout.preferredHeight: 36
            radius: 11
            color: Style.goldFill
            IslandIcon {
                anchors.centerIn: parent
                width: 20; height: 20
                iconName: "gamepad"
                tint: Style.gold
            }
        }
        ColumnLayout {
            Layout.fillWidth: true
            spacing: 2
            Text {
                objectName: "gameTitleText"
                Layout.fillWidth: true
                text: rootItem.activeGameTitle || I18n.t(rootItem, "game.title")
                textFormat: Text.PlainText
                elide: Text.ElideRight
                color: Style.textPrimary
                font.family: Style.fontText
                font.pixelSize: Style.px(15, view.textScale)
                font.weight: Font.DemiBold
            }
            Row {
                spacing: 8
                Rectangle {
                    height: 18
                    width: badgeRow.implicitWidth + 12
                    radius: 9
                    color: view.gamemodeActive ? "#2630d158" : Style.fill
                    Row {
                        id: badgeRow
                        anchors.centerIn: parent
                        spacing: 5
                        Rectangle {
                            visible: view.gamemodeActive || rootItem.gameContextActive === true
                            anchors.verticalCenter: parent.verticalCenter
                            width: 6; height: 6; radius: 3
                            color: view.gamemodeActive ? "#30d158" : Style.gold
                        }
                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            text: view.gamemodeActive ? "GameMode" : view.autoGameDetected ? I18n.t(rootItem, "game.fullscreen") : rootItem.manualGameMode ? I18n.t(rootItem, "game.manual") : I18n.t(rootItem, "common.ready")
                            textFormat: Text.PlainText
                            color: view.gamemodeActive ? "#30d158" : Style.textSecondary
                            font.family: Style.fontText
                            font.pixelSize: Style.px(Style.sizeMicro, view.textScale)
                            font.weight: Font.DemiBold
                        }
                    }
                }
                Text {
                    objectName: "gameElapsedText"
                    visible: (rootItem.gameElapsedText || "") !== ""
                    anchors.verticalCenter: parent.verticalCenter
                    text: I18n.t(rootItem, "game.elapsed", rootItem.gameElapsedText || "00:00")
                    textFormat: Text.PlainText
                    color: Style.textSecondary
                    font.family: Style.fontNumbers
                    font.pixelSize: Style.px(Style.sizeCaption, view.textScale)
                    font.weight: Font.Medium
                    font.features: ({ "tnum": 1 })
                }
                Rectangle {
                    visible: view.fps >= 0
                    anchors.verticalCenter: parent.verticalCenter
                    height: 18
                    width: fpsBadgeRow.implicitWidth + 10
                    radius: 9
                    color: Style.fill
                    Row {
                        id: fpsBadgeRow
                        anchors.centerIn: parent
                        Text {
                            objectName: "gameViewFpsText"
                            anchors.verticalCenter: parent.verticalCenter
                            text: view.fps.toFixed(1) + " FPS" + (view.frameTimeMs > 0 && view.fps > 0 ? " · " + view.frameTimeMs.toFixed(1) + "ms" : "")
                            textFormat: Text.PlainText
                            color: Style.textPrimary
                            font.family: Style.fontNumbers
                            font.pixelSize: Style.px(Style.sizeMicro, view.textScale)
                            font.weight: Font.DemiBold
                            font.features: ({ "tnum": 1 })
                        }
                    }
                }
            }
        }
        Row {
            spacing: 8
            Layout.alignment: Qt.AlignVCenter
            Text {
                anchors.verticalCenter: parent.verticalCenter
                text: (rootItem.gameContextActive === true || rootItem.manualGameMode === true) ? I18n.t(rootItem, "common.on") : I18n.t(rootItem, "game.manual")
                textFormat: Text.PlainText
                color: (rootItem.gameContextActive === true || rootItem.manualGameMode === true) ? Style.gold : Style.textSecondary
                font.family: Style.fontText
                font.pixelSize: Style.px(Style.sizeCaption, view.textScale)
                font.weight: Font.Medium
            }
            FlatSwitch {
                objectName: "manualGameModeSwitch"
                anchors.verticalCenter: parent.verticalCenter
                on: rootItem.gameContextActive === true || rootItem.manualGameMode === true
                Accessible.name: "Manuel oyun modu"
                onClicked: {
                    if (typeof rootItem.toggleGameMode === "function") {
                        rootItem.toggleGameMode();
                    } else {
                        const next = !(rootItem.manualGameMode === true);
                        rootItem.manualGameMode = next;
                        if (next && rootItem.contextOverride) rootItem.contextOverride = false;
                    }
                }
            }
        }
    }

    // Hardware telemetry cards: CPU & GPU side by side + unified RAM/Fan bar
    RowLayout {
        id: gameTelemetryCardsRow
        Layout.fillWidth: true
        spacing: 8
        Rectangle {
            Layout.fillWidth: true
            Layout.preferredWidth: 0
            Layout.preferredHeight: 82
            radius: Style.radiusCard
            color: Style.fill
            ColumnLayout {
                anchors.fill: parent; anchors.margins: 10; spacing: 6
                RowLayout {
                    Layout.fillWidth: true; spacing: 6
                    IslandIcon { Layout.preferredWidth: 14; Layout.preferredHeight: 14; iconName: "cpu"; tint: Style.textSecondary }
                    Text {
                        Layout.fillWidth: true; Layout.minimumWidth: 0
                        text: I18n.t(rootItem, "home.cpu")
                        color: Style.textSecondary
                        font.family: Style.fontText
                        font.pixelSize: Style.px(Style.sizeCaption, view.textScale)
                        font.weight: Font.Medium
                    }
                    Text {
                        objectName: "gameCpuTempText"
                        text: view.cpuTemp > 0 ? view.cpuTemp + "°C" : "—"
                        color: view.heatColor(view.cpuTemp, 80, 88)
                        font.family: Style.fontNumbers
                        font.pixelSize: Style.px(Style.sizeBody, view.textScale)
                        font.weight: Font.DemiBold
                        font.features: ({ "tnum": 1 })
                    }
                }
                Rectangle {
                    Layout.fillWidth: true; Layout.preferredHeight: 5
                    radius: 2.5; color: Style.solidHigh
                    Rectangle {
                        width: view.cpuPercent >= 0 ? Math.max(4, parent.width * Math.min(1, view.cpuPercent / 100)) : 0
                        height: parent.height; radius: parent.radius
                        color: view.cpuTemp >= 88 ? "#ff453a" : view.cpuTemp >= 80 ? "#ff9f0a" : Style.gold
                        Behavior on width { enabled: !rootItem.reduceMotion; NumberAnimation { duration: 240; easing.type: Easing.OutCubic } }
                    }
                }
                Text {
                    objectName: "gameCpuLoadText"
                    Layout.fillWidth: true; Layout.minimumWidth: 0
                    text: I18n.t(rootItem, "home.load", (view.cpuPercent >= 0 ? view.cpuPercent : "—"))
                    color: Style.textPrimary
                    font.family: Style.fontNumbers
                    font.pixelSize: Style.px(Style.sizeCaption, view.textScale)
                    font.weight: Font.DemiBold
                    font.features: ({ "tnum": 1 })
                }
            }
        }
        Rectangle {
            Layout.fillWidth: true
            Layout.preferredWidth: 0
            Layout.preferredHeight: 82
            radius: Style.radiusCard
            color: Style.fill
            ColumnLayout {
                anchors.fill: parent; anchors.margins: 10; spacing: 6
                RowLayout {
                    Layout.fillWidth: true; spacing: 6
                    IslandIcon { Layout.preferredWidth: 14; Layout.preferredHeight: 14; iconName: "gpu"; tint: Style.textSecondary }
                    Text {
                        Layout.fillWidth: true; Layout.minimumWidth: 0
                        text: view.shortGpuName
                        elide: Text.ElideRight
                        color: Style.textSecondary
                        font.family: Style.fontText
                        font.pixelSize: Style.px(Style.sizeCaption, view.textScale)
                        font.weight: Font.Medium
                    }
                    Text {
                        objectName: "gameGpuTempText"
                        text: view.gpuTemp > 0 ? view.gpuTemp + "°C" : "—"
                        color: view.heatColor(view.gpuTemp, 78, 85)
                        font.family: Style.fontNumbers
                        font.pixelSize: Style.px(Style.sizeBody, view.textScale)
                        font.weight: Font.DemiBold
                        font.features: ({ "tnum": 1 })
                    }
                }
                Rectangle {
                    Layout.fillWidth: true; Layout.preferredHeight: 5
                    radius: 2.5; color: Style.solidHigh
                    Rectangle {
                        width: view.gpuPercent >= 0 ? Math.max(4, parent.width * Math.min(1, view.gpuPercent / 100)) : 0
                        height: parent.height; radius: parent.radius
                        color: view.gpuTemp >= 85 ? "#ff453a" : view.gpuTemp >= 78 ? "#ff9f0a" : "#30d158"
                        Behavior on width { enabled: !rootItem.reduceMotion; NumberAnimation { duration: 240; easing.type: Easing.OutCubic } }
                    }
                }
                RowLayout {
                    Layout.fillWidth: true
                    Text {
                        objectName: "gameGpuLoadText"
                        Layout.fillWidth: true; Layout.minimumWidth: 0
                        text: I18n.t(rootItem, "home.load", (view.gpuPercent >= 0 ? view.gpuPercent : "—"))
                        color: Style.textPrimary
                        font.family: Style.fontNumbers
                        font.pixelSize: Style.px(Style.sizeCaption, view.textScale)
                        font.weight: Font.DemiBold
                        font.features: ({ "tnum": 1 })
                    }
                    Text {
                        objectName: "gameGpuVramText"
                        visible: view.vramPercent >= 0
                        text: I18n.t(rootItem, "game.vram", view.vramPercent, (view.vramUsedMb / 1024).toFixed(1), (view.vramTotalMb / 1024).toFixed(0))
                        color: Style.textSecondary
                        font.family: Style.fontNumbers
                        font.pixelSize: Style.px(Style.sizeMicro, view.textScale)
                        font.features: ({ "tnum": 1 })
                    }
                }
            }
        }
    }

    // RAM + connected game-server Ping + 1% low FPS summary strip
    Rectangle {
        id: gameRamStrip
        Layout.fillWidth: true
        Layout.preferredHeight: 30
        radius: Style.capsule(height)
        color: Style.fill
        RowLayout {
            anchors.fill: parent; anchors.leftMargin: 12; anchors.rightMargin: 12; spacing: 8
            Text {
                objectName: "gameRamText"
                text: I18n.t(rootItem, "home.ram") + " " + (view.ramPercent >= 0 ? view.ramPercent + "%" : "—")
                color: Style.textPrimary
                font.family: Style.fontNumbers
                font.pixelSize: Style.px(Style.sizeCaption, view.textScale)
                font.weight: Font.DemiBold
                font.features: ({ "tnum": 1 })
            }
            Rectangle {
                visible: view.pingMs >= 0
                Layout.preferredWidth: 1
                Layout.preferredHeight: 12
                color: Style.edge
            }
            Text {
                objectName: "gameViewPingText"
                visible: view.pingMs >= 0
                text: view.pingMs + " ms"
                textFormat: Text.PlainText
                color: view.pingMs >= 120 ? "#ff453a" : view.pingMs >= 70 ? "#ff9f0a" : Style.textPrimary
                font.family: Style.fontNumbers
                font.pixelSize: Style.px(Style.sizeCaption, view.textScale)
                font.weight: Font.DemiBold
                font.features: ({ "tnum": 1 })
            }
            Text {
                objectName: "gameViewServerText"
                visible: view.pingMs >= 0 && view.gameServer !== ""
                Layout.fillWidth: true
                Layout.minimumWidth: 0
                elide: Text.ElideRight
                text: view.gameServer
                textFormat: Text.PlainText
                color: Style.textSecondary
                font.family: Style.fontNumbers
                font.pixelSize: Style.px(Style.sizeMicro, view.textScale)
                font.features: ({ "tnum": 1 })
            }
            Item {
                visible: !(view.pingMs >= 0 && view.gameServer !== "")
                Layout.fillWidth: true
            }
            Text {
                objectName: "gameLowFpsText"
                visible: view.low1Fps > 0
                text: I18n.t(rootItem, "game.low1", view.low1Fps.toFixed(1))
                color: Style.textSecondary
                font.family: Style.fontNumbers
                font.pixelSize: Style.px(Style.sizeMicro, view.textScale)
                font.features: ({ "tnum": 1 })
            }
        }
    }

    // Performance / Power mode segmented selector
    Rectangle {
        id: gamePowerRow
        Layout.fillWidth: true
        Layout.preferredHeight: 34
        radius: Style.capsule(height)
        color: Style.fill
        RowLayout {
            anchors.fill: parent; anchors.margins: 3; spacing: 4
            Repeater {
                model: view.profileChoices
                delegate: QQC2.AbstractButton {
                    id: profBtn
                    required property string modelData
                    readonly property bool selected: view.displayedProfile === modelData
                    Layout.fillWidth: true
                    Layout.preferredWidth: 0
                    Layout.fillHeight: true
                    hoverEnabled: true
                    Accessible.name: "Güç profili " + view.profileLabel(modelData)
                    onClicked: view.applyProfile(modelData)
                    background: Rectangle {
                        radius: Style.capsule(height)
                        color: profBtn.selected ? Style.goldFillHover : profBtn.hovered ? Style.fillHover : "transparent"
                    }
                    contentItem: RowLayout {
                        spacing: 5
                        Item { Layout.fillWidth: true }
                        IslandIcon {
                            Layout.preferredWidth: 13; Layout.preferredHeight: 13
                            iconName: view.profileIconName(profBtn.modelData)
                            tint: profBtn.selected ? Style.gold : Style.textSecondary
                        }
                        Text {
                            text: view.profileLabel(profBtn.modelData)
                            color: profBtn.selected ? Style.gold : Style.textPrimary
                            font.family: Style.fontText
                            font.pixelSize: Style.px(Style.sizeCaption, view.textScale)
                            font.weight: profBtn.selected ? Font.DemiBold : Font.Medium
                        }
                        Item { Layout.fillWidth: true }
                    }
                }
            }
        }
    }

    // Quick game actions row: DND, Mic Mute, Screenshot, Screen Record
    RowLayout {
        id: gameQuickRow
        Layout.fillWidth: true
        spacing: 8
        Repeater {
            model: [
                { id: "dnd", label: I18n.t(rootItem, "game.action.dnd_full"), icon: rootItem.dnd ? "bell-off" : "bell", active: rootItem.dnd === true, danger: false },
                { id: "mic", label: rootItem.audio.micMuted ? I18n.t(rootItem, "game.action.mic_muted") : I18n.t(rootItem, "game.action.mic_full"), icon: rootItem.audio.micMuted ? "mic-off" : "mic", active: rootItem.audio.micMuted === true, danger: false, enabled: rootItem.audio.micAvailable },
                { id: "shot", label: I18n.t(rootItem, "game.action.shot_full"), icon: "camera", active: false, danger: false },
                { id: "rec", label: (rootItem.screenRecording && rootItem.screenStoppable) ? I18n.t(rootItem, "game.action.rec_stop") : I18n.t(rootItem, "game.action.rec_full"), icon: "record", active: rootItem.screenRecording === true, danger: rootItem.screenRecording === true }
            ]
            delegate: QQC2.AbstractButton {
                id: actBtn
                required property var modelData
                Layout.fillWidth: true
                Layout.preferredWidth: 0
                Layout.preferredHeight: 36
                enabled: modelData.enabled !== false
                hoverEnabled: true
                Accessible.name: modelData.label
                onClicked: {
                    if (modelData.id === "dnd") rootItem.toggleDnd();
                    else if (modelData.id === "mic") rootItem.audio.toggleMicMute();
                    else if (modelData.id === "shot") view.triggerCapture("screenshot");
                    else if (modelData.id === "rec") {
                        if (rootItem.screenRecording && rootItem.screenStoppable) rootItem.stopRecording();
                        else view.triggerCapture("record");
                    }
                }
                background: Rectangle {
                    radius: Style.capsule(height)
                    color: actBtn.modelData.danger ? "#33ff453a"
                        : actBtn.modelData.active ? Style.goldFill
                        : actBtn.down ? Style.fillPress : actBtn.hovered ? Style.fillHover : Style.fill
                    opacity: actBtn.enabled ? 1 : Style.disabledOpacity
                }
                contentItem: RowLayout {
                    spacing: 5
                    Item { Layout.fillWidth: true }
                    IslandIcon {
                        Layout.preferredWidth: 14; Layout.preferredHeight: 14
                        iconName: actBtn.modelData.icon
                        tint: actBtn.modelData.danger ? "#ff453a" : actBtn.modelData.active ? Style.gold : Style.ink
                    }
                    Text {
                        text: actBtn.modelData.id === "dnd" ? I18n.t(rootItem, "game.action.dnd") : actBtn.modelData.id === "mic" ? I18n.t(rootItem, "game.action.mic") : actBtn.modelData.id === "shot" ? I18n.t(rootItem, "game.action.shot") : (actBtn.modelData.danger ? I18n.t(rootItem, "game.action.stop") : I18n.t(rootItem, "game.action.rec"))
                        color: actBtn.modelData.danger ? "#ff453a" : actBtn.modelData.active ? Style.gold : Style.textPrimary
                        font.family: Style.fontText
                        font.pixelSize: Style.px(Style.sizeCaption, view.textScale)
                        font.weight: Font.Medium
                    }
                    Item { Layout.fillWidth: true }
                }
            }
        }
    }

    // Instant Replay row: arm low-RAM rolling H.264 buffer (~90 MB GPU ring) + Save Last 1 Minute button
    Rectangle {
        id: gameReplayRow
        objectName: "gameReplayRow"
        Layout.fillWidth: true
        Layout.preferredHeight: 36
        radius: Style.capsule(height)
        color: Style.fill
        readonly property var replay: (rootItem && rootItem.gameReplayBackend !== undefined) ? rootItem.gameReplayBackend : null
        readonly property bool armed: !!(replay && replay.armed === true)
        readonly property bool buffering: !!(replay && replay.buffering === true)
        readonly property bool saving: !!(replay && replay.saving === true)
        readonly property int bufferedSec: replay ? Number(replay.bufferedSec || 0) : 0
        readonly property int bufferMb: replay ? Number(replay.bufferMb || 0) : 0
        readonly property string savedPath: replay ? String(replay.lastSavedPath || "") : ""
        readonly property string statusNote: replay ? String(replay.statusNote || "") : ""

        RowLayout {
            anchors.fill: parent
            anchors.leftMargin: 6
            anchors.rightMargin: 6
            spacing: 6

            QQC2.AbstractButton {
                id: replayArmBtn
                objectName: "gameReplayToggleBtn"
                Layout.fillHeight: true
                Layout.topMargin: 3
                Layout.bottomMargin: 3
                implicitWidth: armRow.implicitWidth + 14
                padding: 0
                hoverEnabled: true
                Accessible.name: I18n.t(rootItem, "game.replay.arm")
                onClicked: {
                    if (rootItem && typeof rootItem.toggleGameReplay === "function") rootItem.toggleGameReplay();
                    else if (gameReplayRow.replay && typeof gameReplayRow.replay.toggleArmed === "function") gameReplayRow.replay.toggleArmed();
                }
                background: Rectangle {
                    radius: Style.capsule(height)
                    color: gameReplayRow.armed
                        ? "#2230d158"
                        : (replayArmBtn.down ? Style.fillPress : replayArmBtn.hovered ? Style.fillHover : "transparent")
                }
                contentItem: Item {
                    Row {
                        id: armRow
                        anchors.centerIn: parent
                        spacing: 5
                        Rectangle {
                            anchors.verticalCenter: parent.verticalCenter
                            width: 6; height: 6; radius: 3
                            color: gameReplayRow.armed ? (gameReplayRow.buffering ? "#30d158" : Style.gold) : "#44ffffff"
                        }
                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            text: gameReplayRow.armed
                                ? (gameReplayRow.bufferedSec > 0 ? (gameReplayRow.bufferedSec + "s" + (gameReplayRow.bufferMb > 0 ? (" · " + gameReplayRow.bufferMb + "M") : "")) : I18n.t(rootItem, "game.replay.armed"))
                                : I18n.t(rootItem, "game.replay.arm")
                            textFormat: Text.PlainText
                            color: gameReplayRow.armed ? "#8ae5a6" : Style.textSecondary
                            font.family: Style.fontNumbers
                            font.pixelSize: Style.px(Style.sizeCaption, view.textScale)
                            font.weight: Font.Medium
                            font.features: ({ "tnum": 1 })
                        }
                    }
                }
            }

            Text {
                Layout.fillWidth: true
                Layout.minimumWidth: 0
                elide: Text.ElideRight
                text: gameReplayRow.statusNote !== "" ? gameReplayRow.statusNote : I18n.t(rootItem, "game.replay.hint")
                textFormat: Text.PlainText
                color: gameReplayRow.statusNote !== "" ? Style.textPrimary : Style.textTertiary
                font.family: Style.fontText
                font.pixelSize: Style.px(Style.sizeMicro, view.textScale)
            }

            QQC2.AbstractButton {
                id: replayDirBtn
                objectName: "gameReplayOpenDirBtn"
                visible: gameReplayRow.savedPath !== "" && !gameReplayRow.saving
                Layout.fillHeight: true
                Layout.topMargin: 4
                Layout.bottomMargin: 4
                implicitWidth: Math.max(46, replayDirTxt.implicitWidth + 12)
                padding: 0
                hoverEnabled: true
                onClicked: if (gameReplayRow.replay && typeof gameReplayRow.replay.openFolder === "function") gameReplayRow.replay.openFolder()
                background: Rectangle {
                    radius: Style.capsule(height)
                    color: replayDirBtn.down ? Style.fillPress : replayDirBtn.hovered ? Style.fillHover : "#1830d158"
                }
                contentItem: Item {
                    Text {
                        id: replayDirTxt
                        anchors.centerIn: parent
                        text: I18n.t(rootItem, "game.recordings")
                        textFormat: Text.PlainText
                        color: "#30d158"
                        font.family: Style.fontText
                        font.pixelSize: Style.px(Style.sizeMicro, view.textScale)
                        font.weight: Font.Medium
                    }
                }
            }

            QQC2.AbstractButton {
                id: replaySaveBtn
                objectName: "gameReplaySaveBtn"
                Layout.fillHeight: true
                Layout.topMargin: 3
                Layout.bottomMargin: 3
                implicitWidth: Math.max(96, replaySaveRow.implicitWidth + 16)
                padding: 0
                hoverEnabled: true
                enabled: !gameReplayRow.saving
                Accessible.name: I18n.t(rootItem, "game.replay.save")
                onClicked: {
                    if (rootItem && typeof rootItem.saveGameReplayLastMinute === "function") rootItem.saveGameReplayLastMinute();
                    else if (gameReplayRow.replay && typeof gameReplayRow.replay.saveLastMinute === "function") gameReplayRow.replay.saveLastMinute();
                }
                background: Rectangle {
                    radius: Style.capsule(height)
                    color: gameReplayRow.saving ? Style.goldFillHover
                        : gameReplayRow.armed ? (replaySaveBtn.down ? Style.fillPress : replaySaveBtn.hovered ? Style.goldFillHover : Style.goldFill)
                        : (replaySaveBtn.down ? Style.fillPress : replaySaveBtn.hovered ? Style.fillHover : "#18ffffff")
                }
                contentItem: Item {
                    Row {
                        id: replaySaveRow
                        anchors.centerIn: parent
                        spacing: 5
                        IslandIcon {
                            anchors.verticalCenter: parent.verticalCenter
                            width: 12; height: 12
                            iconName: "record"
                            tint: gameReplayRow.armed ? Style.gold : Style.textPrimary
                        }
                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            text: gameReplayRow.saving ? I18n.t(rootItem, "game.replay.saving") : I18n.t(rootItem, "game.replay.save")
                            textFormat: Text.PlainText
                            color: gameReplayRow.armed ? Style.gold : Style.textPrimary
                            font.family: Style.fontText
                            font.pixelSize: Style.px(Style.sizeCaption, view.textScale)
                            font.weight: Font.DemiBold
                        }
                    }
                }
            }
        }
    }

    // Per-game top-edge HUD layout selector (saved per activeGameKey)
    Rectangle {
        id: gameHudLayoutRow
        Layout.fillWidth: true
        Layout.preferredHeight: 32
        radius: Style.capsule(height)
        color: Style.fill
        visible: rootItem.setting("showGameHud", true)
        RowLayout {
            anchors.fill: parent; anchors.margins: 3; spacing: 4
            Text {
                Layout.leftMargin: 9
                Layout.rightMargin: 4
                text: "HUD"
                color: Style.textSecondary
                font.family: Style.fontText
                font.pixelSize: Style.px(Style.sizeMicro, view.textScale)
                font.weight: Font.DemiBold
            }
            Repeater {
                model: [
                    { id: "split", label: I18n.t(rootItem, "game.hud.split") },
                    { id: "swap", label: I18n.t(rootItem, "game.hud.swap") },
                    { id: "right", label: I18n.t(rootItem, "game.hud.right") },
                    { id: "left", label: I18n.t(rootItem, "game.hud.left") }
                ]
                delegate: QQC2.AbstractButton {
                    id: hudLayoutBtn
                    required property var modelData
                    readonly property bool selected: (rootItem.activeGameHudLayout || "split") === modelData.id
                    Layout.fillWidth: true
                    Layout.preferredWidth: 0
                    Layout.fillHeight: true
                    hoverEnabled: true
                    Accessible.name: "HUD konumu " + modelData.label
                    onClicked: if (rootItem.setGameHudLayout) rootItem.setGameHudLayout(modelData.id)
                    background: Rectangle {
                        radius: Style.capsule(height)
                        color: hudLayoutBtn.selected ? Style.goldFillHover : hudLayoutBtn.hovered ? Style.fillHover : "transparent"
                    }
                    contentItem: Text {
                        text: hudLayoutBtn.modelData.label
                        horizontalAlignment: Text.AlignHCenter
                        verticalAlignment: Text.AlignVCenter
                        elide: Text.ElideRight
                        color: hudLayoutBtn.selected ? Style.gold : Style.textPrimary
                        font.family: Style.fontText
                        font.pixelSize: Style.px(Style.sizeCaption, view.textScale)
                        font.weight: hudLayoutBtn.selected ? Font.DemiBold : Font.Medium
                    }
                }
            }
        }
    }

    // Active meeting / Discord call card (roster + elapsed + Mic & Camera toggles) inside Game Mode
    Loader {
        id: gameMeetingLoader
        visible: active
        Layout.fillWidth: true
        Layout.preferredHeight: item ? item.implicitHeight : 0
        active: rootItem.meetingInGameActive !== undefined
            ? rootItem.meetingInGameActive === true
            : rootItem.meetingDiscordInGame === true
        sourceComponent: Component {
            Rectangle {
                id: gameMeetingCard
                objectName: "gameDiscordCard"
                implicitHeight: gameMeetingCol.implicitHeight + 16
                radius: Style.radiusCard
                color: "#cc141414"
                border.width: 1
                border.color: Style.edge
                readonly property string platform: rootItem.meetingPlatform || ""
                readonly property string appName: rootItem.meetingAppName || I18n.t(rootItem, "call.meeting")
                readonly property color accent: rootItem.meetingBrandColor !== undefined ? rootItem.meetingBrandColor : "#58a6ff"
                readonly property bool hasRoster: (rootItem.meetingRosterActive !== undefined ? rootItem.meetingRosterActive === true : (platform === "discord" || rootItem.meetingDiscordActive === true)) && rootItem.meetingParticipantsList && rootItem.meetingParticipantsList.length > 0
                readonly property bool hasSecondaryMeeting: (rootItem.meetingAppsText !== undefined && String(rootItem.meetingAppsText).indexOf(" + ") >= 0) || (hasRoster && platform !== "discord" && platform !== "call")
                readonly property bool winRecActive: rootItem.meetingRecordingActive === true
                readonly property bool winRecStopping: rootItem.meetingRecordingStopping === true
                readonly property string winRecSaved: String(rootItem.meetingRecordingSavedPath || "")
                readonly property string winRecElapsed: (rootItem.formatDurationSec && Number(rootItem.meetingRecordingElapsedSec || 0) >= 0) ? rootItem.formatDurationSec(Number(rootItem.meetingRecordingElapsedSec || 0)) : "00:00"
                ColumnLayout {
                    id: gameMeetingCol
                    anchors.fill: parent
                    anchors.margins: 8
                    spacing: 7
                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 7
                        MeetingLogo {
                            objectName: "gameMeetingLogo"
                            Layout.preferredWidth: 22; Layout.preferredHeight: 22
                            platform: gameMeetingCard.platform
                            appName: gameMeetingCard.appName
                            clientApp: rootItem.meetingClientApp !== undefined ? rootItem.meetingClientApp : gameMeetingCard.appName
                            detail: rootItem.meetingLogoDetail !== undefined ? String(rootItem.meetingLogoDetail || "") : (rootItem.meetingDetailText !== undefined ? String(rootItem.meetingDetailText || "") : "")
                        }
                        Text {
                            objectName: "gameMeetingTitleText"
                            Layout.fillWidth: true
                            Layout.minimumWidth: 0
                            text: (rootItem.meetingAppsText !== undefined && rootItem.meetingAppsText)
                                ? String(rootItem.meetingAppsText)
                                : (rootItem.meetingPillTitleText !== undefined && rootItem.meetingPillTitleText)
                                    ? String(rootItem.meetingPillTitleText)
                                    : gameMeetingCard.appName
                            textFormat: Text.PlainText
                            elide: Text.ElideRight
                            color: gameMeetingCard.accent
                            font.family: Style.fontText
                            font.pixelSize: Style.px(Style.sizeCaption, view.textScale)
                            font.weight: Font.DemiBold
                        }
                        AudioBarsMark {
                            objectName: "gameViewMeetingRhythm"
                            visible: !gameMeetingCard.hasRoster
                            rootItem: view.rootItem
                            active: visible
                            barColor: gameMeetingCard.accent
                            Layout.preferredWidth: 14; Layout.preferredHeight: 18
                            Layout.alignment: Qt.AlignVCenter
                        }
                        QQC2.AbstractButton {
                            id: gameMeetRecBtn
                            objectName: "gameMeetingRecordBtn"
                            Layout.alignment: Qt.AlignVCenter
                            implicitHeight: 22; implicitWidth: Math.max(50, gameRecRow.implicitWidth + 14)
                            padding: 0; hoverEnabled: true
                            enabled: !gameMeetingCard.winRecStopping && typeof rootItem.toggleMeetingWindowRecording === "function"
                            Accessible.name: gameMeetingCard.winRecActive ? "Toplantı penceresi kaydını durdur" : "Toplantı penceresini kaydet"
                            onClicked: if (typeof rootItem.toggleMeetingWindowRecording === "function") rootItem.toggleMeetingWindowRecording()
                            background: Rectangle {
                                radius: Style.capsule(height)
                                color: gameMeetingCard.winRecActive
                                    ? (gameMeetRecBtn.down ? "#5ce0524a" : gameMeetRecBtn.hovered ? "#44e0524a" : "#2ee0524a")
                                    : (gameMeetRecBtn.down ? Style.fillPress : gameMeetRecBtn.hovered ? Style.fillHover : Style.fill)
                            }
                            contentItem: Item {
                                Row {
                                    id: gameRecRow
                                    anchors.centerIn: parent
                                    spacing: 4
                                    IslandIcon {
                                        anchors.verticalCenter: parent.verticalCenter
                                        width: 10; height: 10
                                        iconName: "record"
                                        tint: gameMeetingCard.winRecActive ? Style.danger : Style.textBody
                                    }
                                    Text {
                                        anchors.verticalCenter: parent.verticalCenter
                                        text: gameMeetingCard.winRecStopping ? I18n.t(rootItem, "game.saving")
                                            : (gameMeetingCard.winRecActive ? (I18n.t(rootItem, "game.action.stop") + " · " + gameMeetingCard.winRecElapsed) : I18n.t(rootItem, "home.record"))
                                        textFormat: Text.PlainText
                                        color: gameMeetingCard.winRecActive ? Style.danger : Style.textPrimary
                                        font.family: Style.fontText
                                        font.pixelSize: Style.px(Style.sizeMicro, view.textScale)
                                        font.weight: Font.Medium
                                    }
                                }
                            }
                        }
                        QQC2.AbstractButton {
                            objectName: "gameMeetingRecordDirBtn"
                            visible: gameMeetingCard.winRecSaved !== "" && !gameMeetingCard.winRecActive && !gameMeetingCard.winRecStopping
                            Layout.alignment: Qt.AlignVCenter
                            implicitHeight: 22; implicitWidth: Math.max(44, gameRecDirLbl.implicitWidth + 12)
                            padding: 0; hoverEnabled: true
                            Accessible.name: "Toplantı kaydını klasörde aç"
                            onClicked: if (typeof rootItem.openMeetingRecordingsFolder === "function") rootItem.openMeetingRecordingsFolder()
                            background: Rectangle {
                                radius: Style.capsule(height)
                                color: parent.down ? Style.fillPress : parent.hovered ? Style.fillHover : Style.fill
                            }
                            contentItem: Item {
                                Text {
                                    id: gameRecDirLbl
                                    anchors.centerIn: parent
                                    text: I18n.t(rootItem, "game.recordings")
                                    textFormat: Text.PlainText
                                    color: "#30d158"
                                    font.family: Style.fontText
                                    font.pixelSize: Style.px(Style.sizeMicro, view.textScale)
                                    font.weight: Font.Medium
                                }
                            }
                        }
                        Row {
                            Layout.alignment: Qt.AlignVCenter
                            spacing: 4
                            Rectangle {
                                visible: (rootItem.meetingElapsedText || "") !== ""
                                anchors.verticalCenter: parent.verticalCenter
                                width: 5; height: 5; radius: 2.5
                                color: gameMeetingCard.accent
                                SequentialAnimation on opacity {
                                    running: gameMeetingLoader.active && !rootItem.reduceMotion
                                    loops: Animation.Infinite
                                    NumberAnimation { to: 0.35; duration: 900; easing.type: Easing.InOutSine }
                                    NumberAnimation { to: 1.0; duration: 900; easing.type: Easing.InOutSine }
                                }
                            }
                            Text {
                                objectName: "gameViewMeetingElapsed"
                                visible: (rootItem.meetingElapsedText || "") !== ""
                                anchors.verticalCenter: parent.verticalCenter
                                text: rootItem.meetingElapsedText || ""
                                textFormat: Text.PlainText
                                color: gameMeetingCard.accent
                                font.family: Style.fontNumbers
                                font.pixelSize: Style.px(Style.sizeCaption, view.textScale)
                                font.weight: Font.DemiBold
                                font.features: ({ "tnum": 1 })
                            }
                        }
                    }
                    DiscordRoster {
                        objectName: "gameViewDiscordRoster"
                        visible: gameMeetingCard.hasRoster
                        Layout.fillWidth: true
                        rootItem: view.rootItem
                        compact: false
                        accentColor: gameMeetingCard.accent
                        maxVisible: (view.rootItem && view.rootItem.meetingPlatform === "call") ? 6 : 4
                    }
                    MeetingMediaControls {
                        objectName: "gameMeetingControls"
                        Layout.fillWidth: true
                        rootItem: view.rootItem
                        brandColor: gameMeetingCard.accent
                        buttonHeight: 28
                        micObjectName: "gameMeetingMicToggleBtn"
                        camObjectName: "gameMeetingCamToggleBtn"
                        noticeObjectName: "gameMeetingCameraNotice"
                    }
                }
            }
        }
    }

    // Mini media controls when music/media is playing or paused during game
    Loader {
        id: gameMiniMediaLoader
        visible: active
        Layout.fillWidth: true
        Layout.preferredHeight: item ? item.implicitHeight : 0
        active: rootItem.hasMedia && rootItem.setting("showMedia", true)
        sourceComponent: Component {
            Rectangle {
                objectName: "gameMiniMediaCard"
                implicitHeight: 52
                radius: Style.radiusCard
                color: Style.fill
                RowLayout {
                    anchors.fill: parent; anchors.leftMargin: 10; anchors.rightMargin: 8; spacing: 10
                    Item {
                        Layout.preferredWidth: 34; Layout.preferredHeight: 34
                        Rectangle { anchors.fill: parent; radius: 8; color: Style.solidHigh }
                        Rectangle { id: miniMask; anchors.fill: parent; radius: 8; color: "black"; layer.enabled: miniArt.status === Image.Ready && miniArt.visible; visible: false }
                        Image {
                            id: miniArt
                            anchors.fill: parent
                            source: rootItem.effectiveArtUrl !== undefined ? rootItem.effectiveArtUrl : (rootItem.currentPlayer ? rootItem.currentPlayer.artUrl : "")
                            sourceSize: Qt.size(96, 96)
                            fillMode: Image.PreserveAspectCrop; asynchronous: true
                            visible: status === Image.Ready
                            layer.enabled: status === Image.Ready && visible
                            layer.effect: MultiEffect { maskEnabled: true; maskSource: miniMask; maskThresholdMin: 0.5; maskSpreadAtMin: 1.0 }
                        }
                        IslandIcon { anchors.centerIn: parent; width: 16; height: 16; iconName: "music"; visible: miniArt.status !== Image.Ready; tint: Style.gold }
                        TapHandler { onTapped: rootItem.activeTab = 0 }
                    }
                    ColumnLayout {
                        Layout.fillWidth: true; spacing: 1
                        Text {
                            Layout.fillWidth: true
                            text: rootItem.currentPlayer ? String(rootItem.currentPlayer.track || rootItem.currentPlayer.identity || I18n.t(rootItem, "media.title")) : ""
                            textFormat: Text.PlainText; elide: Text.ElideRight
                            color: Style.textPrimary; font.family: Style.fontText
                            font.pixelSize: Style.px(Style.sizeCaption, view.textScale); font.weight: Font.DemiBold
                        }
                        Text {
                            Layout.fillWidth: true
                            text: rootItem.currentPlayer ? String(rootItem.currentPlayer.artist || "") : ""
                            textFormat: Text.PlainText; elide: Text.ElideRight
                            color: Style.textSecondary; font.family: Style.fontText
                            font.pixelSize: Style.px(Style.sizeMicro, view.textScale)
                        }
                        TapHandler { onTapped: rootItem.activeTab = 0 }
                    }
                    IslandButton { quiet: true; implicitWidth: 30; implicitHeight: 30; iconSize: 16; text: I18n.t(rootItem, "media.prev"); iconName: "media-skip-backward"; enabled: !!rootItem.currentPlayer && rootItem.currentPlayer.canGoPrevious; onClicked: if (rootItem.currentPlayer) rootItem.currentPlayer.Previous(); reducedMotion: rootItem.reduceMotion }
                    IslandButton { implicitWidth: 32; implicitHeight: 32; iconSize: 17; text: rootItem.isPlaying ? I18n.t(rootItem, "media.pause") : I18n.t(rootItem, "media.play"); iconName: rootItem.isPlaying ? "media-playback-pause" : "media-playback-start"; prominent: true; enabled: !!rootItem.currentPlayer && (rootItem.isPlaying ? rootItem.currentPlayer.canPause : rootItem.currentPlayer.canControl); onClicked: if (rootItem.currentPlayer) rootItem.currentPlayer.PlayPause(); reducedMotion: rootItem.reduceMotion }
                    IslandButton { quiet: true; implicitWidth: 30; implicitHeight: 30; iconSize: 16; text: I18n.t(rootItem, "media.next"); iconName: "media-skip-forward"; enabled: !!rootItem.currentPlayer && rootItem.currentPlayer.canGoNext; onClicked: if (rootItem.currentPlayer) rootItem.currentPlayer.Next(); reducedMotion: rootItem.reduceMotion }
                }
            }
        }
    }

    Item { Layout.fillHeight: true }
}
