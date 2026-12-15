// SPDX-License-Identifier: GPL-3.0-or-later
// Floating screen-share thumbnail anchored below the pill; hovering the thumbnail reveals a 1:1 desktop-size peek.
import QtQuick
import QtQuick.Layouts
import QtQuick.Controls as QQC2
import QtQuick.Window
import org.kde.plasma.core as PlasmaCore
import "IslandStyle.js" as Style

QtObject {
    id: controller
    required property var rootItem

    property bool open: false
    property bool fullPeek: false
    property bool streamReady: false
    property bool miniStageHovered: false
    property string resolvedUuid: ""
    property string resolvedOutput: ""
    property int resolvedNodeId: 0
    property int resolvedSerial: 0
    property string resolvedWindowTitle: ""
    property string previewSourceKind: "unavailable"
    property string previewStatusText: ""
    property real anchorX: 0
    property real anchorY: 0

    readonly property bool screenActive: !!rootItem && rootItem.setting("showScreenSharePreview", true)
        && (rootItem.meetingScreenShareActive === true || rootItem.screenRecording === true)
    readonly property string targetLabel: {
        if (resolvedWindowTitle !== "") return resolvedWindowTitle;
        if (resolvedOutput !== "") return resolvedOutput;
        const raw = rootItem && rootItem.meetingScreenShareTarget ? String(rootItem.meetingScreenShareTarget).trim() : "";
        if (raw && raw.toLowerCase() !== "plasmashell") return raw;
        return rootItem && rootItem.screenRecording === true ? "Ekran Kaydı" : "Paylaşılan Ekran";
    }
    readonly property rect screenBoundsRect: {
        if (rootItem && rootItem.contextState && rootItem.contextState.outputValid && rootItem.contextState.outputRect.width > 0)
            return rootItem.contextState.outputRect;
        return Qt.rect(Screen.virtualX, Screen.virtualY, Screen.width, Screen.height);
    }

    onScreenActiveChanged: if (!screenActive) close()
    onOpenChanged: {
        if (open) {
            place();
            ensureStreamItems();
        } else {
            fullPeekTimer.stop();
            fullPeek = false;
            teardownStreamItems();
        }
    }

    function toggle() {
        if (!screenActive) { close(); return; }
        if (open) close(); else show();
    }
    function show() {
        if (!screenActive) return;
        place();
        open = true;
    }
    function close() {
        fullPeekTimer.stop();
        fullPeek = false;
        open = false;
    }

    function place() {
        const sr = screenBoundsRect;
        const overlayRect = rootItem ? rootItem.closedPillScreenRect : null;
        let pillRect = Qt.rect(0, 0, 0, 0);
        if (overlayRect && overlayRect.width > 0 && overlayRect.height > 0) {
            pillRect = overlayRect;
        } else if (rootItem && rootItem.compactRepresentationItem) {
            const compact = rootItem.compactRepresentationItem;
            if (typeof compact.bodyGlobalRect === "function") {
                pillRect = compact.bodyGlobalRect();
            } else {
                const p = compact.mapToGlobal(0, (compact.height - rootItem.compactHeight) / 2 + 8);
                pillRect = Qt.rect(p.x, p.y, compact.width, rootItem.compactHeight);
            }
        } else {
            pillRect = Qt.rect(sr.x + sr.width / 2 - 140, sr.y + 8, 280, 34);
        }
        anchorX = pillRect.x + pillRect.width / 2;
        anchorY = Math.max(sr.y + 8, pillRect.y + pillRect.height + 8);
    }

    property var _rootWatch: Connections {
        target: controller.rootItem
        ignoreUnknownSignals: true
        function onClosedPillScreenRectChanged() { if (controller.open) controller.place(); }
        function onIslandVisibleChanged() { if (controller.rootItem.islandVisible && controller.open) controller.close(); }
        function onMeetingScreenShareTargetChanged() { if (controller.open) controller.resolveSourceTarget(); }
        function onMeetingScreenShareNodeIdChanged() { if (controller.open) controller.resolveSourceTarget(); }
        function onMeetingStateChanged() { if (controller.open) controller.resolveSourceTarget(); }
    }

    property var _peekTimer: Timer {
        id: fullPeekTimer
        interval: 120
        repeat: false
        onTriggered: if (controller.open && controller.miniStageHovered) controller.fullPeek = true
    }

    // Native KDE PipeWire/Screencasting objects are loaded lazily so offscreen unit harnesses without a Wayland compositor stay warning-free.
    property var taskModelObj: null
    property var miniReqObj: null
    property var miniVideoObj: null
    property var peekReqObj: null
    property var peekVideoObj: null

    function _roleId(tm, wantedName, fallbackRole) {
        try {
            if (tm && typeof tm.roleNames === "function") {
                const roles = tm.roleNames();
                for (const rk in roles) {
                    if (String(roles[rk]) === wantedName) return Number(rk);
                }
            }
        } catch (e) {}
        return fallbackRole;
    }

    function _cleanHintTokens(raw) {
        const cleaned = String(raw || "").trim()
            .replace(/^kwin-screencast-/i, "")
            .replace(/\.desktop$/i, "")
            .toLowerCase();
        return cleaned.split(/[^a-z0-9çğıöşü]+/i).filter(t => t.length >= 2 && t !== "app" && t !== "org" && t !== "com" && t !== "net" && t !== "desktop" && t !== "bin");
    }

    function _matchOutputConnector(rawHint) {
        let h = String(rawHint || "").trim().replace(/^kwin-screencast-/i, "").trim();
        if (!h) return "";
        try {
            const screens = Qt.application.screens;
            if (screens && screens.length) {
                for (let i = 0; i < screens.length; i++) {
                    const sn = String(screens[i].name || "").trim();
                    if (!sn) continue;
                    if (sn.toLowerCase() === h.toLowerCase()) return sn;
                    // Handle HDMI-1 vs HDMI-A-1 aliases cleanly
                    if (sn.replace(/-A-/i, "-").toLowerCase() === h.replace(/-A-/i, "-").toLowerCase()) return sn;
                }
            }
        } catch (e) {}
        if (/^(eDP|HDMI|DP|VGA|DVI|LVDS|DSI|Virtual|Unknown)(?:-A)?[-A-Z0-9]*$/i.test(h)) return h;
        return "";
    }

    function _matchTaskWindow(hintStr, extraAppHint, extraPid, detailClue) {
        if (!taskModelObj || typeof taskModelObj.rowCount !== "function") return null;
        let cleanHint = String(hintStr || "").trim().replace(/^kwin-screencast-/i, "").replace(/\.desktop$/i, "").trim();
        const low = cleanHint.toLowerCase();
        if (low === "plasmashell" || low === "kwin_wayland" || low === "ekran") {
            cleanHint = "";
        }
        const hintTokens = _cleanHintTokens(cleanHint);
        const appLow = String(extraAppHint || "").trim().replace(/\.desktop$/i, "").toLowerCase();
        const appTokens = _cleanHintTokens(appLow);
        const clueLow = String(detailClue || "").trim().toLowerCase();
        const targetPid = Number(extraPid || 0);
        if (!cleanHint && !appLow && targetPid <= 0) return null;

        try {
            const winRole = _roleId(taskModelObj, "WinIdList", 262);
            const appIdRole = _roleId(taskModelObj, "AppId", 257);
            const appNameRole = _roleId(taskModelObj, "AppName", 258);
            const pidRole = _roleId(taskModelObj, "AppPid", 293);
            const activeRole = _roleId(taskModelObj, "IsActive", 272);
            const rows = taskModelObj.rowCount();
            let best = null;
            let bestScore = 0;

            for (let i = 0; i < rows; i++) {
                const idx = taskModelObj.index(i, 0);
                const wins = taskModelObj.data(idx, winRole);
                if (!wins || !wins.length || typeof wins[0] !== "string" || wins[0].length < 8) continue;
                const disp = String(taskModelObj.data(idx, 0) || "").trim();
                const aid = String(taskModelObj.data(idx, appIdRole) || "").trim();
                const aname = String(taskModelObj.data(idx, appNameRole) || "").trim();
                const pid = Number(taskModelObj.data(idx, pidRole) || 0);
                const isAct = taskModelObj.data(idx, activeRole) === true;

                const dispLow = disp.toLowerCase();
                const aidLow = aid.toLowerCase().replace(/\.desktop$/i, "");
                const anameLow = aname.toLowerCase();
                if (/^efon\s/i.test(dispLow) || aidLow.indexOf("plasmashell") >= 0) continue;

                let score = 0;
                if (cleanHint) {
                    if (dispLow === low || aidLow === low || anameLow === low) score += 120;
                    else if (dispLow.indexOf(low) >= 0 || low.indexOf(dispLow) >= 0 && dispLow.length >= 3) score += 95;
                    else if (aidLow && (aidLow.indexOf(low) >= 0 || low.indexOf(aidLow) >= 0)) score += 90;
                    else if (anameLow && (anameLow.indexOf(low) >= 0 || low.indexOf(anameLow) >= 0)) score += 80;
                    else if (hintTokens.length > 0) {
                        const hay = dispLow + " " + aidLow + " " + anameLow;
                        let matchedToks = 0;
                        for (let ti = 0; ti < hintTokens.length; ti++) {
                            if (hay.indexOf(hintTokens[ti]) >= 0) matchedToks++;
                        }
                        if (matchedToks > 0) score += 35 * matchedToks;
                    }
                } else {
                    // No PipeWire cast hint (e.g. internal browser tab share): score by sharing app identity cleanly.
                    if (targetPid > 0 && pid === targetPid) score += 80;
                    if (appLow && (aidLow === appLow || aidLow.indexOf(appLow) >= 0 || anameLow.indexOf(appLow) >= 0)) score += 70;
                    else if (appTokens.length > 0 && appTokens.some(tok => (aidLow + " " + anameLow).indexOf(tok) >= 0)) score += 45;
                }
                if (score > 0 && clueLow.length >= 3 && dispLow.indexOf(clueLow) >= 0) score += 40;
                if (score > 0 && isAct) score += 5;

                if (score > bestScore) {
                    bestScore = score;
                    best = { uuid: wins[0], title: disp || aname || aid };
                }
            }
            return bestScore >= 35 ? best : null;
        } catch (e) {
            return null;
        }
    }

    function resolveSourceTarget() {
        const rawHint = String((rootItem && rootItem.meetingScreenShareTarget) || "").trim();
        const extNodeId = Number((rootItem && rootItem.meetingScreenShareNodeId) || 0);
        const extSerial = Number((rootItem && rootItem.meetingScreenShareSerial) || 0);
        const fallbackOut = (rootItem && rootItem.contextState && rootItem.contextState.screenName)
            ? String(rootItem.contextState.screenName) : String(Screen.name || "");
        const hintLow = rawHint.toLowerCase();
        const usableHint = (hintLow !== "plasmashell" && hintLow !== "ekran") ? rawHint : "";

        // 1. Exact screen output connector (supports secondary monitors like HDMI-A-1 / DP-1!)
        const matchedOut = _matchOutputConnector(usableHint);
        if (matchedOut !== "") {
            resolvedUuid = "";
            resolvedOutput = matchedOut;
            resolvedNodeId = 0;
            resolvedSerial = 0;
            resolvedWindowTitle = "";
            previewSourceKind = "output";
            previewStatusText = "";
            return;
        }

        // 2. Shared window via TasksModel (matching title, AppId, AppName, or PipeWire kwin-screencast target)
        if (usableHint !== "") {
            const winMatch = _matchTaskWindow(
                usableHint,
                "",
                0,
                rootItem && rootItem.meetingDetailText
            );
            if (winMatch && winMatch.uuid) {
                resolvedUuid = winMatch.uuid;
                resolvedOutput = "";
                resolvedNodeId = 0;
                resolvedSerial = 0;
                resolvedWindowTitle = winMatch.title;
                previewSourceKind = "window";
                previewStatusText = "";
                return;
            }
        }

        // 3. Direct active PipeWire stream node (e.g. region share, XWayland/custom cast without TasksModel match)
        if (extNodeId > 0) {
            resolvedUuid = "";
            resolvedOutput = "";
            resolvedNodeId = extNodeId;
            resolvedSerial = extSerial;
            resolvedWindowTitle = usableHint.replace(/^kwin-screencast-/i, "");
            previewSourceKind = "pipewire";
            previewStatusText = "";
            return;
        }

        // 4. Spectacle / non-meeting full-screen recording genuinely captures the active screen
        if (rootItem && rootItem.screenRecording === true && !(rootItem.meetingScreenShareActive === true) && fallbackOut !== "") {
            resolvedUuid = "";
            resolvedOutput = fallbackOut;
            resolvedNodeId = 0;
            resolvedSerial = 0;
            resolvedWindowTitle = "";
            previewSourceKind = "output";
            previewStatusText = "";
            return;
        }

        // 5. Internal browser tab share / WebRTC window share without KWin PipeWire node:
        //    resolve the meeting/sharing app window rather than wrongly showing the user's current monitor!
        const ctxState = rootItem && rootItem.contextState;
        const mState = rootItem && rootItem.meetingState;
        const appWinMatch = _matchTaskWindow(
            "",
            (mState && mState.clientApp) || (ctxState && ctxState.windowMeetingApp) || "",
            Number((mState && mState.pid) || (ctxState && ctxState.windowMeetingPid) || 0),
            (rootItem && rootItem.meetingDetailText) || (ctxState && ctxState.windowMeetingTitle) || ""
        );
        if (appWinMatch && appWinMatch.uuid) {
            resolvedUuid = appWinMatch.uuid;
            resolvedOutput = "";
            resolvedNodeId = 0;
            resolvedSerial = 0;
            resolvedWindowTitle = appWinMatch.title;
            previewSourceKind = "window";
            previewStatusText = "";
            return;
        }

        // 6. Never silently lie by streaming the user's own active monitor when shared source is external/remote
        resolvedUuid = "";
        resolvedOutput = "";
        resolvedNodeId = 0;
        resolvedSerial = 0;
        resolvedWindowTitle = "";
        previewSourceKind = "unavailable";
        previewStatusText = "Paylaşılan pencere veya sekme akışı doğrudan alınamadı";
    }

    function ensureStreamItems() {
        if (miniVideoObj) {
            resolveSourceTarget();
            return;
        }
        try {
            if (!taskModelObj) {
                taskModelObj = Qt.createQmlObject(
                    'import org.kde.taskmanager as TM; TM.TasksModel { filterByScreen: false; filterByVirtualDesktop: false; filterByActivity: false }',
                    controller, "ScreenPreviewTasks"
                );
            }
            resolveSourceTarget();
            miniReqObj = Qt.createQmlObject(
                'import org.kde.taskmanager as TM; TM.ScreencastingRequest {}',
                controller, "ScreenPreviewMiniReq"
            );
            miniReqObj.uuid = Qt.binding(function() { return controller.open && controller.resolvedNodeId <= 0 ? controller.resolvedUuid : ""; });
            miniReqObj.outputName = Qt.binding(function() { return controller.open && controller.resolvedNodeId <= 0 && controller.resolvedUuid === "" ? controller.resolvedOutput : ""; });

            miniVideoObj = Qt.createQmlObject(
                'import QtQuick; import org.kde.pipewire as PW; PW.PipeWireSourceItem { anchors.fill: parent; allowDmaBuf: true }',
                miniWindow.miniSlot, "ScreenPreviewMiniVideo"
            );
            miniVideoObj.nodeId = Qt.binding(function() { return controller.open && controller.resolvedNodeId > 0 ? controller.resolvedNodeId : (controller.miniReqObj ? controller.miniReqObj.nodeId : 0); });
            miniVideoObj.objectSerial = Qt.binding(function() { return controller.open && controller.resolvedNodeId > 0 ? controller.resolvedSerial : (controller.miniReqObj ? controller.miniReqObj.objectSerial : 0); });
            streamReady = Qt.binding(function() { return !!(controller.miniVideoObj && controller.miniVideoObj.ready); });

            peekReqObj = Qt.createQmlObject(
                'import org.kde.taskmanager as TM; TM.ScreencastingRequest {}',
                controller, "ScreenPreviewPeekReq"
            );
            peekReqObj.uuid = Qt.binding(function() { return controller.fullPeek && controller.resolvedNodeId <= 0 ? controller.resolvedUuid : ""; });
            peekReqObj.outputName = Qt.binding(function() { return controller.fullPeek && controller.resolvedNodeId <= 0 && controller.resolvedUuid === "" ? controller.resolvedOutput : ""; });

            peekVideoObj = Qt.createQmlObject(
                'import QtQuick; import org.kde.pipewire as PW; PW.PipeWireSourceItem { anchors.fill: parent; allowDmaBuf: true }',
                fullPeekWindow.peekSlot, "ScreenPreviewPeekVideo"
            );
            peekVideoObj.nodeId = Qt.binding(function() { return controller.fullPeek && controller.resolvedNodeId > 0 ? controller.resolvedNodeId : (controller.peekReqObj ? controller.peekReqObj.nodeId : 0); });
            peekVideoObj.objectSerial = Qt.binding(function() { return controller.fullPeek && controller.resolvedNodeId > 0 ? controller.resolvedSerial : (controller.peekReqObj ? controller.peekReqObj.objectSerial : 0); });
        } catch (e) {
            streamReady = false;
        }
    }

    function teardownStreamItems() {
        if (peekVideoObj) { peekVideoObj.destroy(); peekVideoObj = null; }
        if (peekReqObj) { peekReqObj.destroy(); peekReqObj = null; }
        if (miniVideoObj) { miniVideoObj.destroy(); miniVideoObj = null; }
        if (miniReqObj) { miniReqObj.destroy(); miniReqObj = null; }
        streamReady = false;
    }

    // Actual-size Peek window stacked below miniWindow (Notification < CriticalNotification) & input-transparent so hover never drops.
    property var _fullPeekWindow: PlasmaCore.Dialog {
        id: fullPeekWindow
        objectName: "screenShareFullPeekWindow"
        property alias peekSlot: peekVideoSlot
        property real peekOpacity: controller.open && controller.fullPeek ? 1 : 0
        Behavior on peekOpacity { enabled: !controller.rootItem.reduceMotion; NumberAnimation { duration: 150; easing.type: Easing.OutCubic } }
        visible: peekOpacity > 0.01
        title: "Efon Screen Share Peek"
        backgroundHints: PlasmaCore.Dialog.NoBackground
        location: PlasmaCore.Types.Floating
        type: PlasmaCore.Dialog.Notification
        flags: Qt.Tool | Qt.FramelessWindowHint | Qt.WindowDoesNotAcceptFocus | Qt.WindowTransparentForInput
        hideOnWindowDeactivate: false
        Component.onCompleted: if (fullPeekWindow.outputOnly !== undefined) fullPeekWindow.outputOnly = true
        x: controller.screenBoundsRect.x
        y: controller.screenBoundsRect.y
        mainItem: Rectangle {
            id: fullPeekStage
            objectName: "screenShareFullPeekStage"
            width: Math.max(320, controller.screenBoundsRect.width)
            height: Math.max(240, controller.screenBoundsRect.height)
            color: "#c8000000"
            opacity: fullPeekWindow.peekOpacity
            readonly property real streamW: controller.peekVideoObj && controller.peekVideoObj.streamSize.width > 0
                ? controller.peekVideoObj.streamSize.width : width
            readonly property real streamH: controller.peekVideoObj && controller.peekVideoObj.streamSize.height > 0
                ? controller.peekVideoObj.streamSize.height : height
            readonly property real fitScale: Math.min(1, Math.min(width / Math.max(1, streamW), height / Math.max(1, streamH)))
            Item {
                anchors.centerIn: parent
                width: Math.round(fullPeekStage.streamW * fullPeekStage.fitScale)
                height: Math.round(fullPeekStage.streamH * fullPeekStage.fitScale)
                Rectangle {
                    anchors.fill: parent
                    color: Style.surfaceSolid
                    border.width: fullPeekStage.fitScale < 0.99 || fullPeekStage.streamW < fullPeekStage.width ? 1 : 0
                    border.color: Style.edgeHover
                }
                Item {
                    id: peekVideoSlot
                    anchors.fill: parent
                }
                Column {
                    visible: !(controller.peekVideoObj && controller.peekVideoObj.ready)
                    anchors.centerIn: parent
                    spacing: 10
                    IslandIcon {
                        anchors.horizontalCenter: parent.horizontalCenter
                        width: 44; height: 44
                        iconName: "screen-share"
                        tint: Style.gold
                    }
                    Text {
                        anchors.horizontalCenter: parent.horizontalCenter
                        text: "Paylaşılan Ekran · Gerçek Boyut (" + Math.round(fullPeekStage.streamW) + "×" + Math.round(fullPeekStage.streamH) + ")"
                        textFormat: Text.PlainText
                        color: Style.textPrimary
                        font.family: Style.fontText
                        font.pixelSize: Style.px(Style.sizeSubtitle, controller.rootItem.setting("fontScale", 115))
                        font.weight: Font.DemiBold
                    }
                }
            }
            Rectangle {
                anchors.horizontalCenter: parent.horizontalCenter
                anchors.bottom: parent.bottom
                anchors.bottomMargin: 24
                width: peekHudRow.implicitWidth + 24
                height: 30
                radius: height / 2
                color: Style.popover
                border.width: 1; border.color: Style.edgeHover
                Row {
                    id: peekHudRow
                    anchors.centerIn: parent
                    spacing: 8
                    IslandIcon {
                        anchors.verticalCenter: parent.verticalCenter
                        width: 14; height: 14
                        iconName: "screen-share"
                        tint: Style.danger
                    }
                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        text: controller.targetLabel + " · Gerçek Boyut Önizleme"
                        textFormat: Text.PlainText
                        color: Style.textPrimary
                        font.family: Style.fontText
                        font.pixelSize: Style.px(Style.sizeMicro, controller.rootItem.setting("fontScale", 115))
                        font.weight: Font.Medium
                    }
                }
            }
        }
    }

    // Small preview card docked under the pill; CriticalNotification keeps it above the Peek layer so hover never flickers.
    property var _miniWindow: PlasmaCore.Dialog {
        id: miniWindow
        objectName: "screenShareMiniWindow"
        property alias miniSlot: miniVideoSlot
        property real shown: controller.open ? 1 : 0
        Behavior on shown { enabled: !controller.rootItem.reduceMotion; NumberAnimation { duration: 150; easing.type: Easing.OutCubic } }
        visible: shown > 0.01
        title: "Efon Screen Share Mini"
        backgroundHints: PlasmaCore.Dialog.NoBackground
        location: PlasmaCore.Types.Floating
        type: PlasmaCore.Dialog.CriticalNotification
        flags: Qt.Tool | Qt.FramelessWindowHint | Qt.WindowDoesNotAcceptFocus
        hideOnWindowDeactivate: false
        x: Math.round(Math.max(controller.screenBoundsRect.x + 8,
            Math.min(controller.screenBoundsRect.x + controller.screenBoundsRect.width - width - 8,
                controller.anchorX - width / 2)))
        y: Math.round(controller.anchorY)
        mainItem: Item {
            width: 296
            height: miniCard.implicitHeight
            Rectangle {
                id: miniCard
                objectName: "screenShareMiniCard"
                width: 296
                implicitHeight: miniCol.implicitHeight + 18
                radius: Style.radiusCard
                color: Style.popover
                border.width: 1
                border.color: controller.fullPeek ? Style.gold : Style.edgeHover
                opacity: miniWindow.shown
                scale: 0.94 + 0.06 * miniWindow.shown
                ColumnLayout {
                    id: miniCol
                    anchors.fill: parent
                    anchors.margins: 9
                    spacing: 7
                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 6
                        IslandIcon {
                            Layout.preferredWidth: 13; Layout.preferredHeight: 13
                            iconName: "screen-share"
                            tint: Style.danger
                        }
                        Text {
                            Layout.fillWidth: true
                            text: "Ekran · " + controller.targetLabel
                            textFormat: Text.PlainText
                            color: Style.textPrimary
                            font.family: Style.fontText
                            font.pixelSize: Style.px(Style.sizeMicro, controller.rootItem.setting("fontScale", 115))
                            font.weight: Font.DemiBold
                            elide: Text.ElideRight
                            maximumLineCount: 1
                        }
                        QQC2.AbstractButton {
                            visible: controller.rootItem && controller.rootItem.screenStoppable === true
                            implicitHeight: 20; implicitWidth: stopLbl.implicitWidth + 14
                            onClicked: if (typeof controller.rootItem.stopRecording === "function") { controller.rootItem.stopRecording(); controller.close(); }
                            background: Rectangle { radius: height / 2; color: parent.hovered ? "#4de0524a" : "#2ee0524a" }
                            contentItem: Text {
                                id: stopLbl
                                horizontalAlignment: Text.AlignHCenter; verticalAlignment: Text.AlignVCenter
                                text: "Durdur"
                                color: Style.danger
                                font.family: Style.fontText
                                font.pixelSize: Style.px(9, controller.rootItem.setting("fontScale", 115))
                                font.weight: Font.DemiBold
                            }
                        }
                        QQC2.AbstractButton {
                            objectName: "screenShareMiniCloseBtn"
                            implicitWidth: 20; implicitHeight: 20
                            onClicked: controller.close()
                            background: Rectangle { radius: height / 2; color: parent.hovered ? Style.fillHover : Style.fill }
                            contentItem: Item { IslandIcon { anchors.centerIn: parent; width: 10; height: 10; iconName: "close"; tint: Style.textSecondary } }
                        }
                    }
                    Rectangle {
                        id: miniStage
                        objectName: "screenShareMiniStage"
                        Layout.fillWidth: true
                        Layout.preferredHeight: 156
                        radius: Style.radiusField
                        color: Style.surfaceSolid
                        border.width: 1
                        border.color: miniStageHover.hovered ? Style.gold : Style.edge
                        clip: true
                        Item {
                            id: miniVideoSlot
                            anchors.fill: parent
                        }
                        Column {
                            visible: !controller.streamReady
                            anchors.centerIn: parent
                            width: parent.width - 28
                            spacing: 6
                            IslandIcon {
                                anchors.horizontalCenter: parent.horizontalCenter
                                width: 26; height: 26
                                iconName: "screen-share"
                                tint: miniStageHover.hovered ? Style.gold : Style.textSecondary
                            }
                            Text {
                                width: parent.width
                                horizontalAlignment: Text.AlignHCenter
                                text: controller.previewStatusText !== "" ? controller.previewStatusText : controller.targetLabel
                                textFormat: Text.PlainText
                                wrapMode: Text.WordWrap
                                maximumLineCount: 2
                                elide: Text.ElideRight
                                color: Style.textSecondary
                                font.family: Style.fontText
                                font.pixelSize: Style.px(Style.sizeMicro, controller.rootItem.setting("fontScale", 115))
                                font.weight: Font.Medium
                            }
                        }
                        HoverHandler {
                            id: miniStageHover
                            onHoveredChanged: {
                                controller.miniStageHovered = hovered;
                                if (hovered) {
                                    fullPeekTimer.restart();
                                } else {
                                    fullPeekTimer.stop();
                                    controller.fullPeek = false;
                                }
                            }
                        }
                    }
                    Text {
                        Layout.fillWidth: true
                        horizontalAlignment: Text.AlignHCenter
                        text: controller.fullPeek ? "Gerçek boyut açık" : "Tam boyut için küçük ekranın üzerine gelin"
                        textFormat: Text.PlainText
                        color: controller.fullPeek ? Style.gold : Style.textTertiary
                        font.family: Style.fontText
                        font.pixelSize: Style.px(9, controller.rootItem.setting("fontScale", 115))
                        elide: Text.ElideRight
                        maximumLineCount: 1
                    }
                }
            }
        }
    }
}
