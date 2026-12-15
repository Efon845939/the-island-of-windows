// SPDX-License-Identifier: GPL-3.0-or-later
import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import "IslandStyle.js" as Style
import "ControlCenterCatalog.js" as CCCatalog

// Apple iOS 18-inspired resizable modular Control Center widget tile (1x1, 2x1, 2x2, 4x1).
Item {
    id: tile
    required property var rootItem
    required property var homeView
    required property var entry          // { index, id, size, w, h, col, row }
    property bool editMode: false
    property real cellW: 100
    property real cellH: 52
    property real gap: 8
    property int fontScale: 115

    signal removeClicked(int idx)
    signal resizeClicked(int idx)
    signal moveLeftClicked(int idx)
    signal moveRightClicked(int idx)

    readonly property var wData: (rootItem && rootItem.ccWidgetsData) ? rootItem.ccWidgetsData : ({ services: {}, apps: [] })
    readonly property var services: (wData && wData.services) ? wData.services : ({})
    readonly property var meta: CCCatalog.widgetMeta(entry ? entry.id : "", wData)
    readonly property string wid: entry ? String(entry.id || "") : ""
    readonly property int spanW: entry ? Number(entry.w || 1) : 1
    readonly property int spanH: entry ? Number(entry.h || 1) : 1
    readonly property bool isTiny: spanW === 1 && spanH === 1
    readonly property bool isLarge: spanW >= 2 && spanH >= 2

    readonly property var claudeInfo: (services && services.claude_5h) ? services.claude_5h : ({})
    readonly property var codexInfo: (services && services.codex_5h) ? services.codex_5h : ({})
    readonly property var ollamaInfo: (services && services.ollama) ? services.ollama : ({})

    readonly property bool activeState: {
        if (!rootItem || !homeView) return false;
        if (wid === "dnd") return rootItem.dnd === true;
        if (wid === "gamemode") return rootItem.manualGameMode === true || rootItem.gameContextActive === true;
        if (wid === "wifi") return !!(homeView.wired || (homeView.radios && homeView.radios.wifi));
        if (wid === "bluetooth") return !!(homeView.radios && homeView.radios.bluetooth);
        if (wid === "keep_awake") return !!(rootItem.powerControls && rootItem.powerControls.inhibition && rootItem.powerControls.inhibition.isManuallyInhibited);
        if (wid === "mic_mute") return !!(rootItem.audio && rootItem.audio.micMuted);
        if (wid === "claude_5h") return claudeInfo.active === true;
        if (wid === "codex_5h") return codexInfo.active === true;
        if (wid === "ollama") return ollamaInfo.running === true;
        if (wid === "notifications") return Number(rootItem.unreadCount || 0) > 0;
        return false;
    }

    readonly property int metricPct: {
        if (wid === "claude_5h") return Number(claudeInfo.remainingPct !== undefined ? claudeInfo.remainingPct : 100);
        if (wid === "codex_5h") return Number(codexInfo.remainingPct !== undefined ? codexInfo.remainingPct : 100);
        if (wid === "battery" && homeView) return Math.max(0, Number(homeView.batteryLevel || 0));
        if (wid === "sys_cpu" && homeView) return Math.max(0, Math.round(Number(homeView.cpuUsage || 0)));
        return -1;
    }

    readonly property color accentTone: {
        if (wid === "claude_5h") {
            return (claudeInfo.limitHit || metricPct <= 15) ? "#ff5c5c" : (metricPct <= 40 ? "#ff9f0a" : "#e8a87c");
        }
        if (wid === "codex_5h") {
            return metricPct <= 15 ? "#ff5c5c" : (metricPct <= 40 ? "#ff9f0a" : "#74d4ff");
        }
        if (wid === "battery") return metricPct <= 20 ? "#ff5c5c" : "#4cd964";
        return activeState ? Style.gold : Style.ink;
    }

    readonly property string liveTitle: {
        if (wid === "weather_mini" && rootItem && rootItem.weatherTemp) return String(rootItem.weatherCity || "Hava") + " " + String(rootItem.weatherTemp);
        if (wid === "calendar_next" && rootItem && rootItem.upcomingEvent && rootItem.upcomingEvent.title) return String(rootItem.upcomingEvent.title);
        if (wid === "sys_cpu" && homeView) return "CPU %" + Math.round(Number(homeView.cpuUsage || 0)) + " · RAM %" + Math.round(Number(homeView.ramUsage || 0));
        return String(meta.title || wid);
    }

    readonly property string liveSubtitle: {
        if (wid === "claude_5h") return String(claudeInfo.statusText || "Hazır · 5s");
        if (wid === "codex_5h") return String(codexInfo.statusText || "Hazır · 5s");
        if (wid === "ollama") return String(ollamaInfo.statusText || "Yerel AI");
        if (wid === "sys_cpu" && homeView) return "GPU %" + Math.round(Number(homeView.gpuUsage || 0)) + " · VRAM %" + Math.round(Number(homeView.vramUsage || 0));
        if (wid === "weather_mini" && rootItem) return String(rootItem.weatherDesc || "Hava Durumu");
        if (wid === "calendar_next" && rootItem && rootItem.upcomingEvent) return String(rootItem.upcomingEvent.countdown || "Takvim boş");
        if (wid === "notifications" && rootItem) return Number(rootItem.unreadCount || 0) > 0 ? (rootItem.unreadCount + " bildirim") : "Temiz";
        return String(meta.detail || "");
    }

    x: (entry ? Number(entry.col || 0) : 0) * (cellW + gap)
    y: (entry ? Number(entry.row || 0) : 0) * (cellH + gap)
    width: Math.max(32, spanW * cellW + Math.max(0, spanW - 1) * gap)
    height: Math.max(32, spanH * cellH + Math.max(0, spanH - 1) * gap)

    Behavior on x { enabled: !(rootItem && rootItem.reduceMotion); NumberAnimation { duration: 190; easing.type: Easing.OutCubic } }
    Behavior on y { enabled: !(rootItem && rootItem.reduceMotion); NumberAnimation { duration: 190; easing.type: Easing.OutCubic } }
    Behavior on width { enabled: !(rootItem && rootItem.reduceMotion); NumberAnimation { duration: 190; easing.type: Easing.OutCubic } }
    Behavior on height { enabled: !(rootItem && rootItem.reduceMotion); NumberAnimation { duration: 190; easing.type: Easing.OutCubic } }

    Rectangle {
        id: cardBg
        anchors.fill: parent
        radius: tile.isTiny ? 15 : 16
        color: tileMouse.pressed ? Style.fillPress
            : tileMouse.containsMouse ? "#12ffffff"
            : (tile.activeState ? "#12ffffff" : "#06ffffff")
        border.width: tile.editMode ? 1.1 : 0.9
        border.color: tile.editMode ? "#58f0c36d"
            : (tile.activeState ? "#38ffffff" : (tileMouse.containsMouse ? "#2cffffff" : "#1cffffff"))
        Behavior on color { ColorAnimation { duration: 120 } }

        // Optional desktop icon for installed third-party apps
        Kirigami.Icon {
            visible: !tile.isLarge && !!tile.meta.desktopIcon
            anchors.left: tile.isTiny ? undefined : parent.left
            anchors.leftMargin: tile.isTiny ? 0 : 12
            anchors.centerIn: tile.isTiny ? parent : undefined
            anchors.verticalCenter: tile.isTiny ? undefined : parent.verticalCenter
            width: tile.isTiny ? 20 : 22
            height: width
            source: String(tile.meta.desktopIcon || "")
        }

        // Compact 1x1 layout
        Column {
            visible: tile.isTiny && !tile.meta.desktopIcon
            anchors.centerIn: parent
            spacing: 2
            IslandIcon {
                anchors.horizontalCenter: parent.horizontalCenter
                width: tile.metricPct >= 0 ? 15 : 19
                height: width
                iconName: String(tile.meta.icon || "sparkles")
                tint: tile.accentTone
            }
            Text {
                visible: tile.metricPct >= 0
                anchors.horizontalCenter: parent.horizontalCenter
                renderType: Text.NativeRendering
                text: "%" + tile.metricPct
                color: tile.accentTone
                font.family: Style.fontNumbers
                font.pixelSize: 10
                font.weight: Font.Bold
                font.features: ({ "tnum": 1 })
            }
        }

        // Medium 2x1 / 4x1 horizontal layout
        RowLayout {
            visible: !tile.isTiny && !tile.isLarge
            anchors.fill: parent
            anchors.leftMargin: tile.meta.desktopIcon ? 42 : 12
            anchors.rightMargin: 12
            spacing: 9

            IslandIcon {
                visible: !tile.meta.desktopIcon
                Layout.preferredWidth: 18
                Layout.preferredHeight: 18
                iconName: String(tile.meta.icon || "sparkles")
                tint: tile.accentTone
            }

            ColumnLayout {
                Layout.fillWidth: true
                spacing: 1
                Text {
                    renderType: Text.NativeRendering
                    Layout.fillWidth: true
                    text: tile.liveTitle
                    textFormat: Text.PlainText
                    color: Style.textPrimary
                    font.family: Style.fontText
                    font.pixelSize: Style.px(11, tile.fontScale)
                    font.weight: Font.DemiBold
                    elide: Text.ElideRight
                }
                Text {
                    renderType: Text.NativeRendering
                    visible: tile.liveSubtitle !== ""
                    Layout.fillWidth: true
                    text: tile.liveSubtitle
                    textFormat: Text.PlainText
                    color: tile.metricPct >= 0 ? tile.accentTone : Style.textSecondary
                    font.family: Style.fontText
                    font.pixelSize: Style.px(9.5, tile.fontScale)
                    elide: Text.ElideRight
                }
            }

            // Progress pill for quota/percentage widgets
            Rectangle {
                visible: tile.metricPct >= 0
                Layout.preferredWidth: 38
                Layout.preferredHeight: 5
                radius: 2.5
                color: "#22ffffff"
                Rectangle {
                    anchors.left: parent.left
                    anchors.top: parent.top
                    anchors.bottom: parent.bottom
                    width: Math.max(4, Math.round(parent.width * Math.max(0, Math.min(100, tile.metricPct)) / 100))
                    radius: 2.5
                    color: tile.accentTone
                }
            }
        }

        // Large 2x2 Apple card layout
        ColumnLayout {
            visible: tile.isLarge
            anchors.fill: parent
            anchors.margins: 12
            spacing: 6

            RowLayout {
                Layout.fillWidth: true
                spacing: 8
                Kirigami.Icon {
                    visible: !!tile.meta.desktopIcon
                    Layout.preferredWidth: 22; Layout.preferredHeight: 22
                    source: String(tile.meta.desktopIcon || "")
                }
                IslandIcon {
                    visible: !tile.meta.desktopIcon
                    Layout.preferredWidth: 20; Layout.preferredHeight: 20
                    iconName: String(tile.meta.icon || "sparkles")
                    tint: tile.accentTone
                }
                Text {
                    renderType: Text.NativeRendering
                    visible: tile.metricPct >= 0
                    Layout.fillWidth: true
                    horizontalAlignment: Text.AlignRight
                    text: "%" + tile.metricPct
                    color: tile.accentTone
                    font.family: Style.fontNumbers
                    font.pixelSize: Style.px(17, tile.fontScale)
                    font.weight: Font.Bold
                    font.features: ({ "tnum": 1 })
                }
            }

            Item { Layout.fillHeight: true }

            Rectangle {
                visible: tile.metricPct >= 0
                Layout.fillWidth: true
                Layout.preferredHeight: 6
                radius: 3
                color: "#20ffffff"
                Rectangle {
                    anchors.left: parent.left; anchors.top: parent.top; anchors.bottom: parent.bottom
                    width: Math.max(6, Math.round(parent.width * Math.max(0, Math.min(100, tile.metricPct)) / 100))
                    radius: 3
                    color: tile.accentTone
                }
            }

            Text {
                renderType: Text.NativeRendering
                Layout.fillWidth: true
                text: tile.liveTitle
                textFormat: Text.PlainText
                color: Style.textPrimary
                font.family: Style.fontText
                font.pixelSize: Style.px(12, tile.fontScale)
                font.weight: Font.DemiBold
                elide: Text.ElideRight
            }
            Text {
                renderType: Text.NativeRendering
                Layout.fillWidth: true
                text: tile.liveSubtitle
                textFormat: Text.PlainText
                color: Style.textSecondary
                font.family: Style.fontText
                font.pixelSize: Style.px(10, tile.fontScale)
                elide: Text.ElideRight
                maximumLineCount: 2
                wrapMode: Text.WordWrap
            }
        }

        MouseArea {
            id: tileMouse
            anchors.fill: parent
            enabled: !tile.editMode
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: {
                if (tile.rootItem && typeof tile.rootItem.triggerCcWidgetAction === "function") {
                    tile.rootItem.triggerCcWidgetAction(tile.wid, tile.homeView);
                }
            }
        }
    }

    // Apple iOS 18 Edit Mode Chrome: (-) remove badge, (</>) reorder, bottom-right curved resize handle
    Rectangle {
        visible: tile.editMode
        x: -5; y: -5; width: 18; height: 18; radius: 9; z: 5
        color: rmMouse.containsMouse ? "#ff453a" : "#e02b2b32"
        border.width: 1; border.color: "#66ffffff"
        Text {
            renderType: Text.NativeRendering
            anchors.centerIn: parent
            text: "−"; color: "#ffffff"; font.pixelSize: 12; font.bold: true
        }
        MouseArea {
            id: rmMouse
            anchors.fill: parent; anchors.margins: -3
            hoverEnabled: true; cursorShape: Qt.PointingHandCursor
            onClicked: tile.removeClicked(tile.entry.index)
        }
    }

    Row {
        visible: tile.editMode
        anchors.top: parent.top; anchors.topMargin: 3
        anchors.right: parent.right; anchors.rightMargin: 4
        spacing: 2; z: 5
        Rectangle {
            width: 15; height: 15; radius: 7.5
            color: mlMouse.containsMouse ? "#38ffffff" : "#20000000"
            Text { renderType: Text.NativeRendering; anchors.centerIn: parent; text: "‹"; color: "#ffffff"; font.pixelSize: 11 }
            MouseArea { id: mlMouse; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: tile.moveLeftClicked(tile.entry.index) }
        }
        Rectangle {
            width: 15; height: 15; radius: 7.5
            color: mrMouse.containsMouse ? "#38ffffff" : "#20000000"
            Text { renderType: Text.NativeRendering; anchors.centerIn: parent; text: "›"; color: "#ffffff"; font.pixelSize: 11 }
            MouseArea { id: mrMouse; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: tile.moveRightClicked(tile.entry.index) }
        }
    }

    // Apple bottom-right curved corner resize grip (cycles 1x1 -> 2x1 -> 2x2 -> 4x1 with live grid reflow)
    Item {
        visible: tile.editMode
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        width: 22; height: 22; z: 6

        Canvas {
            anchors.fill: parent
            onPaint: {
                var ctx = getContext("2d");
                ctx.clearRect(0, 0, width, height);
                ctx.strokeStyle = resizeMouse.containsMouse ? "#f0c36d" : "#ddffffff";
                ctx.lineWidth = 2.2;
                ctx.lineCap = "round";
                ctx.beginPath();
                ctx.arc(width - 10, height - 10, 7, 0.15, Math.PI * 0.45);
                ctx.stroke();
            }
            Connections {
                target: resizeMouse
                function onContainsMouseChanged() { parent.requestPaint(); }
            }
        }
        MouseArea {
            id: resizeMouse
            anchors.fill: parent
            anchors.margins: -3
            hoverEnabled: true
            cursorShape: Qt.SizeFDiagCursor
            onClicked: tile.resizeClicked(tile.entry.index)
        }
    }
}
