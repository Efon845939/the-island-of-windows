// SPDX-License-Identifier: GPL-3.0-or-later
import QtQuick
import org.kde.plasma.core as PlasmaCore
import "IslandStyle.js" as Style

PlasmaCore.Dialog {
    id: hud
    required property var rootItem
    required property bool screenReady
    required property rect screenRect
    // "left" renders FPS + frametime; "right" renders GPU + CPU telemetry.
    property string side: "left"

    readonly property var gt: rootItem && rootItem.gameTelemetry ? rootItem.gameTelemetry : ({})
    readonly property real fps: rootItem && rootItem.gameFps !== undefined ? Number(rootItem.gameFps) : (gt && Number(gt.fps) >= 0 ? Number(gt.fps) : -1)
    readonly property int pingMs: rootItem && rootItem.gamePingMs !== undefined ? Math.round(Number(rootItem.gamePingMs)) : (gt && gt.pingMs !== undefined && Number(gt.pingMs) >= 0 ? Math.round(Number(gt.pingMs)) : -1)
    readonly property int cpuPct: gt && Number(gt.cpuPercent) >= 0 ? Math.round(Number(gt.cpuPercent)) : -1
    readonly property int cpuTemp: gt && Number(gt.cpuTemp) > 0 ? Math.round(Number(gt.cpuTemp)) : -1
    readonly property int gpuPct: gt && Number(gt.gpuPercent) >= 0 ? Math.round(Number(gt.gpuPercent)) : -1
    readonly property int gpuTemp: gt && Number(gt.gpuTemp) > 0 ? Math.round(Number(gt.gpuTemp)) : -1
    readonly property int ramPct: gt && Number(gt.ramPercent) >= 0 ? Math.round(Number(gt.ramPercent)) : -1
    readonly property int vramUsedMb: gt && Number(gt.vramUsedMb) >= 0 ? Math.round(Number(gt.vramUsedMb)) : -1
    readonly property int vramTotalMb: gt && Number(gt.vramTotalMb) > 0 ? Math.round(Number(gt.vramTotalMb)) : -1
    readonly property int vramPct: (vramUsedMb >= 0 && vramTotalMb > 0) ? Math.max(0, Math.min(100, Math.round((vramUsedMb / vramTotalMb) * 100))) : -1
    readonly property real numScale: rootItem ? rootItem.setting("fontScale", 115) : 115
    readonly property int numPx: Style.px(11.5, numScale)
    readonly property color calmInk: "#e8e8ed"
    component HudStatLabel: Text {
        anchors.verticalCenter: parent.verticalCenter
        textFormat: Text.PlainText
        color: hud.calmInk
        font.family: Style.fontNumbers
        font.pixelSize: hud.numPx
        font.weight: Font.DemiBold
        font.features: ({ "tnum": 1 })
    }

    readonly property string layoutMode: rootItem && rootItem.activeGameHudLayout ? String(rootItem.activeGameHudLayout) : "split"
    readonly property bool showFpsContent: (layoutMode === "split" && side === "left")
        || (layoutMode === "swap" && side === "right")
        || (layoutMode === "right" && side === "right")
        || (layoutMode === "left" && side === "left")
    readonly property bool showHardwareContent: (layoutMode === "split" && side === "right")
        || (layoutMode === "swap" && side === "left")
        || (layoutMode === "right" && side === "right")
        || (layoutMode === "left" && side === "left")
    readonly property bool hasAnyContent: showFpsContent || showHardwareContent

    readonly property bool permitted: screenReady
        && rootItem && rootItem.gameHudSplitActive === true
        && rootItem.gameHudHidden !== true
        && (rootItem.gestureStage === undefined || rootItem.gestureStage === 0)
        && rootItem.contextOverride !== true
        && screenRect.width >= 900
        && hasAnyContent

    property real presence: 0
    property var animTimer: NumberAnimation {
        id: presenceAnim
        target: hud
        property: "presence"
    }
    function syncPresence() {
        presenceAnim.stop();
        if (!rootItem || rootItem.reduceMotion) {
            presence = permitted ? 1 : 0;
            return;
        }
        presenceAnim.easing.type = permitted ? Easing.OutCubic : Easing.InOutQuad;
        presenceAnim.duration = permitted ? 220 : 160;
        presenceAnim.to = permitted ? 1 : 0;
        presenceAnim.start();
    }
    onPermittedChanged: syncPresence()
    property var motionWatch: Connections {
        target: hud.rootItem
        function onReduceMotionChanged() { hud.syncPresence(); }
    }
    Component.onCompleted: presence = permitted ? 1 : 0

    readonly property real easedPresence: Math.max(0, Math.min(1, presence))
    readonly property real hudHeight: 28
    readonly property real hudWidth: Math.max(92, Math.min(700, Math.round(contentRow.implicitWidth + 24)))

    function heatTint(temp, warn, crit, fallbackTint) {
        if (temp >= crit) return "#ff453a";
        if (temp >= warn) return "#ff9f0a";
        return fallbackTint;
    }

    title: side === "left" ? "Efon Game FPS Island" : "Efon Game Hardware Island"
    backgroundHints: PlasmaCore.Dialog.NoBackground
    location: PlasmaCore.Types.Floating
    type: PlasmaCore.Dialog.CriticalNotification
    flags: Qt.Tool | Qt.FramelessWindowHint | Qt.WindowDoesNotAcceptFocus | Qt.WindowTransparentForInput
    outputOnly: true
    hideOnWindowDeactivate: false
    visible: easedPresence > 0.01 && screenReady && screenRect.width >= 900
    opacity: 1
    x: Math.round(side === "left" ? screenRect.x + 14 : screenRect.x + screenRect.width - width - 14)
    y: Math.round(screenRect.y)

    mainItem: Item {
        objectName: hud.side === "left" ? "gameHudLeft" : "gameHudRight"
        width: hud.hudWidth
        height: hud.hudHeight + 4
        clip: true

        GlassSurface {
            id: surface
            objectName: hud.side === "left" ? "gameHudLeftSurface" : "gameHudRightSurface"
            width: hud.hudWidth
            height: hud.hudHeight
            x: 0
            y: Math.round(-hud.hudHeight * (1 - hud.easedPresence))
            radius: 11
            topCornerRadius: 0
            solid: true
            fillOpacity: 0.36
            outlineEnabled: hud.rootItem ? hud.rootItem.setting("outlineEnabled", true) : true
            opacity: Math.min(1, hud.easedPresence * 1.45)

            Row {
                id: contentRow
                anchors.centerIn: parent
                spacing: 6

                // --- Left Top-Edge Island: Decimal FPS + Connected Game Server Ping ---
                TextMetrics {
                    id: fpsWidthProbe
                    text: hud.fps >= 100 ? "888.8 FPS" : hud.fps >= 10 ? "88.8 FPS" : "8.8 FPS"
                    font: fpsTextItem.font
                }
                TextMetrics {
                    id: pingWidthProbe
                    text: hud.pingMs >= 100 ? "888 ms" : hud.pingMs >= 10 ? "88 ms" : "8 ms"
                    font: pingTextItem.font
                }
                Text {
                    id: fpsTextItem
                    objectName: "gameHudFpsText"
                    visible: hud.showFpsContent
                    anchors.verticalCenter: parent.verticalCenter
                    width: hud.fps >= 0 ? Math.max(implicitWidth, Math.ceil(fpsWidthProbe.advanceWidth)) : implicitWidth
                    horizontalAlignment: Text.AlignRight
                    text: hud.fps >= 0 ? (hud.fps.toFixed(1) + " FPS") : "— FPS"
                    textFormat: Text.PlainText
                    color: hud.fps >= 0 && hud.fps < 35 ? "#ff9f0a" : hud.calmInk
                    font.family: Style.fontNumbers
                    font.pixelSize: hud.numPx
                    font.weight: Font.DemiBold
                    font.features: ({ "tnum": 1 })
                }
                Rectangle {
                    visible: hud.showFpsContent && hud.pingMs >= 0
                    anchors.verticalCenter: parent.verticalCenter
                    width: 1; height: 10
                    color: Qt.rgba(1, 1, 1, 0.16)
                }
                Text {
                    id: pingTextItem
                    objectName: "gameHudPingText"
                    visible: hud.showFpsContent && hud.pingMs >= 0
                    anchors.verticalCenter: parent.verticalCenter
                    width: Math.max(implicitWidth, Math.ceil(pingMetricsWidth))
                    readonly property real pingMetricsWidth: pingWidthProbe.advanceWidth
                    horizontalAlignment: Text.AlignRight
                    text: hud.pingMs + " ms"
                    textFormat: Text.PlainText
                    color: hud.pingMs >= 120 ? "#ff453a" : hud.pingMs >= 70 ? "#ff9f0a" : hud.calmInk
                    font.family: Style.fontNumbers
                    font.pixelSize: hud.numPx
                    font.weight: Font.DemiBold
                    font.features: ({ "tnum": 1 })
                }
                Rectangle {
                    visible: hud.showFpsContent && hud.showHardwareContent
                    anchors.verticalCenter: parent.verticalCenter
                    width: 1; height: 14
                    color: Qt.rgba(1, 1, 1, 0.28)
                }

                // --- Hardware Telemetry: GPU + CPU (usage | temp separated by a crisp divider) ---
                IslandIcon {
                    visible: hud.showHardwareContent
                    anchors.verticalCenter: parent.verticalCenter
                    width: 14; height: 14
                    iconName: "gpu"
                    tint: hud.heatTint(hud.gpuTemp, 82, 88, Style.textSecondary)
                }
                Text {
                    objectName: "gameHudGpuText"
                    visible: hud.showHardwareContent
                    anchors.verticalCenter: parent.verticalCenter
                    text: hud.gpuPct >= 0 ? ("GPU " + hud.gpuPct + "%") : "GPU —"
                    textFormat: Text.PlainText
                    color: hud.calmInk
                    font.family: Style.fontNumbers
                    font.pixelSize: hud.numPx
                    font.weight: Font.DemiBold
                    font.features: ({ "tnum": 1 })
                }
                Rectangle {
                    visible: hud.showHardwareContent && hud.gpuTemp > 0
                    anchors.verticalCenter: parent.verticalCenter
                    width: 1; height: 10
                    color: Qt.rgba(1, 1, 1, 0.16)
                }
                Text {
                    visible: hud.showHardwareContent && hud.gpuTemp > 0
                    anchors.verticalCenter: parent.verticalCenter
                    text: hud.gpuTemp + "°C"
                    textFormat: Text.PlainText
                    color: hud.heatTint(hud.gpuTemp, 82, 88, hud.calmInk)
                    font.family: Style.fontNumbers
                    font.pixelSize: hud.numPx
                    font.weight: Font.DemiBold
                    font.features: ({ "tnum": 1 })
                }
                Rectangle {
                    visible: hud.showHardwareContent
                    anchors.verticalCenter: parent.verticalCenter
                    width: 1; height: 14
                    color: Qt.rgba(1, 1, 1, 0.28)
                }
                IslandIcon {
                    visible: hud.showHardwareContent
                    anchors.verticalCenter: parent.verticalCenter
                    width: 14; height: 14
                    iconName: "cpu"
                    tint: hud.heatTint(hud.cpuTemp, 88, 94, Style.textSecondary)
                }
                Text {
                    objectName: "gameHudCpuText"
                    visible: hud.showHardwareContent
                    anchors.verticalCenter: parent.verticalCenter
                    text: hud.cpuPct >= 0 ? ("CPU " + hud.cpuPct + "%") : "CPU —"
                    textFormat: Text.PlainText
                    color: hud.calmInk
                    font.family: Style.fontNumbers
                    font.pixelSize: hud.numPx
                    font.weight: Font.DemiBold
                    font.features: ({ "tnum": 1 })
                }
                Rectangle {
                    visible: hud.showHardwareContent && hud.cpuTemp > 0
                    anchors.verticalCenter: parent.verticalCenter
                    width: 1; height: 10
                    color: Qt.rgba(1, 1, 1, 0.16)
                }
                Text {
                    visible: hud.showHardwareContent && hud.cpuTemp > 0
                    anchors.verticalCenter: parent.verticalCenter
                    text: hud.cpuTemp + "°C"
                    textFormat: Text.PlainText
                    color: hud.heatTint(hud.cpuTemp, 88, 94, hud.calmInk)
                    font.family: Style.fontNumbers
                    font.pixelSize: hud.numPx
                    font.weight: Font.DemiBold
                    font.features: ({ "tnum": 1 })
                }
                Rectangle {
                    visible: hud.showHardwareContent
                    anchors.verticalCenter: parent.verticalCenter
                    width: 1; height: 14
                    color: Qt.rgba(1, 1, 1, 0.28)
                }
                HudStatLabel {
                    objectName: "gameHudRamText"
                    visible: hud.showHardwareContent
                    text: hud.ramPct >= 0 ? ("RAM " + hud.ramPct + "%") : "RAM —"
                    color: hud.ramPct >= 90 ? "#ff9f0a" : hud.calmInk
                }
                Rectangle {
                    visible: hud.showHardwareContent && hud.vramPct >= 0
                    anchors.verticalCenter: parent.verticalCenter
                    width: 1; height: 14
                    color: Qt.rgba(1, 1, 1, 0.28)
                }
                HudStatLabel {
                    objectName: "gameHudVramText"
                    visible: hud.showHardwareContent && hud.vramPct >= 0
                    text: "VRAM " + hud.vramPct + "%"
                    color: hud.vramPct >= 90 ? "#ff9f0a" : hud.calmInk
                }
            }
        }
    }
}
