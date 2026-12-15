import QtQuick
import QtQuick.Layouts
import QtQuick.Controls as QQC2
import QtQuick.Effects
import "IslandStyle.js" as Style
import "MediaStatus.js" as MediaStatus
import "LowPowerSteps.js" as LowPower
import "ControlCenterCatalog.js" as CCCatalog
import "I18n.js" as I18n
import "native" as Native
Item {
    id: home
    objectName: "homeRoot"
    required property var rootItem
    implicitHeight: naturalHeight
    readonly property bool ccExpanded: !rootItem || rootItem.controlCenterExpanded === undefined ? true : (rootItem.controlCenterExpanded === true)
    property bool customizeMode: (rootItem && rootItem.controlCenterCustomize !== undefined) ? (rootItem.controlCenterCustomize === true) : false
    function _normalizeInlineGroup(g) {
        const s = String(g || "home");
        return CCCatalog.inlineGroupIds.indexOf(s) >= 0 ? s : "home";
    }
    property string activeGroup: _normalizeInlineGroup(rootItem && rootItem.controlCenterGroup)
    property string displayedGroup: activeGroup
    property bool displayedCustomize: customizeMode
    property int slideDir: 1
    property int _ccRev: 0
    property string _localGroupOrder: CCCatalog.defaultGroupOrderString
    property string _localHiddenGroups: ""
    property string _localHiddenTiles: ""
    property string _localTileUsage: "{}"
    property string _localWidgets: ""
    property string _localHeaderSlots: "wifi,bluetooth,battery,notifications"
    function _readCcSetting(key, localVal, fallback) {
        const _ = home._ccRev;
        if (rootItem && typeof rootItem.setting === "function") {
            const v = rootItem.setting(key, undefined);
            if (v !== undefined && v !== null) return String(v);
        }
        return localVal !== undefined && localVal !== null ? String(localVal) : String(fallback);
    }
    function _writeCcSetting(key, val) {
        const s = String(val);
        if (key === "ccGroupOrder") home._localGroupOrder = s;
        else if (key === "ccHiddenGroups") home._localHiddenGroups = s;
        else if (key === "ccHiddenTiles") home._localHiddenTiles = s;
        else if (key === "ccTileUsage") home._localTileUsage = s;
        else if (key === "ccWidgets") home._localWidgets = s;
        else if (key === "ccHeaderSlots") home._localHeaderSlots = s;
        if (rootItem && typeof rootItem.setSetting === "function") rootItem.setSetting(key, s);
        if (rootItem && rootItem.ccRevision !== undefined) rootItem.ccRevision += 1;
        home._ccRev += 1;
    }
    readonly property string ccGroupOrder: _readCcSetting("ccGroupOrder", home._localGroupOrder, CCCatalog.defaultGroupOrderString)
    readonly property string ccHiddenGroups: _readCcSetting("ccHiddenGroups", home._localHiddenGroups, "")
    readonly property string ccHiddenTiles: _readCcSetting("ccHiddenTiles", home._localHiddenTiles, "")
    readonly property string ccTileUsage: _readCcSetting("ccTileUsage", home._localTileUsage, "{}")
    readonly property string ccWidgets: _readCcSetting("ccWidgets", home._localWidgets, "")
    readonly property string ccHeaderSlots: _readCcSetting("ccHeaderSlots", home._localHeaderSlots, "wifi,bluetooth,battery,notifications")
    readonly property var parsedHeaderSlots: CCCatalog.parseHeaderSlots(ccHeaderSlots)
    readonly property var packedCustomWidgets: CCCatalog.reflowGrid(CCCatalog.parseWidgetLayout(ccWidgets), 4)
    function triggerQuickAction(id) { ccQuickPillsRow.triggerTile(id); }
    function recordQuickTileTap(id) {
        const nextJson = CCCatalog.recordTileUsage(home.ccTileUsage, id);
        home._writeCcSetting("ccTileUsage", nextJson);
    }
    readonly property var ccVisibleGroups: {
        const _lang = I18n.langCode(home.rootItem);
        void _lang;
        return CCCatalog.inlineGroups(home.ccGroupOrder, home.ccHiddenGroups, home.rootItem);
    }
    function tileVisible(id) {
        return CCCatalog.isTileVisible(home.ccHiddenTiles, id);
    }
    function _triggerPaneTransition() {
        if (home.displayedGroup === home.activeGroup && home.displayedCustomize === home.customizeMode) {
            if (paneOut.running) {
                paneOut.stop();
                paneStage.opacity = 1;
                paneSlide.x = 0;
            }
            return;
        }
        paneIn.stop();
        if (!home.visible || !home.ccExpanded || (rootItem && rootItem.reduceMotion === true)) {
            paneOut.stop();
            home.displayedGroup = home.activeGroup;
            home.displayedCustomize = home.customizeMode;
            paneStage.opacity = 1;
            paneSlide.x = 0;
            return;
        }
        if (paneOut.running) return;
        paneOut.restart();
    }
    function selectControlGroup(id) {
        const next = home._normalizeInlineGroup(id);
        if (next === home.activeGroup && !home.customizeMode) return;
        let oldIdx = 0;
        let newIdx = 0;
        for (let i = 0; i < ccVisibleGroups.length; i++) {
            if (ccVisibleGroups[i].id === home.activeGroup) oldIdx = i;
            if (ccVisibleGroups[i].id === next) newIdx = i;
        }
        home.slideDir = newIdx >= oldIdx ? 1 : -1;
        home.customizeMode = false;
        if (home.rootItem && home.rootItem.controlCenterCustomize !== undefined) home.rootItem.controlCenterCustomize = false;
        home.activeGroup = next;
        home.openMenu = "";
        if (home.rootItem && home.rootItem.controlCenterGroup !== undefined) home.rootItem.controlCenterGroup = next;
        home._triggerPaneTransition();
    }
    function navigatePagerEntry(groupId, tabId, stepDir) {
        const dir = stepDir || 1;
        home.slideDir = dir;
        home.openMenu = "";
        if (home.rootItem && typeof home.rootItem.selectSidebarEntry === "function") {
            if (home.rootItem.controlCenterStepDir !== undefined) home.rootItem.controlCenterStepDir = dir;
            home.rootItem.selectSidebarEntry(groupId, tabId);
            return;
        }
        if (home.rootItem && home.rootItem.controlCenterStepDir !== undefined) home.rootItem.controlCenterStepDir = dir;
        if (tabId >= 0 && home.rootItem) {
            home.customizeMode = false;
            if (home.rootItem.controlCenterCustomize !== undefined) home.rootItem.controlCenterCustomize = false;
            if (home.rootItem.controlCenterGroup !== undefined) home.rootItem.controlCenterGroup = String(groupId || "home");
            home.rootItem.activeTab = tabId;
        } else {
            home.selectControlGroup(groupId);
        }
    }
    function stepPager(stepDir) {
        if (home.rootItem && typeof home.rootItem.stepControlCenterGroup === "function") {
            home.rootItem.stepControlCenterGroup(stepDir);
            return;
        }
        const list = home.ccVisibleGroups;
        if (!list || !list.length) return;
        const curId = CCCatalog.activeGroupIdFor(home.rootItem ? home.rootItem.activeTab : -1, home.activeGroup);
        let idx = 0;
        for (let i = 0; i < list.length; i++) {
            if (list[i].id === curId) { idx = i; break; }
        }
        const dir = stepDir >= 0 ? 1 : -1;
        const next = list[(idx + dir + list.length) % list.length];
        home.navigatePagerEntry(next.id, Number(next.tab), dir);
    }
    function toggleCustomizeMode() {
        home.slideDir = home.customizeMode ? -1 : 1;
        home.customizeMode = !home.customizeMode;
        if (home.rootItem && home.rootItem.controlCenterCustomize !== undefined) home.rootItem.controlCenterCustomize = home.customizeMode;
        home._triggerPaneTransition();
    }
    Connections {
        target: home.rootItem
        ignoreUnknownSignals: true
        function onControlCenterGroupChanged() {
            if (home.rootItem && home.rootItem.activeTab !== undefined && Number(home.rootItem.activeTab) !== -1) return;
            const rawExt = String((home.rootItem && home.rootItem.controlCenterGroup) || "home");
            const ext = home._normalizeInlineGroup(rawExt);
            const extCust = !!(home.rootItem && home.rootItem.controlCenterCustomize === true);
            if (ext === home.activeGroup && home.customizeMode === extCust) return;
            if (home.rootItem && home.rootItem.controlCenterStepDir !== undefined) {
                home.slideDir = Number(home.rootItem.controlCenterStepDir) || 1;
            }
            home.customizeMode = extCust;
            home.activeGroup = ext;
            home._triggerPaneTransition();
        }
        function onControlCenterCustomizeChanged() {
            if (home.rootItem && home.rootItem.activeTab !== undefined && Number(home.rootItem.activeTab) !== -1) return;
            const extCust = !!(home.rootItem && home.rootItem.controlCenterCustomize === true);
            if (extCust === home.customizeMode) return;
            home.slideDir = extCust ? 1 : -1;
            home.customizeMode = extCust;
            home._triggerPaneTransition();
        }
    }
    onCcExpandedChanged: {
        home.openMenu = "";
        if (!ccExpanded) {
            paneOut.stop();
            paneIn.stop();
            home.customizeMode = false;
            home.activeGroup = "home";
            home.displayedGroup = "home";
            home.displayedCustomize = false;
            paneStage.opacity = 1;
            paneSlide.x = 0;
        }
    }
    onCcVisibleGroupsChanged: {
        if (!ccVisibleGroups || !ccVisibleGroups.length) return;
        const found = ccVisibleGroups.some(g => g.id === home.activeGroup);
        if (!found) selectControlGroup(ccVisibleGroups[0].id);
    }
    ParallelAnimation {
        id: paneOut
        NumberAnimation { target: paneStage; property: "opacity"; to: 0; duration: 65; easing.type: Easing.InCubic }
        NumberAnimation { target: paneSlide; property: "x"; to: -12 * home.slideDir; duration: 65; easing.type: Easing.InCubic }
        onFinished: {
            home.displayedGroup = home.activeGroup;
            home.displayedCustomize = home.customizeMode;
            if (home.visible && home.ccExpanded) {
                paneStage.opacity = 0;
                paneSlide.x = 14 * home.slideDir;
                Qt.callLater(function() {
                    if (home.visible && home.ccExpanded && !paneOut.running) paneIn.restart();
                });
            } else {
                paneStage.opacity = 1;
                paneSlide.x = 0;
            }
        }
    }
    ParallelAnimation {
        id: paneIn
        NumberAnimation { target: paneStage; property: "opacity"; from: 0; to: 1; duration: 175; easing.type: Easing.OutCubic }
        NumberAnimation { target: paneSlide; property: "x"; from: 14 * home.slideDir; to: 0; duration: 175; easing.type: Easing.OutCubic }
    }
    Timer {
        interval: 1000; repeat: true; running: rootItem.isPlaying && rootItem.islandVisible
        onTriggered: if(rootItem.currentPlayer)rootItem.currentPlayer.updatePosition()
    }
    // Radio state lives on the root (main.qml); the fixture used by verify.py has none, so read defensively.
    // Balanced 32 px header tiles (20 px icons, 7 px gaps) between 28 px (too small) and 35 px (too large).
    readonly property int tileGap: Math.max(4, Math.min(7, Math.floor((mainArea.width - headerLeft.implicitWidth - 16 - 132) / 3)))
    readonly property int tileSize: Math.max(28, Math.min(32, Math.floor((mainArea.width - headerLeft.implicitWidth - 16 - 3 * home.tileGap) / 4)))
    readonly property int tileIcon: Math.round(home.tileSize * 0.625)
    readonly property var radios: rootItem.radioState || ({})
    readonly property var radioQueue: rootItem.radioQueue || ({})
    readonly property var radioErrors: rootItem.radioErrors || ({})
    readonly property var radioNames: rootItem.radioNames || ({})
    readonly property bool wired: rootItem.wiredConnected === true
    readonly property var battery: rootItem.laptopBattery || ({ level: -1, status: "" })
    // Only a boolean is a known state; the helper sends null for a radio it could not read.
    function radioKnown(target) { return typeof home.radios[target] === "boolean"; }
    // Busy while the set command runs or while a click waits in the queue for the helper.
    function radioBusy(target) { return rootItem.radioPending === target || home.radioQueue[target] !== undefined; }
    function toggleRadio(target) {
        if (home.radioBusy(target)) return;
        // Unknown state: ask again, never send on/off.
        if (!home.radioKnown(target)) { if (rootItem.refreshRadios) rootItem.refreshRadios(true); }
        else if (rootItem.setRadio) rootItem.setRadio(target, !home.radios[target]);
    }
    component HeaderMeterLabel: Text { renderType: Text.NativeRendering;
        property string metric: ""
        property int pct: -1
        property int px: 10
        text: metric + " " + (pct >= 0 ? pct + "%" : "—")
        textFormat: Text.PlainText
        color: Style.textSecondary
        font.family: Style.fontNumbers
        font.pixelSize: px
        font.weight: Font.DemiBold
        font.features: ({ "tnum": 1 })
    }
    component BuzzNotesPanel: ColumnLayout {
        id: bpanel
        property bool inMeeting: true
        readonly property bool recOn: rootItem.buzzActive === true
        readonly property bool recStopping: rootItem.buzzStopping === true
        readonly property int lineCount: Number(rootItem.buzzLineCount || 0)
        readonly property string transcript: String(rootItem.buzzTranscript || "")
        readonly property string savedPath: String(rootItem.buzzLastSavedPath || "")
        readonly property string savedFileName: savedPath ? savedPath.split("/").pop() : ""
        property bool copiedRecently: false
        spacing: 6
        Timer { id: buzzCopyTimer; interval: 1800; onTriggered: bpanel.copiedRecently = false }
        TextEdit { id: clipCopyHelper; visible: false }
        RowLayout {
            Layout.fillWidth: true
            spacing: 6
            Rectangle {
                Layout.alignment: Qt.AlignVCenter
                width: 7; height: 7; radius: 3.5
                color: bpanel.recOn ? Style.danger : (bpanel.savedPath ? "#30d158" : Style.textTertiary)
                SequentialAnimation on opacity {
                    running: bpanel.recOn && rootItem.reduceMotion !== true
                    loops: Animation.Infinite
                    NumberAnimation { to: 0.3; duration: 750; easing.type: Easing.InOutSine }
                    NumberAnimation { to: 1.0; duration: 750; easing.type: Easing.InOutSine }
                }
            }
            ColumnLayout {
                Layout.fillWidth: true
                spacing: 0
                Text { renderType: Text.NativeRendering;
                    Layout.fillWidth: true
                    text: bpanel.recStopping ? "Saving Buzz notes…"
                        : bpanel.recOn ? ("Buzz listening" + (bpanel.lineCount > 0 ? " · " + bpanel.lineCount + " lines" : ""))
                        : bpanel.savedFileName ? ("Saved · " + bpanel.savedFileName)
                        : "Buzz live speech-to-text"
                    textFormat: Text.PlainText
                    color: Style.textPrimary
                    font.family: Style.fontText
                    font.pixelSize: Style.px(Style.sizeMicro, rootItem.setting("fontScale", 115))
                    font.weight: Font.Medium
                    elide: Text.ElideRight
                    maximumLineCount: 1
                }
            }
            QQC2.AbstractButton {
                objectName: "buzzCopyBtn"
                visible: bpanel.transcript !== ""
                Layout.alignment: Qt.AlignVCenter
                implicitHeight: 24; implicitWidth: copyLbl.implicitWidth + 16
                padding: 0; hoverEnabled: true
                Accessible.name: "Copy meeting transcript"
                onClicked: {
                    clipCopyHelper.text = bpanel.transcript;
                    clipCopyHelper.selectAll();
                    clipCopyHelper.copy();
                    bpanel.copiedRecently = true;
                    buzzCopyTimer.restart();
                }
                background: Rectangle {
                    radius: Style.capsule(height)
                    color: parent.down ? Style.fillPress : parent.hovered ? Style.fillHover : Style.fill
                }
                contentItem: Item {
                    Text { renderType: Text.NativeRendering;
                        id: copyLbl
                        anchors.centerIn: parent
                        text: bpanel.copiedRecently ? I18n.t(rootItem, "clip.copied") : I18n.t(rootItem, "common.copy")
                        textFormat: Text.PlainText
                        color: bpanel.copiedRecently ? Style.gold : Style.textBody
                        font.family: Style.fontText
                        font.pixelSize: Style.px(Style.sizeMicro, rootItem.setting("fontScale", 115))
                        font.weight: Font.Medium
                    }
                }
            }
            QQC2.AbstractButton {
                objectName: "buzzOpenFolderBtn"
                visible: bpanel.savedPath !== "" || bpanel.recOn
                Layout.alignment: Qt.AlignVCenter
                implicitHeight: 24; implicitWidth: folderLbl.implicitWidth + 16
                padding: 0; hoverEnabled: true
                Accessible.name: "Open notes folder"
                onClicked: if (typeof rootItem.openBuzzNotesFolder === "function") rootItem.openBuzzNotesFolder()
                background: Rectangle {
                    radius: Style.capsule(height)
                    color: parent.down ? Style.fillPress : parent.hovered ? Style.fillHover : Style.fill
                }
                contentItem: Item {
                    Text { renderType: Text.NativeRendering;
                        id: folderLbl
                        anchors.centerIn: parent
                        text: "Folder"
                        textFormat: Text.PlainText
                        color: Style.textBody
                        font.family: Style.fontText
                        font.pixelSize: Style.px(Style.sizeMicro, rootItem.setting("fontScale", 115))
                        font.weight: Font.Medium
                    }
                }
            }
            QQC2.AbstractButton {
                id: meetBuzzBtn
                objectName: "meetingBuzzToggleBtn"
                visible: bpanel.inMeeting
                Layout.alignment: Qt.AlignVCenter
                implicitHeight: 24; implicitWidth: toggleLbl.implicitWidth + 18
                padding: 0; hoverEnabled: true
                enabled: !bpanel.recStopping
                Accessible.name: bpanel.recOn ? "Buzz konuşma notlarını durdur" : "Buzz ile konuşma notu al"
                onClicked: {
                    if (bpanel.recOn) {
                        if (typeof rootItem.stopBuzzMeetingNotes === "function") rootItem.stopBuzzMeetingNotes();
                    } else {
                        if (typeof rootItem.startBuzzMeetingNotes === "function") rootItem.startBuzzMeetingNotes();
                    }
                }
                background: Rectangle {
                    radius: Style.capsule(height)
                    color: meetBuzzBtn.down ? Style.fillPress
                        : meetBuzzBtn.hovered ? (bpanel.recOn ? Style.goldFillHover : Style.fillHover)
                        : (bpanel.recOn ? Style.goldFill : Style.fill)
                }
                contentItem: Item {
                    Text { renderType: Text.NativeRendering;
                        id: toggleLbl
                        anchors.centerIn: parent
                        text: bpanel.recStopping ? I18n.t(rootItem, "buzz.stopping") : (bpanel.recOn ? I18n.t(rootItem, "buzz.stop") : I18n.t(rootItem, "buzz.start"))
                        textFormat: Text.PlainText
                        color: bpanel.recOn ? Style.gold : Style.textPrimary
                        font.family: Style.fontText
                        font.pixelSize: Style.px(Style.sizeMicro, rootItem.setting("fontScale", 115))
                        font.weight: Font.Medium
                    }
                }
            }
            QQC2.AbstractButton {
                objectName: "buzzDismissBtn"
                visible: !bpanel.inMeeting
                Layout.alignment: Qt.AlignVCenter
                implicitWidth: 22; implicitHeight: 22
                padding: 0; hoverEnabled: true
                Accessible.name: "Özeti gizle"
                onClicked: if (typeof rootItem.dismissBuzzSummary === "function") rootItem.dismissBuzzSummary()
                background: Rectangle {
                    radius: 11
                    color: parent.down ? Style.fillPress : parent.hovered ? Style.fillHover : Style.fill
                }
                contentItem: Item {
                    IslandIcon {
                        anchors.centerIn: parent
                        width: 11; height: 11
                        iconName: "close"
                        tint: Style.textSecondary
                    }
                }
            }
        }
        Rectangle {
            objectName: "buzzLiveStreamBox"
            visible: bpanel.recOn || bpanel.recStopping || bpanel.transcript !== ""
            Layout.fillWidth: true
            Layout.preferredHeight: visible ? Math.min(96, Math.max(44, liveBodyText.implicitHeight + 16)) : 0
            radius: 10
            color: Style.fill
            border.width: 0
            border.color: "transparent"
            clip: true
            Flickable {
                id: liveFlick
                objectName: "buzzLiveStreamFlick"
                anchors.fill: parent
                anchors.margins: 8
                clip: true
                contentWidth: width
                contentHeight: liveBodyText.implicitHeight
                boundsBehavior: Flickable.StopAtBounds
                flickableDirection: Flickable.VerticalFlick
                property bool stick: true
                property bool userScrolledUp: false
                property bool _programmaticScroll: false
                property bool _recentWheel: false
                property int autoReturnDelayMs: 4000
                function maxScrollY() { return Math.max(0, contentHeight - height); }
                function toEnd() {
                    if (!stick || userScrolledUp || height <= 0) return;
                    returnAnim.stop();
                    _programmaticScroll = true;
                    contentY = maxScrollY();
                    _programmaticScroll = false;
                }
                function smoothToEnd() {
                    if (height <= 0) return;
                    const targetY = maxScrollY();
                    if (Math.abs(contentY - targetY) <= 1) {
                        toEnd();
                        return;
                    }
                    returnAnim.to = targetY;
                    returnAnim.restart();
                }
                function noteUserScroll(upwardHint) {
                    returnAnim.stop();
                    const atBottom = contentY >= maxScrollY() - 4;
                    if (upwardHint || !atBottom) {
                        userScrolledUp = true;
                        stick = false;
                        idleReturnTimer.restart();
                    } else {
                        userScrolledUp = false;
                        stick = true;
                        idleReturnTimer.stop();
                    }
                }
                NumberAnimation {
                    id: returnAnim
                    target: liveFlick
                    property: "contentY"
                    duration: 240
                    easing.type: Easing.OutCubic
                }
                Timer {
                    id: wheelClearTimer
                    interval: 220
                    repeat: false
                    onTriggered: liveFlick._recentWheel = false
                }
                Timer {
                    id: idleReturnTimer
                    interval: liveFlick.autoReturnDelayMs
                    repeat: false
                    onTriggered: {
                        if (!liveFlick.visible || !bpanel.visible) return;
                        if (liveFlick.dragging || liveFlick.flicking) {
                            idleReturnTimer.restart();
                            return;
                        }
                        liveFlick.userScrolledUp = false;
                        liveFlick.stick = true;
                        liveFlick.smoothToEnd();
                    }
                }
                WheelHandler {
                    acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
                    blocking: false
                    onWheel: event => {
                        liveFlick._recentWheel = true;
                        wheelClearTimer.restart();
                        const upward = event.angleDelta.y > 0 || event.pixelDelta.y > 0;
                        if (upward) liveFlick.noteUserScroll(true);
                        Qt.callLater(() => liveFlick.noteUserScroll(false));
                    }
                }
                onContentHeightChanged: {
                    if (stick && !userScrolledUp) Qt.callLater(toEnd);
                }
                onHeightChanged: {
                    if (stick && !userScrolledUp) Qt.callLater(toEnd);
                }
                onVisibleChanged: {
                    if (visible) {
                        userScrolledUp = false;
                        stick = true;
                        idleReturnTimer.stop();
                        Qt.callLater(toEnd);
                    }
                }
                onMovementStarted: noteUserScroll(false)
                onContentYChanged: {
                    if (_programmaticScroll || returnAnim.running || height < 24) return;
                    if (dragging || flicking || _recentWheel) {
                        noteUserScroll(false);
                    }
                }
                Connections {
                    target: rootItem
                    ignoreUnknownSignals: true
                    function onIslandVisibleChanged() {
                        if (rootItem && rootItem.islandVisible) {
                            liveFlick.userScrolledUp = false;
                            liveFlick.stick = true;
                            idleReturnTimer.stop();
                            Qt.callLater(liveFlick.toEnd);
                        }
                    }
                }
                Text { renderType: Text.NativeRendering;
                    id: liveBodyText
                    objectName: "buzzLiveStreamText"
                    width: liveFlick.width
                    text: bpanel.transcript !== "" ? bpanel.transcript
                        : (rootItem.buzzState && rootItem.buzzState.warning ? String(rootItem.buzzState.warning)
                        : I18n.t(rootItem, "buzz.listening"))
                    textFormat: Text.PlainText
                    wrapMode: Text.Wrap
                    color: bpanel.transcript !== "" ? Style.textPrimary
                        : (rootItem.buzzState && rootItem.buzzState.warning ? Style.gold : Style.textTertiary)
                    font.family: Style.fontText
                    font.pixelSize: Style.px(Style.sizeMicro, rootItem.setting("fontScale", 115))
                    lineHeight: 1.25
                }
            }
        }
    }
    component RecActionBtn: QQC2.AbstractButton {
        id: rb
        property real textScale: 115
        property string iconName: ""
        property string labelText: ""
        property color labelColor: Style.textPrimary
        property color iconColor: Style.textBody
        property color idleBg: Style.fill
        property color hoverBg: Style.fillHover
        property color downBg: Style.fillPress
        Layout.alignment: Qt.AlignVCenter
        implicitHeight: 24
        implicitWidth: Math.ceil(rbRow.implicitWidth / 2) * 2 + 16
        padding: 0
        hoverEnabled: true
        background: Rectangle {
            radius: Style.capsule(height)
            color: rb.down ? rb.downBg : rb.hovered ? rb.hoverBg : rb.idleBg
            border.width: rb.visualFocus ? Style.focusWidth : 0
            border.color: Style.gold
            opacity: rb.enabled ? 1 : 0.55
        }
        contentItem: Item {
            implicitWidth: rbRow.implicitWidth
            implicitHeight: rbRow.implicitHeight
            Row {
                id: rbRow
                anchors.centerIn: parent
                anchors.alignWhenCentered: false
                spacing: 4
                IslandIcon {
                    visible: rb.iconName !== ""
                    anchors.verticalCenter: parent.verticalCenter
                    width: 10; height: 10
                    iconName: rb.iconName
                    tint: rb.iconColor
                }
                Text { renderType: Text.NativeRendering;
                    anchors.verticalCenter: parent.verticalCenter
                    text: rb.labelText
                    textFormat: Text.PlainText
                    color: rb.labelColor
                    font.family: Style.fontText
                    font.pixelSize: Style.px(Style.sizeMicro, rb.textScale)
                    font.weight: Font.Medium
                }
            }
        }
    }
    component ScreenRecordPanel: ColumnLayout {
        id: srp
        property bool inMeeting: true
        property bool standalone: false
        readonly property real uiScale: rootItem.setting("fontScale", 115)
        readonly property bool recOn: rootItem.meetingRecordingActive === true
        readonly property bool recPaused: rootItem.meetingRecordingPaused === true
        readonly property bool recStopping: rootItem.meetingRecordingStopping === true
        readonly property bool recDeleting: rootItem.meetingRecordingDiscarding === true
        readonly property bool extRecOn: !recOn && !recStopping && !recDeleting && rootItem.screenRecording === true
        readonly property bool extStoppable: extRecOn && rootItem.screenStoppable === true
        readonly property string elapsed: (rootItem.formatDurationSec && Number(rootItem.meetingRecordingElapsedSec || 0) >= 0) ? rootItem.formatDurationSec(Number(rootItem.meetingRecordingElapsedSec || 0)) : "00:00"
        readonly property string targetTitle: String(rootItem.meetingRecordingTarget || "")
        readonly property string savedPath: String(rootItem.meetingRecordingSavedPath || "")
        readonly property string savedName: savedPath ? savedPath.split("/").pop() : ""
        readonly property string extApps: rootItem.screenRecordingAppsText !== undefined ? String(rootItem.screenRecordingAppsText || "") : ""
        spacing: 2
        RowLayout {
            Layout.fillWidth: true
            spacing: 5
            Rectangle {
                Layout.alignment: Qt.AlignVCenter
                width: 7; height: 7; radius: 3.5
                color: (srp.recPaused || srp.recStopping || srp.recDeleting) ? Style.gold
                    : (srp.recOn || srp.extRecOn) ? Style.danger
                    : (srp.savedPath !== "" ? "#30d158" : Style.textTertiary)
                SequentialAnimation on opacity {
                    running: ((srp.recOn && !srp.recPaused) || srp.extRecOn) && rootItem.reduceMotion !== true
                    loops: Animation.Infinite
                    NumberAnimation { to: 0.3; duration: 750; easing.type: Easing.InOutSine }
                    NumberAnimation { to: 1.0; duration: 750; easing.type: Easing.InOutSine }
                }
            }
            ColumnLayout {
                Layout.fillWidth: true
                spacing: 0
                Text { renderType: Text.NativeRendering;
                    objectName: srp.standalone ? "standaloneScreenRecordStatus" : "meetingScreenRecordStatus"
                    Layout.fillWidth: true
                    text: srp.recDeleting ? "Deleting recording…"
                        : srp.recStopping ? "Saving recording…"
                        : srp.recPaused ? ("Paused · " + srp.elapsed)
                        : srp.recOn ? ("Recording · " + srp.elapsed)
                        : srp.extRecOn ? "Recording active"
                        : (srp.savedName !== "" ? ("Saved · " + srp.savedName) : "Screen & window recorder")
                    textFormat: Text.PlainText
                    color: Style.textPrimary
                    font.family: Style.fontText
                    font.pixelSize: Style.px(Style.sizeMicro, srp.uiScale)
                    font.weight: Font.Medium
                    elide: Text.ElideRight
                    maximumLineCount: 1
                }
                Text { renderType: Text.NativeRendering;
                    visible: srp.recOn || srp.extRecOn
                    Layout.fillWidth: true
                    text: srp.recOn
                        ? ((srp.targetTitle !== "" ? srp.targetTitle : "Meeting window") + " · Videos/Meeting Recordings")
                        : (srp.extApps !== "" ? (srp.extApps + (srp.extStoppable ? " · Spectacle" : "")) : "Recording screen or window")
                    textFormat: Text.PlainText
                    color: Style.textSecondary
                    font.family: Style.fontText
                    font.pixelSize: Style.px(10, srp.uiScale)
                    elide: Text.ElideRight
                    maximumLineCount: 1
                }
            }
            RecActionBtn {
                objectName: srp.standalone ? "standaloneRecordPauseBtn" : "homeMeetingRecordPauseBtn"
                textScale: srp.uiScale
                visible: srp.recOn && !srp.recStopping && !srp.recDeleting && typeof rootItem.togglePauseMeetingWindowRecording === "function"
                iconName: srp.recPaused ? "play" : "pause"
                iconColor: srp.recPaused ? Style.gold : Style.textBody
                labelText: srp.recPaused ? I18n.t(rootItem, "rg.resume") : I18n.t(rootItem, "media.pause")
                labelColor: srp.recPaused ? Style.gold : Style.textPrimary
                idleBg: srp.recPaused ? Style.goldFill : Style.fill
                hoverBg: srp.recPaused ? Style.goldFillHover : Style.fillHover
                Accessible.name: srp.recPaused ? "Resume recording" : "Pause recording"
                onClicked: if (typeof rootItem.togglePauseMeetingWindowRecording === "function") rootItem.togglePauseMeetingWindowRecording()
            }
            RecActionBtn {
                objectName: srp.standalone ? "standaloneRecordDeleteBtn" : "homeMeetingRecordDeleteBtn"
                textScale: srp.uiScale
                visible: (srp.recOn || srp.savedPath !== "") && !srp.recStopping && !srp.recDeleting && typeof rootItem.deleteMeetingWindowRecording === "function"
                iconName: "trash"
                iconColor: Style.textBody
                labelText: I18n.t(rootItem, "common.delete")
                labelColor: Style.textBody
                idleBg: Style.fill
                hoverBg: "#36e0524a"
                downBg: "#52e0524a"
                Accessible.name: srp.recOn ? "Discard current recording" : "Delete saved recording"
                onClicked: if (typeof rootItem.deleteMeetingWindowRecording === "function") rootItem.deleteMeetingWindowRecording()
            }
            RecActionBtn {
                objectName: srp.standalone ? "standaloneRecordDirBtn" : "homeMeetingRecordDirBtn"
                textScale: srp.uiScale
                visible: srp.extRecOn || (srp.savedPath !== "" && !srp.recOn && !srp.recStopping && !srp.recDeleting)
                labelText: I18n.t(rootItem, "game.recordings")
                labelColor: srp.extRecOn ? Style.textBody : "#30d158"
                Accessible.name: srp.extRecOn ? "Open screen recordings folder" : "Open meeting recording folder"
                onClicked: if (typeof rootItem.openMeetingRecordingsFolder === "function") rootItem.openMeetingRecordingsFolder(srp.extStoppable ? "__spectacle__" : "")
            }
            RecActionBtn {
                objectName: srp.standalone ? "standaloneRecordFinishBtn" : "homeMeetingRecordBtn"
                textScale: srp.uiScale
                visible: !srp.extRecOn && (srp.inMeeting || srp.recOn || srp.recStopping)
                enabled: !srp.recStopping && !srp.recDeleting && typeof rootItem.toggleMeetingWindowRecording === "function"
                iconName: "record"
                iconColor: srp.recOn ? Style.danger : Style.textBody
                labelText: srp.recStopping ? I18n.t(rootItem, "game.saving") : (srp.recOn ? I18n.t(rootItem, "common.stop") : I18n.t(rootItem, "home.record"))
                labelColor: srp.recOn ? Style.danger : Style.textPrimary
                idleBg: srp.recOn ? "#2ee0524a" : Style.fill
                hoverBg: srp.recOn ? "#44e0524a" : Style.fillHover
                downBg: srp.recOn ? "#5ce0524a" : Style.fillPress
                Accessible.name: srp.recOn ? I18n.t(rootItem, "cc.rec.finish") : I18n.t(rootItem, "cc.rec.window")
                onClicked: if (typeof rootItem.toggleMeetingWindowRecording === "function") rootItem.toggleMeetingWindowRecording()
            }
            RecActionBtn {
                objectName: "homeExternalScreenStopBtn"
                textScale: srp.uiScale
                visible: srp.extStoppable
                enabled: typeof rootItem.stopRecording === "function"
                iconName: "record"
                iconColor: Style.danger
                labelText: I18n.t(rootItem, "common.stop")
                labelColor: Style.danger
                idleBg: "#2ee0524a"
                hoverBg: "#44e0524a"
                downBg: "#5ce0524a"
                Accessible.name: I18n.t(rootItem, "cc.rec.finish")
                onClicked: if (typeof rootItem.stopRecording === "function") rootItem.stopRecording()
            }
        }
    }
    Component.onCompleted: {
        if (rootItem.refreshRadios) rootItem.refreshRadios();
        home.readMenu("power"); home.refreshPowerState();
        if (!home.netTools.busy && !(home.netTools.data && home.netTools.data.networks)) home.readMenu("wifi");
        if (!home.btTools.busy && !(home.btTools.data && home.btTools.data.devices)) home.readMenu("bluetooth");
    }
    // This page stays alive while the island is hidden, so read as soon as it shows again:
    // waiting for the next poll left the tiles showing a state changed elsewhere in the meantime.
    Connections {
        target: home.rootItem
        function onIslandVisibleChanged() {
            if (home.rootItem.islandVisible && home.rootItem.refreshRadios) home.rootItem.refreshRadios();
            if (home.rootItem.islandVisible) {
                home.readMenu("power"); home.refreshPowerState();
                const curTop = CCCatalog.topQuickActionIds(home.ccHiddenTiles, home.ccTileUsage, 5);
                if ((curTop.indexOf("night_light") >= 0 || curTop.indexOf("dark_mode") >= 0) && !displayModeTools.busy) {
                    displayModeTools.refresh("display_modes");
                }
            }
            if (!home.rootItem.islandVisible) home.openMenu = "";
        }
    }
    Timer {
        interval: 4000; repeat: true
        running: rootItem.islandVisible && rootItem.activeTab === -1 && !!rootItem.refreshRadios
        onTriggered: rootItem.refreshRadios()
    }
    // Hover menus. A tile opens its menu after a short delay; the menu stays while the pointer is on the tile
    // or on the menu.
    property string openMenu: ""
    property string hoveredTile: ""
    readonly property bool menuHovered: quickMenu.hovered
    // The page keeps its own height while a menu is open. If the menu needs more room than the page has
    // below the header, the panel grows by that much (up to a limit; a longer list scrolls) and shrinks back.
    property real pageHeight: height
    onHeightChanged: if (!openMenu && menuExtra === 0) pageHeight = height
    readonly property real menuExtra: openMenu ? Math.max(0, Math.min(230, quickMenu.desiredHeight - (pageHeight - quickMenu.y + 8))) : 0
    onMenuExtraChanged: rootItem.homeMenuExtra = menuExtra
    Component.onDestruction: rootItem.homeMenuExtra = 0
    readonly property url helper: Qt.resolvedUrl("../code/linux_tools.py")
    Native.LinuxTools { id: fallbackNetTools; helper: home.helper }
    readonly property var netTools: (rootItem && rootItem.netTools) ? rootItem.netTools : fallbackNetTools
    Native.LinuxTools { id: fallbackBtTools; helper: home.helper }
    readonly property var btTools: (rootItem && rootItem.btTools) ? rootItem.btTools : fallbackBtTools
    Native.LinuxTools { id: powerTools; helper: home.helper }
    // Charger, charge limit, platform profile and fan RPM (sysfs only, no subprocess), every few seconds
    // while home is shown. Its own instance: a poll must never block a click or the menu read.
    Native.LinuxTools { id: stateTools; helper: home.helper }
    // Profile changes through the helper (powerprofilesctl set). Own instance so a running read never drops a click.
    Native.LinuxTools { id: profileTools; helper: home.helper }
    Native.LinuxTools { id: lowPowerTools; helper: home.helper }
    Native.LinuxTools { id: speedTools; helper: home.helper }
    Native.LinuxTools { id: captureTools; helper: home.helper }
    Native.LinuxTools { id: displayModeTools; helper: home.helper }
    property var speedMap: ({})
    function mergeSpeedMap(speeds) {
        if (!speeds || typeof speeds !== "object") return;
        const next = Object.assign({}, speedMap);
        let changed = false;
        for (const k in speeds) {
            if (speeds[k] && typeof speeds[k] === "object") {
                next[k] = speeds[k];
                changed = true;
            }
        }
        if (changed) speedMap = next;
    }
    Connections {
        target: netTools
        function onChanged() {
            if (!netTools.busy && !netTools.error && netTools.data && netTools.data.speeds) {
                home.mergeSpeedMap(netTools.data.speeds);
            }
            if (!netTools.busy && !netTools.error && home.openMenu === "wifi") {
                home.maybeAutoSpeedtest();
            }
        }
    }
    Connections {
        target: speedTools
        function onChanged() {
            if (speedTools.busy) return;
            if (!speedTools.error && speedTools.data && speedTools.data.speeds) {
                home.mergeSpeedMap(speedTools.data.speeds);
            }
            if (home.openMenu === "wifi" && !netTools.busy) netTools.refresh("netmenu");
        }
    }
    function runSpeedtest() {
        if (speedTools.busy) return;
        speedTools.act("speedtest", "run", "");
    }
    function maybeAutoSpeedtest() {
        if (speedTools.busy) return;
        if (home.radios.wifi !== true && !home.wired) return;
        const activeNet = (netTools.data && netTools.data.networks) ? netTools.data.networks.find(n => n.active) : null;
        const wiredInfo = (netTools.data && netTools.data.wired) ? netTools.data.wired : null;
        const key = activeNet ? String(activeNet.ssid || "") : (wiredInfo && wiredInfo.connected ? (wiredInfo.name ? ("wired:" + wiredInfo.name) : "__wired__") : "");
        if (!key) return;
        const cached = (speedMap && speedMap[key]) || (activeNet && activeNet.speed) || (wiredInfo && wiredInfo.speed) || null;
        const ageSec = cached && cached.timestamp ? ((Date.now() / 1000) - Number(cached.timestamp)) : 999999;
        if (!cached || ageSec > 180) {
            home.runSpeedtest();
        }
    }
    function refreshPowerState() { if (!stateTools.busy) stateTools.refresh("powerstate"); }
    Timer {
        interval: 4000; repeat: true
        running: rootItem.islandVisible && rootItem.activeTab === -1
        onTriggered: home.refreshPowerState()
    }
    readonly property var powerState: stateTools.data && stateTools.data.state ? stateTools.data
        : powerTools.data && powerTools.data.state ? powerTools.data : ({})
    // "charging", "plugged" (charger in, not charging: e.g. held at the charge limit), "battery" or "".
    // Before the first read, fall back to the 60 s battery poll of PeripheralMonitor.
    readonly property string charge: home.powerState.state ? String(home.powerState.state.charge || "")
        : home.battery.status === "Charging" ? "charging" : ""
    readonly property int batteryLevel: home.powerState.state && home.powerState.state.level >= 0 ? home.powerState.state.level : home.battery.level
    readonly property var fans: home.powerState.fans || []
    readonly property string platformProfile: String(home.powerState.platformProfile || "")
    readonly property bool fansSpinning: home.fans.some(fan => fan.rpm > 0)
    readonly property int cpuUsage: (home.powerState.cpuPercent !== undefined && home.powerState.cpuPercent >= 0) ? Number(home.powerState.cpuPercent) : -1
    readonly property int ramUsage: (home.powerState.ramPercent !== undefined && home.powerState.ramPercent >= 0) ? Number(home.powerState.ramPercent) : -1
    readonly property int gpuUsage: (home.powerState.gpuPercent !== undefined && home.powerState.gpuPercent >= 0) ? Number(home.powerState.gpuPercent) : -1
    readonly property int vramUsedMb: (home.powerState.vramUsedMb !== undefined && home.powerState.vramUsedMb >= 0) ? Number(home.powerState.vramUsedMb) : -1
    readonly property int vramTotalMb: (home.powerState.vramTotalMb !== undefined && home.powerState.vramTotalMb > 0) ? Number(home.powerState.vramTotalMb) : -1
    readonly property int vramUsage: (home.vramUsedMb >= 0 && home.vramTotalMb > 0)
        ? Math.max(0, Math.min(100, Math.round((home.vramUsedMb / home.vramTotalMb) * 100)))
        : -1
    function formatTime(us) {
        if (rootItem.formatMediaTime) return rootItem.formatMediaTime(us);
        const totalSec = Math.max(0, Math.floor((Number(us) || 0) / 1000000));
        const hrs = Math.floor(totalSec / 3600);
        const mins = Math.floor((totalSec % 3600) / 60);
        const secs = totalSec % 60;
        const secStr = (secs < 10 ? "0" : "") + secs;
        if (hrs > 0) return hrs + ":" + (mins < 10 ? "0" : "") + mins + ":" + secStr;
        return mins + ":" + secStr;
    }

    // Power profile. Plasma's PowerProfilesControl (PowerDevil -> power-profiles-daemon) when it is there,
    // otherwise the helper. The tile, the menu slider and the closed pill all read activeProfile.
    readonly property var profileControl: rootItem.powerControls ? rootItem.powerControls.profiles : null
    readonly property bool plasmaPower: !!home.profileControl && home.profileControl.isPowerProfileDaemonInstalled === true
        && !!home.profileControl.profiles && home.profileControl.profiles.length > 0
    // Last profile the helper read (powermenu reply, or the read that follows a helper set).
    property string helperProfile: ""
    onHelperProfileChanged: if (home.rootItem.helperPowerProfile !== undefined) home.rootItem.helperPowerProfile = helperProfile
    readonly property var profileList: (home.plasmaPower ? ["power-saver", "balanced", "performance"].filter(name => home.profileControl.profiles.indexOf(name) >= 0)
        : (powerTools.data.profiles || []))
    readonly property string activeProfile: home.plasmaPower ? String(home.profileControl.activeProfile || "") : home.helperProfile
    readonly property bool saver: home.activeProfile === "power-saver"
    // Requested and not confirmed yet ("" when idle): the tile dims, a second click is ignored.
    property string profileTarget: ""
    property string queuedProfile: ""
    property string profileError: ""
    property bool _localLowPowerActive: false
    property bool _localLowPowerBundle: true
    property int _localLowPowerScreenPercent: 30
    property string _localLowPowerSteps: "{}"
    property string _localLowPowerSnapshot: ""
    readonly property bool lowPowerBundleEnabled: (rootItem.lowPowerBundleEnabled !== undefined)
        ? (rootItem.lowPowerBundleEnabled === true)
        : (typeof rootItem.setSetting === "function" ? rootItem.setting("lowPowerBundleEnabled", true) : home._localLowPowerBundle)
    readonly property bool lowPowerActive: (rootItem.lowPowerActive !== undefined) ? (rootItem.lowPowerActive === true) : home._localLowPowerActive
    readonly property string lowPowerStepsJson: (rootItem.lowPowerStepsJson !== undefined)
        ? String(rootItem.lowPowerStepsJson || "{}")
        : String(rootItem.setting("lowPowerSteps", home._localLowPowerSteps) || home._localLowPowerSteps || "{}")
    readonly property int lowPowerScreenPercent: Math.max(10, Math.min(80, Number((rootItem.lowPowerScreenPercent !== undefined)
        ? rootItem.lowPowerScreenPercent
        : (typeof rootItem.setSetting === "function" ? rootItem.setting("lowPowerScreenPercent", 30) : home._localLowPowerScreenPercent))))
    readonly property int lowPowerEnabledCount: LowPower.enabledCount(home.lowPowerStepsJson)
    function _writeLowPowerSetting(key, val) {
        if (key === "lowPowerActive") home._localLowPowerActive = (val === true);
        else if (key === "lowPowerBundleEnabled") home._localLowPowerBundle = (val === true);
        else if (key === "lowPowerScreenPercent") home._localLowPowerScreenPercent = Math.max(10, Math.min(80, Number(val)));
        else if (key === "lowPowerSteps") home._localLowPowerSteps = String(val || "{}");
        else if (key === "lowPowerSnapshot") home._localLowPowerSnapshot = String(val || "");
        if (typeof rootItem.setSetting === "function") rootItem.setSetting(key, val);
    }
    onActiveProfileChanged: {
        home.refreshPowerState();
        if (home.profileTarget && home.activeProfile !== home.profileTarget) return;
        home.profileTarget = "";
        home.queuedProfile = "";
        home.profileError = "";
        profileCheck.stop();
        profileGiveUp.stop();
    }
    function setProfile(target) {
        if (home.profileList.indexOf(target) < 0 || target === home.activeProfile || target === home.profileTarget) return;
        if (home.lowPowerActive && target !== "power-saver" && !home._restoringLowPower) {
            home.setLowPowerMode(false, { skipProfile: true });
        }
        home.profileTarget = target;
        home.profileError = "";
        home.queuedProfile = "";
        profileGiveUp.restart();
        if (home.plasmaPower) { home.profileControl.setProfile(target); profileCheck.restart(); }
        else home.helperSetProfile(target);
    }
    function helperSetProfile(target) {
        if (profileTools.busy) { home.queuedProfile = target; return; }
        profileTools.act("powermenu", "profile", target);
    }
    property bool _restoringLowPower: false
    function setLowPowerMode(enable, opts) {
        const options = opts || ({});
        const stepsMap = LowPower.parseSteps(home.lowPowerStepsJson);
        if (enable) {
            const snap = {
                prevProfile: home.activeProfile || "balanced",
                prevScreen: (rootItem.brightness && rootItem.brightness.available) ? Number(rootItem.brightness.percent) : -1,
                prevKeyboard: (rootItem.keyboardBrightness && rootItem.keyboardBrightness.available) ? Number(rootItem.keyboardBrightness.percent) : -1,
                prevFanMode: String(rootItem.setting("fanMode", "auto") || "auto")
            };
            home._writeLowPowerSetting("lowPowerSnapshot", JSON.stringify(snap));
            home._writeLowPowerSetting("lowPowerActive", true);
            if (stepsMap.profile !== false && home.profileList.indexOf("power-saver") >= 0) {
                home.setProfile("power-saver");
            }
            const appScrManaged = !!(rootItem.appBrightness && rootItem.appBrightness.enabled && rootItem.appBrightness.syncScreen);
            if (stepsMap.screenBrightness !== false && !appScrManaged && rootItem.brightness && rootItem.brightness.available) {
                const targetScr = Math.min(Number(rootItem.brightness.percent), home.lowPowerScreenPercent);
                if (typeof rootItem.brightness.setPercentSilent === "function") rootItem.brightness.setPercentSilent(targetScr);
                else if (typeof rootItem.brightness.setPercent === "function") rootItem.brightness.setPercent(targetScr);
            }
            const appKbdManaged = !!(rootItem.appBrightness && rootItem.appBrightness.enabled && rootItem.appBrightness.syncKeyboard);
            if (stepsMap.keyboardBrightness !== false && !appKbdManaged && rootItem.keyboardBrightness && rootItem.keyboardBrightness.available) {
                if (typeof rootItem.keyboardBrightness.setPercentSilent === "function") rootItem.keyboardBrightness.setPercentSilent(0);
                else if (typeof rootItem.keyboardBrightness.setPercent === "function") rootItem.keyboardBrightness.setPercent(0);
            }
            if (stepsMap.fanCurve !== false) home._writeLowPowerSetting("fanMode", "quiet");
            if (!lowPowerTools.busy) {
                lowPowerTools.act("powermenu", "lowpower_on", JSON.stringify({
                    steps: stepsMap,
                    useHelperProfile: !home.plasmaPower,
                    prevProfile: snap.prevProfile,
                    prevFanMode: snap.prevFanMode,
                    prevScreen: snap.prevScreen,
                    prevKeyboard: snap.prevKeyboard,
                    targetScreen: home.lowPowerScreenPercent
                }));
            }
            return;
        }
        let snap = ({});
        try {
            const rawSnap = (typeof rootItem.setting === "function" ? String(rootItem.setting("lowPowerSnapshot", "") || "") : "") || home._localLowPowerSnapshot;
            if (rawSnap) snap = JSON.parse(rawSnap) || ({});
        } catch (e) { snap = ({}); }
        home._restoringLowPower = true;
        try {
            home._writeLowPowerSetting("lowPowerActive", false);
            if (!options.skipProfile && stepsMap.profile !== false) {
                const up = home.profileList.filter(name => name !== "power-saver");
                let restoreProf = "";
                if (snap.prevProfile && home.profileList.indexOf(snap.prevProfile) >= 0 && snap.prevProfile !== "power-saver") {
                    restoreProf = String(snap.prevProfile);
                } else if (home.saver) {
                    restoreProf = up.indexOf("balanced") >= 0 ? "balanced" : (up[0] || "");
                }
                if (restoreProf) home.setProfile(restoreProf);
            }
            const appScrManaged = !!(rootItem.appBrightness && rootItem.appBrightness.enabled && rootItem.appBrightness.syncScreen);
            if (stepsMap.screenBrightness !== false && !appScrManaged && typeof snap.prevScreen === "number" && snap.prevScreen >= 1 && rootItem.brightness && rootItem.brightness.available) {
                if (typeof rootItem.brightness.setPercentSilent === "function") rootItem.brightness.setPercentSilent(snap.prevScreen);
                else if (typeof rootItem.brightness.setPercent === "function") rootItem.brightness.setPercent(snap.prevScreen);
            }
            const appKbdManaged = !!(rootItem.appBrightness && rootItem.appBrightness.enabled && rootItem.appBrightness.syncKeyboard);
            if (stepsMap.keyboardBrightness !== false && !appKbdManaged && typeof snap.prevKeyboard === "number" && snap.prevKeyboard >= 0 && rootItem.keyboardBrightness && rootItem.keyboardBrightness.available) {
                if (typeof rootItem.keyboardBrightness.setPercentSilent === "function") rootItem.keyboardBrightness.setPercentSilent(snap.prevKeyboard);
                else if (typeof rootItem.keyboardBrightness.setPercent === "function") rootItem.keyboardBrightness.setPercent(snap.prevKeyboard);
            }
            if (stepsMap.fanCurve !== false && snap.prevFanMode) {
                home._writeLowPowerSetting("fanMode", String(snap.prevFanMode));
            }
            home._writeLowPowerSetting("lowPowerSnapshot", "");
            if (!lowPowerTools.busy) {
                lowPowerTools.act("powermenu", "lowpower_off", JSON.stringify({
                    useHelperProfile: !home.plasmaPower
                }));
            }
        } finally {
            home._restoringLowPower = false;
        }
    }
    // Battery tile click: toggle 9-step Ultra Low Power Mode (when enabled) or single power-saver profile.
    function toggleSaver() {
        if (home.profileTarget) return;
        if (home.lowPowerBundleEnabled) {
            home.setLowPowerMode(!(home.lowPowerActive || home.saver));
            return;
        }
        const up = home.profileList.filter(name => name !== "power-saver");
        home.setProfile(home.saver ? (up.indexOf("balanced") >= 0 ? "balanced" : (up[0] || "")) : "power-saver");
    }
    // Plasma did not switch in time (or reported an error): run powerprofilesctl through the helper.
    Timer { id: profileCheck; interval: 1500; onTriggered: if (home.profileTarget && home.activeProfile !== home.profileTarget) home.helperSetProfile(home.profileTarget) }
    // Never leave the tile dimmed: after this long the real state is what shows.
    Timer {
        id: profileGiveUp
        interval: 7000
        onTriggered: {
            if (home.profileTarget && home.activeProfile !== home.profileTarget) {
                const plasmaErr = home.profileControl && home.profileControl.profileError ? String(home.profileControl.profileError) : "";
                const helperErr = profileTools.error ? String(profileTools.error) : "";
                home.profileError = helperErr || plasmaErr || I18n.t(rootItem, "cc.power.profile_err");
            }
            home.profileTarget = "";
            home.queuedProfile = "";
        }
    }
    Connections {
        target: home.profileControl || null
        ignoreUnknownSignals: true
        function onProfileErrorChanged() {
            if (home.profileTarget && home.profileControl.profileError) { profileCheck.stop(); home.helperSetProfile(home.profileTarget); }
        }
    }
    function takeProfile(tools) {
        if (tools.busy || tools.error || !tools.data || typeof tools.data.profile !== "string") return;
        home.helperProfile = tools.data.profile;
    }
    Connections {
        target: powerTools
        function onChanged() {
            home.takeProfile(powerTools);
            if (!powerTools.busy && !powerTools.error && powerTools.data && typeof powerTools.data.lowPowerActive === "boolean") {
                if (powerTools.data.lowPowerActive !== home.lowPowerActive) {
                    home._writeLowPowerSetting("lowPowerActive", powerTools.data.lowPowerActive);
                }
            }
        }
    }
    Connections {
        target: lowPowerTools
        function onChanged() {
            if (lowPowerTools.busy) return;
            home.refreshPowerState();
            if (typeof rootItem.refreshRadios === "function") rootItem.refreshRadios(false);
            if (home.openMenu === "power" && !powerTools.busy) powerTools.refresh("powermenu");
        }
    }
    Connections {
        target: profileTools
        function onChanged() {
            if (profileTools.busy) return;
            home.takeProfile(profileTools);
            home.refreshPowerState();
            if (home.queuedProfile) {
                const next = home.queuedProfile;
                home.queuedProfile = "";
                if (next !== home.activeProfile) { profileTools.act("powermenu", "profile", next); return; }
            }
            if (profileTools.error && home.profileTarget) {
                const plasmaErr = home.profileControl && home.profileControl.profileError ? String(home.profileControl.profileError) : "";
                home.profileError = String(profileTools.error) || plasmaErr || I18n.t(rootItem, "cc.power.profile_err");
                home.profileTarget = "";
                profileCheck.stop();
                profileGiveUp.stop();
            }
        }
    }
    function readMenu(name) {
        if (name === "wifi" && !netTools.busy) netTools.refresh("netmenu");
        else if (name === "bluetooth" && !btTools.busy) btTools.refresh("btmenu");
        else if (name === "power" && !powerTools.busy) powerTools.refresh("powermenu");
    }
    function tileHover(name, inside) {
        if (inside) {
            hoveredTile = name;
            menuClose.stop();
            readMenu(name);
            if (openMenu && openMenu !== name) openMenu = name; else menuOpen.restart();
        } else if (hoveredTile === name) {
            hoveredTile = "";
            menuOpen.stop();
            if (!menuHovered) menuClose.restart();
        }
    }
    onMenuHoveredChanged: { if (menuHovered) menuClose.stop(); else if (!hoveredTile && (!home.ccExpanded || home.displayedGroup === "home")) menuClose.restart(); }
    function openControlMenu(name) {
        hoveredTile = "";
        menuOpen.stop();
        menuClose.stop();
        if (openMenu === name) {
            openMenu = "";
            return;
        }
        readMenu(name);
        if (name === "brightness" && rootItem && rootItem.appBrightness && typeof rootItem.appBrightness.refreshOpenWindows === "function") {
            rootItem.appBrightness.refreshOpenWindows();
        }
        openMenu = name;
    }
    onOpenMenuChanged: {
        if (openMenu === "wifi") Qt.callLater(home.maybeAutoSpeedtest);
        else if (openMenu === "brightness" && rootItem && rootItem.appBrightness && typeof rootItem.appBrightness.refreshOpenWindows === "function") {
            rootItem.appBrightness.refreshOpenWindows();
        }
    }
    onEnabledChanged: if (!enabled) { hoveredTile = ""; menuOpen.stop(); menuClose.stop(); }
    Timer { id: menuOpen; interval: 160; onTriggered: if (home.hoveredTile) home.openMenu = home.hoveredTile }
    Timer { id: menuClose; interval: 280; onTriggered: home.openMenu = "" }
    Timer {
        interval: 5000; repeat: true
        running: home.openMenu !== "" && rootItem.islandVisible
        onTriggered: home.readMenu(home.openMenu)
    }
    // A radio switched from the menu shows up in the list once the read after it returns.
    Connections {
        target: home.rootItem
        function onRadioStateChanged() { if (home.openMenu === "wifi" || home.openMenu === "bluetooth") home.readMenu(home.openMenu); }
    }
    function rowMetricHeight(row) {
        if (!row || !row.visible) return 0;
        return row.Layout.preferredHeight > 0 ? row.Layout.preferredHeight : row.implicitHeight;
    }
    readonly property real naturalHeight: {
        let baseH = 0;
        if (home.ccExpanded && home.displayedCustomize && ccCustomizerLoader.item) {
            baseH = ccCustomizerLoader.item.naturalHeight;
        } else if (home.ccExpanded && home.displayedGroup !== "home" && ccGroupPaneLoader.item) {
            baseH = ccGroupPaneLoader.item.implicitHeight;
        } else {
            const rows = [header, volumeRow, brightnessRow, homeFrozenProcessesRow, ccQuickPillsRow, ccModularGridContainer, homeMeetingLoader, homeScreenRecordLoader, homeMediaLoader];
            let total = 0;
            let visibleCount = 0;
            for (let i = 0; i < rows.length; i++) {
                const h = rowMetricHeight(rows[i]);
                if (h > 0) {
                    total += h;
                    visibleCount++;
                }
            }
            if (visibleCount > 1) total += (visibleCount - 1) * page.spacing;
            baseH = total;
        }
        return baseH;
    }
    Item {
        id: homeSplitRow
        anchors.fill: parent
        Item {
            id: mainArea
            clip: true
            anchors.fill: parent
            anchors.top: parent.top
            anchors.bottom: parent.bottom
            Item {
                id: paneStage
                anchors.fill: parent
                transform: Translate { id: paneSlide }
                ColumnLayout {
                    id: page
                    visible: !home.ccExpanded || (!home.displayedCustomize && home.displayedGroup === "home")
                    anchors.left: parent.left; anchors.right: parent.right; anchors.top: parent.top
                    height: home.openMenu ? home.pageHeight : parent.height
                    spacing: 14
        RowLayout {
            id: header
            objectName: "homeHeader"
            Layout.fillWidth: true
            spacing: 8
            ColumnLayout {
                id: headerLeft
                objectName: "headerLeft"
                spacing: 0
                Row {
                    visible: rootItem.setting("showClock",true)
                    spacing: 3
                    Text { renderType: Text.NativeRendering; id: clockText; text: rootItem.shortTimeString; color: Style.textPrimary; font.family: Style.fontNumbers; font.pixelSize: Style.px(Style.sizeDisplay, rootItem.setting("fontScale",115)); font.weight: Font.Medium; font.letterSpacing: -1; font.features: ({ "tnum": 1 }) }
                    // Seconds on the clock's baseline, smaller so the header keeps its width.
                    Text { renderType: Text.NativeRendering; anchors.baseline: clockText.baseline; text: rootItem.secondString || ""; color: Style.textSecondary; font.family: Style.fontNumbers; font.pixelSize: Style.px(Style.sizeSeconds, rootItem.setting("fontScale",115)); font.weight: Font.Medium; font.features: ({ "tnum": 1 }) }
                }
                Text { renderType: Text.NativeRendering; visible: rootItem.setting("showDate",true); text: rootItem.dateString; color: Style.textSecondary; font.family: Style.fontText; font.pixelSize: Style.px(Style.sizeSubtitle, rootItem.setting("fontScale",115)); font.weight: Font.Medium }
            }
            Item { Layout.fillWidth: true }
            IndicatorView { visible: rootItem.indicatorActive; rootItem: home.rootItem; Layout.preferredWidth: 250; Layout.preferredHeight: 32 }
            // Header tiles only; compact system telemetry overlay anchors cleanly above them.
            ColumnLayout {
                id: headerRight
                objectName: "headerRight"
                Layout.alignment: Qt.AlignVCenter
                spacing: 6
                Item {
                    visible: homeCpuRamOverlay.visible || homePagerDots.visible
                    Layout.preferredWidth: 1
                    Layout.preferredHeight: Math.max(homePagerDots.visible ? 16 : 8, homeCpuRamOverlay.visible ? (homeCpuRamOverlay.height + (homePagerDots.visible ? 10 : -6)) : 16)
                }
            RowLayout {
                id: tileRow
                objectName: "tileRow"
                visible: !rootItem.indicatorActive
                Layout.alignment: Qt.AlignRight
                spacing: home.tileGap
            readonly property string slot1Id: (home.parsedHeaderSlots && home.parsedHeaderSlots.length >= 1) ? String(home.parsedHeaderSlots[0]) : "wifi"
            readonly property string slot2Id: (home.parsedHeaderSlots && home.parsedHeaderSlots.length >= 2) ? String(home.parsedHeaderSlots[1]) : "bluetooth"
            readonly property string slot3Id: (home.parsedHeaderSlots && home.parsedHeaderSlots.length >= 3) ? String(home.parsedHeaderSlots[2]) : "battery"
            readonly property string slot4Id: (home.parsedHeaderSlots && home.parsedHeaderSlots.length >= 4) ? String(home.parsedHeaderSlots[3]) : "notifications"
            ToggleTile {
                id: networkTile
                implicitWidth: home.tileSize; implicitHeight: home.tileSize; iconSize: home.tileIcon
                visible: !rootItem.indicatorActive && home.tileVisible("wifi") && tileRow.slot1Id === "wifi"
                rootItem: home.rootItem
                label: home.wired ? "Ethernet" : I18n.t(rootItem, "home.wifi")
                iconOn: home.wired ? "ethernet" : "wifi"; iconOff: "wifi-off"
                known: home.wired || home.radioKnown("wifi"); isOn: home.wired || home.radios.wifi === true
                pending: home.radioBusy("wifi")
                problem: home.radioErrors.wifi || ""
                detail: home.wired ? (rootItem.wiredName || "") : (home.radioNames.wifi || "")
                reducedMotion: rootItem.reduceMotion
                onHoveredChanged: home.tileHover("wifi", hovered)
                // A click switches the Wi-Fi radio, also while a cable is in (the menu shows both).
                onClicked: home.toggleRadio("wifi")
            }
            ModularWidgetTile {
                visible: !rootItem.indicatorActive && tileRow.slot1Id !== "wifi"
                implicitWidth: home.tileSize; implicitHeight: home.tileSize
                rootItem: home.rootItem; homeView: home
                entry: ({ index: 0, id: tileRow.slot1Id, size: "1x1", w: 1, h: 1, col: 0, row: 0 })
                cellW: home.tileSize; cellH: home.tileSize; gap: 0; fontScale: rootItem.setting("fontScale", 115)
            }
            ToggleTile {
                id: bluetoothTile
                implicitWidth: home.tileSize; implicitHeight: home.tileSize; iconSize: home.tileIcon
                visible: !rootItem.indicatorActive && home.tileVisible("bluetooth") && tileRow.slot2Id === "bluetooth"
                rootItem: home.rootItem
                label: I18n.t(rootItem, "home.bluetooth"); iconOn: "bluetooth"; iconOff: "bluetooth-off"
                known: home.radioKnown("bluetooth"); isOn: home.radios.bluetooth === true
                pending: home.radioBusy("bluetooth")
                problem: home.radioErrors.bluetooth || ""
                detail: home.radioNames.bluetooth || ""
                reducedMotion: rootItem.reduceMotion
                onHoveredChanged: home.tileHover("bluetooth", hovered)
                onClicked: home.toggleRadio("bluetooth")
            }
            ModularWidgetTile {
                visible: !rootItem.indicatorActive && tileRow.slot2Id !== "bluetooth"
                implicitWidth: home.tileSize; implicitHeight: home.tileSize
                rootItem: home.rootItem; homeView: home
                entry: ({ index: 1, id: tileRow.slot2Id, size: "1x1", w: 1, h: 1, col: 0, row: 0 })
                cellW: home.tileSize; cellH: home.tileSize; gap: 0; fontScale: rootItem.setting("fontScale", 115)
            }
            ToggleTile {
                id: powerTile
                implicitWidth: home.tileSize; implicitHeight: home.tileSize; iconSize: home.tileIcon
                objectName: "powerTile"
                visible: !rootItem.indicatorActive && home.batteryLevel >= 0 && home.tileVisible("battery") && tileRow.slot3Id === "battery"
                rootItem: home.rootItem
                label: I18n.t(rootItem, "home.battery") + " " + home.batteryLevel + "%" + (home.charge === "charging" ? " · " + I18n.t(rootItem, "home.charging") : home.charge === "plugged" ? " · " + I18n.t(rootItem, "home.ac") : "")
                    + (home.lowPowerActive ? (" · " + I18n.t(rootItem, "home.low_power") + " (" + home.lowPowerEnabledCount + "/9)") : home.saver ? (" · " + I18n.t(rootItem, "home.low_power")) : "")
                    + (home.platformProfile ? " · " + (quickMenu.platformNames[home.platformProfile] || home.platformProfile) : "")
                // White ("on") while the power saver or 9-step Ultra Low Power is on. Inside the battery: a bolt while charging, a plug while the
                // charger is in but not charging (held at the charge limit), nothing on battery.
                iconOn: home.charge === "charging" ? "battery-charging" : home.charge === "plugged" ? "battery-plug" : "battery"; iconOff: iconOn
                batteryLevel: home.batteryLevel
                known: true; isOn: home.lowPowerBundleEnabled ? (home.lowPowerActive || home.saver) : home.saver
                pending: home.profileTarget !== "" || lowPowerTools.busy
                reducedMotion: rootItem.reduceMotion
                onHoveredChanged: home.tileHover("power", hovered)
                // Power saver on <-> off.
                onClicked: home.toggleSaver()
                // Power profile badge on the tile: dark-ringed corner pill so it sits cleanly without overlapping the battery rim.
                Rectangle {
                    readonly property string mode: home.activeProfile !== "" ? home.activeProfile : home.platformProfile
                    visible: !!quickMenu.profileIcon(mode)
                    anchors.right: parent.right; anchors.bottom: parent.bottom; anchors.margins: -1
                    width: 14; height: 14; radius: 7
                    color: "#141418"
                    border.width: 1.5; border.color: "#09090b"
                    IslandIcon {
                        objectName: "powerTileProfileIcon"
                        anchors.centerIn: parent
                        width: 9; height: 9
                        iconName: quickMenu.profileIcon(parent.mode) || "leaf"; tint: Style.gold
                    }
                }
            }
            ModularWidgetTile {
                visible: !rootItem.indicatorActive && tileRow.slot3Id !== "battery"
                implicitWidth: home.tileSize; implicitHeight: home.tileSize
                rootItem: home.rootItem; homeView: home
                entry: ({ index: 2, id: tileRow.slot3Id, size: "1x1", w: 1, h: 1, col: 0, row: 0 })
                cellW: home.tileSize; cellH: home.tileSize; gap: 0; fontScale: rootItem.setting("fontScale", 115)
            }
            // Slot 4 in header: default Notifications bell, or any user-chosen Apple widget (e.g. Claude 5h limit, Codex, or app)
            BellButton {
                implicitWidth: home.tileSize; implicitHeight: home.tileSize; iconSize: home.tileIcon
                visible: !rootItem.indicatorActive && home.tileVisible("notifications") && tileRow.slot4Id === "notifications"
                unread: rootItem.unreadCount
                rootItem: home.rootItem
                showUnread: rootItem.setting("showUnread",true)
                reducedMotion: rootItem.reduceMotion
                onClicked: if (rootItem) {
                    if (typeof rootItem.openTab === "function") rootItem.openTab(1);
                    else rootItem.activeTab = 1;
                }
            }
            ModularWidgetTile {
                visible: !rootItem.indicatorActive && tileRow.slot4Id !== "notifications"
                implicitWidth: home.tileSize; implicitHeight: home.tileSize
                rootItem: home.rootItem
                homeView: home
                entry: ({ index: 0, id: tileRow.slot4Id, size: "1x1", w: 1, h: 1, col: 0, row: 0 })
                editMode: false
                cellW: home.tileSize; cellH: home.tileSize; gap: 0
                fontScale: rootItem.setting("fontScale", 115)
            }
            // Subtle iOS-style edit/customize trigger right beside the header pills
            Rectangle {
                objectName: "homeQuickCustomizeBtn"
                visible: !rootItem.indicatorActive
                width: 24; height: home.tileSize; radius: 12
                color: custIconMouse.containsMouse ? "#18ffffff" : "transparent"
                border.width: custIconMouse.containsMouse ? 0.8 : 0
                border.color: "#2affffff"
                IslandIcon {
                    anchors.centerIn: parent; width: 13; height: 13
                    iconName: "sliders"
                    tint: custIconMouse.containsMouse ? Style.gold : Style.textSecondary
                }
                MouseArea {
                    id: custIconMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: home.toggleCustomizeMode()
                }
            }
            }

            }
        }
        RowLayout {
            id: volumeRow
            visible: rootItem.setting("showVolumeControl",true) && home.tileVisible("volume")
            Layout.fillWidth: true; spacing: 10
            IslandButton { quiet: true; implicitWidth: 32; implicitHeight: 32; text: I18n.t(rootItem, "sound.muted"); iconName: rootItem.audio.muted ? "audio-volume-muted" : "audio-volume-high"; prominent: rootItem.audio.muted; onClicked: rootItem.audio.toggleMute(); reducedMotion: rootItem.reduceMotion }
            NotchLevelSlider { thickness: 4; Layout.fillWidth: true; from: 0; to: 100; value: rootItem.audio.percent; onMoved: rootItem.audio.setPercent(value); Accessible.name: I18n.t(rootItem, "nav.sound") }
            Text { renderType: Text.NativeRendering; Layout.preferredWidth: 38; horizontalAlignment: Text.AlignRight; text: rootItem.audio.percent + "%"; color: Style.textSecondary; font.family: Style.fontNumbers; font.pixelSize: Style.px(Style.sizeCaption, rootItem.setting("fontScale",115)); font.features: ({ "tnum": 1 }) }
        }
        RowLayout {
            id: brightnessRow
            objectName: "brightnessRow"
            readonly property var kbd: (rootItem && rootItem.keyboardBrightness) ? rootItem.keyboardBrightness : null
            readonly property bool kbdAvail: !!kbd && kbd.available === true
            readonly property bool wantScreen: rootItem.setting("showBrightnessControl", true) && home.tileVisible("brightness")
            readonly property bool wantKeyboard: kbdAvail && rootItem.setting("showKeyboardBrightnessControl", true) && home.tileVisible("kb_brightness")
            visible: wantScreen || wantKeyboard
            Layout.fillWidth: true; spacing: 8
            RowLayout {
                id: screenBrightnessHalf
                objectName: "screenBrightnessHalf"
                visible: brightnessRow.wantScreen
                Layout.fillWidth: true; Layout.preferredWidth: 0
                spacing: 7
                IslandButton {
                    objectName: "homeScreenBrightnessBtn"
                    quiet: true; implicitWidth: 30; implicitHeight: 30; iconSize: 20
                    text: rootItem.screenPower.off ? "Turn on display" : "Turn off display"
                    iconName: "display-brightness"
                    enabled: rootItem.screenPower.available
                    prominent: rootItem.screenPower.off
                    reducedMotion: rootItem.reduceMotion
                    onClicked: rootItem.screenPower.toggle()
                }
                NotchLevelSlider {
                    id: screenSlider
                    objectName: "homeScreenSlider"
                    thickness: 5
                    Layout.fillWidth: true; Layout.minimumWidth: 40; from: 1; to: 100
                    enabled: rootItem.brightness.available
                    Accessible.name: I18n.t(rootItem, "home.brightness")
                    readonly property int livePct: rootItem.brightness.available ? Number(rootItem.brightness.percent || 1) : 100
                    function syncValue() { if (!pressed) value = livePct; }
                    Component.onCompleted: syncValue()
                    onLivePctChanged: syncValue()
                    onPressedChanged: if (!pressed) syncValue()
                    onMoved: {
                        if (rootItem && rootItem.appBrightness) rootItem.appBrightness.userSetScreen(value);
                        else rootItem.brightness.setPercent(value);
                    }
                }
                Text { renderType: Text.NativeRendering; Layout.preferredWidth: 34; horizontalAlignment: Text.AlignRight; text: rootItem.brightness.available ? rootItem.brightness.percent + "%" : "—"; color: Style.textSecondary; font.family: Style.fontNumbers; font.pixelSize: Style.px(Style.sizeCaption, rootItem.setting("fontScale",115)); font.features: ({ "tnum": 1 }) }
            }
            Rectangle {
                visible: brightnessRow.wantScreen && brightnessRow.wantKeyboard
                Layout.preferredWidth: 1; Layout.preferredHeight: 16
                Layout.alignment: Qt.AlignVCenter
                color: Style.edge
            }
            RowLayout {
                id: keyboardBrightnessRow
                objectName: "keyboardBrightnessRow"
                readonly property var kbd: brightnessRow.kbd
                readonly property bool kbdAvail: brightnessRow.kbdAvail
                visible: brightnessRow.wantKeyboard
                Layout.fillWidth: true; Layout.preferredWidth: 0
                spacing: 7
                IslandButton {
                    objectName: "homeKeyboardBrightnessBtn"
                    quiet: true; implicitWidth: 30; implicitHeight: 30; iconSize: 20
                    text: brightnessRow.kbd && brightnessRow.kbd.percent > 0 ? "Turn off keyboard backlight" : "Turn on keyboard backlight"
                    iconName: "keyboard-brightness"
                    enabled: brightnessRow.kbdAvail
                    opacity: (brightnessRow.kbd && brightnessRow.kbd.percent > 0) ? 1.0 : 0.68
                    reducedMotion: rootItem.reduceMotion
                    onClicked: {
                        if (!brightnessRow.kbd) return;
                        const nextVal = brightnessRow.kbd.percent > 0 ? 0 : (brightnessRow.kbd.lastNonZeroPercent > 0 ? brightnessRow.kbd.lastNonZeroPercent : 100);
                        if (rootItem && rootItem.appBrightness) rootItem.appBrightness.userSetKeyboard(nextVal);
                        else brightnessRow.kbd.setPercent(nextVal);
                    }
                }
                NotchLevelSlider {
                    id: kbdSlider
                    objectName: "homeKeyboardSlider"
                    thickness: 5
                    Layout.fillWidth: true; Layout.minimumWidth: 40; from: 0; to: 100
                    wheelStep: (brightnessRow.kbd && brightnessRow.kbd.stepPercent !== undefined) ? brightnessRow.kbd.stepPercent : 10
                    enabled: brightnessRow.kbdAvail
                    Accessible.name: I18n.t(rootItem, "home.kb_brightness")
                    readonly property int livePct: brightnessRow.kbd ? Number(brightnessRow.kbd.percent || 0) : 0
                    function syncValue() { if (!pressed) value = livePct; }
                    Component.onCompleted: syncValue()
                    onLivePctChanged: syncValue()
                    onPressedChanged: if (!pressed) syncValue()
                    onMoved: {
                        if (rootItem && rootItem.appBrightness) rootItem.appBrightness.userSetKeyboard(value);
                        else if (brightnessRow.kbd) brightnessRow.kbd.setPercent(value);
                    }
                }
                Text { renderType: Text.NativeRendering;
                    Layout.preferredWidth: 34; horizontalAlignment: Text.AlignRight
                    text: brightnessRow.kbdAvail ? (brightnessRow.kbd.percent + "%") : "—"
                    color: Style.textSecondary
                    font.family: Style.fontNumbers
                    font.pixelSize: Style.px(Style.sizeCaption, rootItem.setting("fontScale", 115))
                    font.features: ({ "tnum": 1 })
                }
            }
        }
        IslandHub { id: hubRow; objectName: "hubRow"; visible: false; Layout.fillWidth: true; Layout.preferredHeight: 0; rootItem: home.rootItem }
        component CcTilePill: QQC2.AbstractButton {
            id: tilePill
            property string iconName: ""
            property bool activeState: false
            property color activeTint: Style.gold
            property color activeFillColor: "#12ffffff"
            property color activeHoverColor: "#1affffff"
            property color activeBorderColor: "#3affffff"
            property string mutedIconColor: "#d0d0d6"
            Layout.fillWidth: true; Layout.preferredWidth: 0; Layout.preferredHeight: 40
            padding: 0; hoverEnabled: true
            scale: down ? 0.955 : 1.0
            Behavior on scale { enabled: !rootItem.reduceMotion; SpringAnimation { spring: 5.5; damping: 0.8 } }
            background: Rectangle {
                radius: 14
                color: tilePill.activeState
                    ? (tilePill.down || tilePill.hovered ? tilePill.activeHoverColor : tilePill.activeFillColor)
                    : (tilePill.down ? Style.fillPress : tilePill.hovered ? "#10ffffff" : "#05ffffff")
                border.width: tilePill.visualFocus ? Style.focusWidth : 0.9
                border.color: tilePill.visualFocus ? Style.gold
                    : (tilePill.activeState ? tilePill.activeBorderColor : (tilePill.hovered ? "#2cffffff" : "#1cffffff"))
                Behavior on color { enabled: !rootItem.reduceMotion; ColorAnimation { duration: 130 } }
            }
            contentItem: Item {
                IslandIcon {
                    anchors.centerIn: parent
                    width: 18; height: 18
                    iconName: tilePill.iconName
                    tint: tilePill.activeState ? tilePill.activeTint : (tilePill.hovered ? "#ffffff" : tilePill.mutedIconColor)
                }
            }
        }
        ColumnLayout {
            id: homeFrozenProcessesRow
            objectName: "homeFrozenProcessesRow"
            visible: !rootItem.indicatorActive && !!(rootItem && rootItem.resourceGuardPausedPids && rootItem.resourceGuardPausedPids.length > 0)
            Layout.fillWidth: true
            spacing: 6
            Repeater {
                model: (rootItem && rootItem.resourceGuardPausedPids) ? rootItem.resourceGuardPausedPids : []
                delegate: Rectangle {
                    required property var modelData
                    Layout.fillWidth: true
                    Layout.preferredHeight: 34
                    radius: 12
                    color: "#1affffff"
                    border.width: 0.9
                    border.color: "#66f0c36d"
                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: 10
                        anchors.rightMargin: 8
                        spacing: 6
                        Text {
                            renderType: Text.NativeRendering
                            Layout.fillWidth: true
                            text: "❄ " + String(modelData.name || modelData.comm || "Process") + " · Donduruldu"
                            textFormat: Text.PlainText
                            color: Style.gold
                            font.family: Style.fontText
                            font.pixelSize: Style.px(Style.sizeMicro, rootItem.setting("fontScale", 115))
                            font.weight: Font.DemiBold
                            elide: Text.ElideRight
                        }
                        NotchPillButton {
                            objectName: "homeUnfreezeBtn"
                            textScale: rootItem.setting("fontScale", 115)
                            text: I18n.t(rootItem, "rg.resume")
                            onClicked: if (rootItem && typeof rootItem.runResourceGuardAction === "function") rootItem.runResourceGuardAction("resume", String(modelData.id || ""))
                        }
                        NotchPillButton {
                            textScale: rootItem.setting("fontScale", 115)
                            text: I18n.t(rootItem, "rg.kill")
                            onClicked: if (rootItem && typeof rootItem.runResourceGuardAction === "function") rootItem.runResourceGuardAction("kill", String(modelData.id || ""))
                        }
                    }
                }
            }
        }
        RowLayout {
            id: ccQuickPillsRow
            objectName: "ccQuickPillsRow"
            readonly property var topActions: CCCatalog.topQuickActionIds(home.ccHiddenTiles, home.ccTileUsage, 5)
            readonly property bool keepAwakeActive: !!(rootItem && rootItem.powerControls && rootItem.powerControls.inhibition && rootItem.powerControls.inhibition.isManuallyInhibited)
                || !!(powerTools.data && powerTools.data.blocked === true)
            readonly property bool micMutedNow: !!(rootItem && rootItem.audio && rootItem.audio.micMuted === true)
            readonly property var dModes: displayModeTools.data || ({})
            readonly property bool darkModeOn: dModes.darkMode === true
            readonly property bool nightLightOn: dModes.nightLightEnabled === true || dModes.nightLightRunning === true
            readonly property bool nightLightAvail: dModes.nightLightAvailable !== false
            function tileObjectName(id) {
                if (id === "dnd") return "ccDndButton";
                if (id === "gamemode") return "ccGameModeButton";
                if (id === "keep_awake") return "ccKeepAwakeButton";
                if (id === "mic_mute") return "ccMicMuteButton";
                if (id === "recording") return "ccQuickRecordButton";
                if (id === "screenshot") return "ccScreenshotButton";
                if (id === "night_light") return "ccNightLightButton";
                if (id === "dark_mode") return "ccDarkModeButton";
                if (id === "lock_screen") return "ccLockScreenButton";
                return "ccQuickTile_" + id;
            }
            function tileIcon(id) {
                if (id === "dnd") return "bell-off";
                if (id === "gamemode") return "gamepad";
                if (id === "keep_awake") return "coffee";
                if (id === "mic_mute") return micMutedNow ? "mic-off" : "mic";
                if (id === "recording") return "record";
                if (id === "screenshot") return "camera";
                if (id === "night_light") return "nightlight";
                if (id === "dark_mode") return darkModeOn ? "moon" : "sun";
                if (id === "lock_screen") return "lock";
                return "grid";
            }
            function tileActive(id) {
                if (id === "dnd") return !!(rootItem && rootItem.dnd === true);
                if (id === "gamemode") return !!(rootItem && (rootItem.manualGameMode === true || rootItem.gameContextActive === true));
                if (id === "keep_awake") return keepAwakeActive;
                if (id === "mic_mute") return micMutedNow;
                if (id === "recording") return !!(rootItem && (rootItem.screenRecording === true || rootItem.meetingRecordingActive === true));
                if (id === "night_light") return nightLightOn;
                if (id === "dark_mode") return darkModeOn;
                return false;
            }
            function tileEnabled(id) {
                if (id === "mic_mute") return !!(rootItem && rootItem.audio && (rootItem.audio.micAvailable === true || typeof rootItem.audio.toggleMicMute === "function"));
                if (id === "night_light") return nightLightAvail;
                return true;
            }
            function tileLabel(id) {
                if (id === "dnd") return I18n.t(rootItem, "cc.tile.dnd");
                if (id === "gamemode") return I18n.t(rootItem, "cc.tile.gamemode");
                if (id === "keep_awake") return I18n.t(rootItem, "cc.tile.keep_awake");
                if (id === "mic_mute") return I18n.t(rootItem, "cc.tile.mic_mute");
                if (id === "recording") return I18n.t(rootItem, "home.record");
                if (id === "screenshot") return I18n.t(rootItem, "cc.tile.screenshot");
                if (id === "night_light") return I18n.t(rootItem, "cc.display.nightlight");
                if (id === "dark_mode") return I18n.t(rootItem, darkModeOn ? "cc.display.darkmode" : "cc.display.lightmode");
                if (id === "lock_screen") return I18n.t(rootItem, "cc.session.lock");
                return id;
            }
            function tileTint(id) {
                if (id === "dnd") return "#c4b5fd";
                if (id === "gamemode") return "#30d158";
                if (id === "keep_awake" || id === "night_light") return "#ffb340";
                if (id === "mic_mute" || id === "recording") return "#ff6961";
                if (id === "dark_mode") return "#64d2ff";
                return Style.gold;
            }
            function tileFill(id) {
                if (id === "dnd") return "#268b5cf6";
                if (id === "gamemode") return "#2230d158";
                if (id === "keep_awake" || id === "night_light") return "#24ff9f0a";
                if (id === "mic_mute" || id === "recording") return "#2ae0524a";
                if (id === "dark_mode") return "#1c0a84ff";
                return Style.goldFill;
            }
            function tileHover(id) {
                if (id === "dnd") return "#388b5cf6";
                if (id === "gamemode") return "#3430d158";
                if (id === "keep_awake" || id === "night_light") return "#36ff9f0a";
                if (id === "mic_mute" || id === "recording") return "#40e0524a";
                if (id === "dark_mode") return "#2e0a84ff";
                return Style.goldFillHover;
            }
            function tileBorder(id) {
                if (id === "dnd") return "#54a78bfa";
                if (id === "gamemode") return "#5030d158";
                if (id === "keep_awake" || id === "night_light") return "#52ff9f0a";
                if (id === "mic_mute" || id === "recording") return "#54e0524a";
                if (id === "dark_mode") return "#440a84ff";
                return "#42ffffff";
            }
            function triggerTile(id) {
                home.recordQuickTileTap(id);
                if (id === "dnd") {
                    if (rootItem && typeof rootItem.toggleDnd === "function") rootItem.toggleDnd();
                } else if (id === "gamemode") {
                    if (rootItem && typeof rootItem.toggleGameMode === "function") rootItem.toggleGameMode();
                    else if (rootItem && rootItem.manualGameMode !== undefined) rootItem.manualGameMode = !(rootItem.manualGameMode === true);
                } else if (id === "keep_awake") {
                    const nextOn = !ccQuickPillsRow.keepAwakeActive;
                    if (rootItem && rootItem.powerControls && rootItem.powerControls.inhibition) {
                        if (nextOn) rootItem.powerControls.inhibition.inhibit(I18n.t(rootItem, "cc.power.inhibit_reason"));
                        else rootItem.powerControls.inhibition.uninhibit();
                    } else {
                        powerTools.act("powermenu", "inhibit", nextOn ? "on" : "off");
                    }
                } else if (id === "mic_mute") {
                    if (rootItem && rootItem.audio && typeof rootItem.audio.toggleMicMute === "function") rootItem.audio.toggleMicMute();
                } else if (id === "recording") {
                    if (rootItem && typeof rootItem.triggerWindowRecord === "function") rootItem.triggerWindowRecord();
                    else if (rootItem) rootItem.activeTab = 6;
                } else if (id === "screenshot") {
                    if (rootItem && typeof rootItem.closeIsland === "function") rootItem.closeIsland();
                    captureTools.act("capture", "screenshot", "");
                } else if (id === "night_light") {
                    displayModeTools.act("display_modes", "nightlight_toggle", "");
                } else if (id === "dark_mode") {
                    displayModeTools.act("display_modes", "darkmode_toggle", "");
                } else if (id === "lock_screen") {
                    if (rootItem && typeof rootItem.closeIsland === "function") rootItem.closeIsland();
                    if (rootItem && rootItem.screenPower && typeof rootItem.screenPower.lockScreen === "function") {
                        if (!rootItem.screenPower.lockScreen()) displayModeTools.act("display_modes", "lock_screen", "");
                    } else {
                        displayModeTools.act("display_modes", "lock_screen", "");
                    }
                }
            }
            visible: home.ccExpanded && !home.displayedCustomize && home.displayedGroup === "home" && topActions.length > 0 && rootItem.setting("showQuickControls", true)
            Layout.fillWidth: true
            Layout.preferredHeight: visible ? 40 : 0
            spacing: 10
            Repeater {
                model: ccQuickPillsRow.topActions
                delegate: CcTilePill {
                    required property string modelData
                    objectName: ccQuickPillsRow.tileObjectName(modelData)
                    iconName: ccQuickPillsRow.tileIcon(modelData)
                    activeState: ccQuickPillsRow.tileActive(modelData)
                    activeTint: ccQuickPillsRow.tileTint(modelData)
                    activeFillColor: ccQuickPillsRow.tileFill(modelData)
                    activeHoverColor: ccQuickPillsRow.tileHover(modelData)
                    activeBorderColor: ccQuickPillsRow.tileBorder(modelData)
                    enabled: ccQuickPillsRow.tileEnabled(modelData)
                    Accessible.name: ccQuickPillsRow.tileLabel(modelData)
                    onClicked: ccQuickPillsRow.triggerTile(modelData)
                }
            }
        }
        Item {
            id: ccModularGridContainer
            objectName: "ccModularGridContainer"
            readonly property var gridItems: home.packedCustomWidgets ? home.packedCustomWidgets.items : []
            visible: gridItems && gridItems.length > 0
            Layout.fillWidth: true
            readonly property real colGap: 8
            readonly property real cellW: Math.floor((width - colGap * 3) / 4)
            readonly property real cellH: 52
            readonly property real gridHeight: (gridItems && gridItems.length > 0 && home.packedCustomWidgets.rows > 0)
                ? (home.packedCustomWidgets.rows * (cellH + colGap) - colGap) : 0
            Layout.preferredHeight: visible ? gridHeight : 0

            Repeater {
                model: ccModularGridContainer.gridItems || []
                delegate: ModularWidgetTile {
                    required property var modelData
                    rootItem: home.rootItem
                    homeView: home
                    entry: modelData
                    editMode: false
                    cellW: ccModularGridContainer.cellW
                    cellH: ccModularGridContainer.cellH
                    gap: ccModularGridContainer.colGap
                    fontScale: rootItem.setting("fontScale", 115)
                }
            }
        }
        Loader {
            id: homeMeetingLoader
            visible: active
            Layout.fillWidth: true
            Layout.preferredHeight: item ? item.implicitHeight : 0
            active: rootItem.meetingCardActive !== undefined ? rootItem.meetingCardActive === true : rootItem.meetingContextActive === true
            sourceComponent: Component {
                Item {
                    id: meetingCard
                    objectName: "homeMeetingCard"
                    implicitHeight: meetingCol.implicitHeight + 20
                    readonly property bool micAvailable: !!(rootItem.audio && rootItem.audio.micAvailable === true)
                    readonly property bool micMuted: !!(rootItem.audio && rootItem.audio.micMuted === true)
                    readonly property bool micLive: rootItem.meetingMicActive === true
                    readonly property bool micOff: micMuted || !micLive
                    readonly property bool camOn: rootItem.meetingCameraActive === true || rootItem.cameraActive === true
                    readonly property bool camAvailable: rootItem.meetingCameraAvailable === undefined ? true : rootItem.meetingCameraAvailable === true
                    readonly property bool screenOn: rootItem.meetingScreenShareActive === true || rootItem.screenRecording === true || rootItem.meetingRecordingActive === true
                    readonly property bool winRecActive: rootItem.meetingRecordingActive === true
                    readonly property bool winRecStopping: rootItem.meetingRecordingStopping === true
                    readonly property string winRecElapsed: (rootItem.formatDurationSec && Number(rootItem.meetingRecordingElapsedSec || 0) >= 0) ? rootItem.formatDurationSec(Number(rootItem.meetingRecordingElapsedSec || 0)) : "00:00"
                    readonly property string winRecSaved: String(rootItem.meetingRecordingSavedPath || "")
                    readonly property int participants: rootItem.meetingParticipantCount > 0 ? Number(rootItem.meetingParticipantCount) : 0
                    readonly property color brandColor: rootItem.meetingBrandColor !== undefined ? rootItem.meetingBrandColor : "#30d158"
                    Rectangle {
                        anchors.fill: parent
                        radius: Style.radiusCard
                        color: "#04ffffff"
                        border.width: 0.75
                        border.color: "#0bffffff"
                    }
                    ColumnLayout {
                        id: meetingCol
                        anchors.fill: parent
                        anchors.margins: 10
                        spacing: 9
                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 10
                            MeetingLogo {
                                objectName: "homeMeetingLogo"
                                Layout.preferredWidth: 28; Layout.preferredHeight: 28
                                platform: rootItem.meetingPlatform || ""
                                appName: rootItem.meetingAppName || I18n.t(rootItem, "call.meeting")
                                clientApp: rootItem.meetingClientApp !== undefined ? rootItem.meetingClientApp : ""
                                detail: rootItem.meetingLogoDetail !== undefined ? String(rootItem.meetingLogoDetail || "") : (rootItem.meetingDetailText !== undefined ? String(rootItem.meetingDetailText || "") : "")
                            }
                            ColumnLayout {
                                Layout.fillWidth: true
                                spacing: 2
                                Text { renderType: Text.NativeRendering;
                                    objectName: "homeMeetingTitle"
                                    Layout.fillWidth: true
                                    text: (rootItem.meetingAppsText !== undefined && rootItem.meetingAppsText)
                                        ? String(rootItem.meetingAppsText)
                                        : (rootItem.meetingPillTitleText !== undefined && rootItem.meetingPillTitleText)
                                            ? String(rootItem.meetingPillTitleText)
                                            : (rootItem.meetingAppName || I18n.t(rootItem, "call.meeting"))
                                    textFormat: Text.PlainText
                                    color: meetingCard.brandColor
                                    font.family: Style.fontText
                                    font.pixelSize: Style.px(Style.sizeLabel, rootItem.setting("fontScale",115))
                                    font.weight: Font.Medium
                                    elide: Text.ElideRight
                                    maximumLineCount: 1
                                }
                                Text { renderType: Text.NativeRendering;
                                    objectName: "homeMeetingStatus"
                                    Layout.fillWidth: true
                                    text: (meetingCard.micOff ? I18n.t(rootItem, "sound.mic_muted") : I18n.t(rootItem, "sound.mic_on"))
                                        + " · " + (meetingCard.camOn ? I18n.t(rootItem, "call.cam_on") : (!meetingCard.camAvailable ? "No camera" : I18n.t(rootItem, "call.cam_off")))
                                        + (meetingCard.screenOn ? " · Screen" : "")
                                        + (meetingCard.participants > 0 ? " · " + I18n.t(rootItem, "call.participants", meetingCard.participants) : "")
                                    textFormat: Text.PlainText
                                    color: Style.textBody
                                    font.family: Style.fontText
                                    font.pixelSize: Style.px(Style.sizeMicro, rootItem.setting("fontScale",115))
                                    elide: Text.ElideRight
                                    maximumLineCount: 1
                                }
                            }
                            QQC2.AbstractButton {
                                objectName: "homeMeetingScreenPreviewBtn"
                                visible: rootItem.meetingScreenShareActive === true || rootItem.screenRecording === true
                                Layout.alignment: Qt.AlignVCenter
                                implicitHeight: 24; implicitWidth: scrPrevRow.implicitWidth + 14
                                padding: 0; hoverEnabled: true
                                Accessible.name: "Preview shared screen"
                                onClicked: {
                                    if (typeof rootItem.closeIsland === "function") rootItem.closeIsland();
                                    if (typeof rootItem.openScreenPreview === "function") rootItem.openScreenPreview();
                                    else if (typeof rootItem.toggleScreenPreview === "function") rootItem.toggleScreenPreview();
                                }
                                background: Rectangle {
                                    radius: Style.capsule(height)
                                    color: parent.down ? Style.fillPress
                                        : parent.hovered ? Style.fillHover : Style.fill
                                }
                                contentItem: Item {
                                    Row {
                                        id: scrPrevRow
                                        anchors.centerIn: parent
                                        spacing: 4
                                        IslandIcon {
                                            anchors.verticalCenter: parent.verticalCenter
                                            width: 11; height: 11
                                            iconName: "screen-share"
                                            tint: Style.danger
                                        }
                                        Text { renderType: Text.NativeRendering;
                                            anchors.verticalCenter: parent.verticalCenter
                                            text: "Preview"
                                            textFormat: Text.PlainText
                                            color: Style.textPrimary
                                            font.family: Style.fontText
                                            font.pixelSize: Style.px(Style.sizeMicro, rootItem.setting("fontScale",115))
                                            font.weight: Font.Medium
                                        }
                                    }
                                }
                            }
                            Row {
                                Layout.alignment: Qt.AlignVCenter
                                spacing: 5
                                Rectangle {
                                    anchors.verticalCenter: parent.verticalCenter
                                    width: 6; height: 6; radius: 3
                                    color: meetingCard.brandColor
                                    SequentialAnimation on opacity {
                                        running: homeMeetingLoader.active && !rootItem.reduceMotion
                                        loops: Animation.Infinite
                                        NumberAnimation { to: 0.35; duration: 900; easing.type: Easing.InOutSine }
                                        NumberAnimation { to: 1.0; duration: 900; easing.type: Easing.InOutSine }
                                    }
                                }
                                Text { renderType: Text.NativeRendering;
                                    objectName: "homeMeetingElapsed"
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: rootItem.meetingElapsedText || "00:00"
                                    textFormat: Text.PlainText
                                    color: meetingCard.brandColor
                                    font.family: Style.fontNumbers
                                    font.pixelSize: Style.px(Style.sizeCaption, rootItem.setting("fontScale",115))
                                    font.weight: Font.DemiBold
                                    font.features: ({ "tnum": 1 })
                                }
                            }
                        }
                        DiscordRoster {
                            objectName: "homeMeetingDiscordRoster"
                            visible: rootItem.meetingShowRoster !== undefined ? rootItem.meetingShowRoster === true : rootItem.meetingShowDiscordRoster === true
                            Layout.fillWidth: true
                            rootItem: home.rootItem
                            compact: false
                            accentColor: meetingCard.brandColor
                        }
                        MeetingMediaControls {
                            Layout.fillWidth: true
                            rootItem: home.rootItem
                            brandColor: meetingCard.brandColor
                        }
                        Rectangle {
                            Layout.fillWidth: true
                            implicitHeight: meetScreenPanel.implicitHeight + 14
                            radius: 10
                            color: Style.fill
                            border.width: 0
                            border.color: "transparent"
                            ScreenRecordPanel {
                                id: meetScreenPanel
                                objectName: "homeMeetingScreenRecordPanel"
                                anchors.fill: parent
                                anchors.margins: 7
                                inMeeting: true
                                standalone: false
                            }
                        }
                        BuzzNotesPanel {
                            objectName: "homeMeetingBuzzPanel"
                            visible: rootItem.buzzAvailable === true && rootItem.meetingPlatform !== "discord" && rootItem.meetingPlatform !== "call"
                            Layout.fillWidth: true
                            inMeeting: true
                        }
                    }
                }
            }
        }
        Loader {
            id: homeScreenRecordLoader
            objectName: "homeScreenRecordLoader"
            visible: active
            Layout.fillWidth: true
            Layout.preferredHeight: item ? item.implicitHeight : 0
            active: !homeMeetingLoader.active && (
                rootItem.meetingRecordingActive === true
                || rootItem.meetingRecordingPaused === true
                || rootItem.meetingRecordingStopping === true
                || rootItem.meetingRecordingDiscarding === true
                || rootItem.screenRecording === true
            )
            sourceComponent: Component {
                Item {
                    objectName: "homeScreenRecordCard"
                    implicitHeight: standaloneRecPanel.implicitHeight + 20
                    Rectangle {
                        objectName: "homeScreenRecordCardBg"
                        anchors.fill: parent
                        radius: Style.radiusCard
                        color: Style.fill
                        border.width: 0
                        border.color: "transparent"
                    }
                    ScreenRecordPanel {
                        id: standaloneRecPanel
                        anchors.fill: parent
                        anchors.margins: 10
                        inMeeting: false
                        standalone: true
                    }
                }
            }
        }
        Loader {
            id: homeMediaLoader
            visible: active
            Layout.fillWidth: true
            Layout.preferredHeight: item ? item.implicitHeight : 0
            active: rootItem.hasMedia && rootItem.setting("showMedia",true) && home.tileVisible("media")
            sourceComponent: Component {
              // Media card: flat solid tile with rounded album art.
              Item {
                implicitHeight: mediaRow.implicitHeight + 20
                Rectangle { anchors.fill: parent; radius: Style.radiusCard; color: "#04ffffff"; border.width: 0.75; border.color: "#0bffffff" }
                RowLayout {
                    id: mediaRow
                    anchors.fill: parent; anchors.margins: 10
                    spacing: 14
                    Item {
                        visible: rootItem.setting("showThumbnails",true)
                        Layout.preferredWidth: 64; Layout.preferredHeight: 64
                        Rectangle { anchors.fill: parent; radius: Style.radiusArt; color: "#09ffffff" }
                        Rectangle { id: homeArtMask; anchors.fill: parent; radius: Style.radiusArt; color: "black"; layer.enabled: homeArt.status === Image.Ready && homeArt.visible; visible: false }
                        Image {
                            id: homeArt
                            anchors.fill: parent
                            source: rootItem.effectiveArtUrl !== undefined ? rootItem.effectiveArtUrl : (rootItem.currentPlayer ? rootItem.currentPlayer.artUrl : "")
                            sourceSize: Qt.size(160, 160)
                            fillMode: Image.PreserveAspectCrop
                            asynchronous: true
                            visible: status === Image.Ready
                            layer.enabled: status === Image.Ready && visible
                            layer.effect: MultiEffect {
                                maskEnabled: true; maskSource: homeArtMask
                                maskThresholdMin: 0.5; maskSpreadAtMin: 1.0
                            }
                        }
                        IslandIcon { anchors.centerIn: parent; width: 26; height: 26; iconName: "music"; visible: homeArt.status !== Image.Ready; tint: Style.gold }
                        TapHandler {onTapped:rootItem.activeTab=0}
                    }
                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 2
                        readonly property bool live: (rootItem.mediaIsLive === true) || MediaStatus.isLiveTitle(rootItem.currentPlayer ? rootItem.currentPlayer.track : "")
                        readonly property double effLength: live ? 0 : (rootItem.mediaLengthUs !== undefined && rootItem.mediaLengthUs > 0) ? rootItem.mediaLengthUs : (rootItem.currentPlayer ? rootItem.currentPlayer.length : 0)
                        readonly property double effPos: (rootItem.mediaPositionUs !== undefined && rootItem.mediaPositionUs >= 0) ? rootItem.mediaPositionUs : (rootItem.currentPlayer ? rootItem.currentPlayer.position : 0)
                        Item {
                            id: homeMediaTitleClip
                            Layout.fillWidth: true
                            Layout.preferredHeight: homeStaticTrack.implicitHeight > 0 ? homeStaticTrack.implicitHeight : 20
                            clip: true
                            readonly property string trackText: rootItem.currentPlayer ? String(rootItem.currentPlayer.track || rootItem.currentPlayer.identity || I18n.t(rootItem, "nav.media")) : ""
                            readonly property bool shouldScroll: !rootItem.reduceMotion && rootItem.setting("scrollMediaTitle", true) && homeStaticTrack.implicitWidth > width && width > 20
                            onTrackTextChanged: { homeMarqueeAnim.stop(); homeMarqueeRow.x = 0; if (homeMediaTitleClip.shouldScroll && home.visible && homeMarqueePrimary.implicitWidth > 0) homeMarqueeAnim.restart(); }
                            onShouldScrollChanged: if (!shouldScroll) { homeMarqueeAnim.stop(); homeMarqueeRow.x = 0; }
                            Connections {
                                target: home
                                function onVisibleChanged() {
                                    if (!home.visible) { homeMarqueeAnim.stop(); homeMarqueeRow.x = 0; }
                                    else if (homeMediaTitleClip.shouldScroll && homeMarqueePrimary.implicitWidth > 0) homeMarqueeAnim.restart();
                                }
                            }
                            Text { renderType: Text.NativeRendering;
                                id: homeStaticTrack
                                visible: !homeMediaTitleClip.shouldScroll
                                anchors.left: parent.left; anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter
                                text: homeMediaTitleClip.trackText
                                textFormat: Text.PlainText
                                color: Style.textPrimary
                                font.family: Style.fontDisplay
                                font.pixelSize: Style.px(15, rootItem.setting("fontScale",115))
                                font.weight: Font.DemiBold
                                elide: Text.ElideRight
                            }
                            Row {
                                id: homeMarqueeRow
                                visible: homeMediaTitleClip.shouldScroll
                                anchors.verticalCenter: parent.verticalCenter
                                spacing: 32
                                SequentialAnimation on x {
                                    id: homeMarqueeAnim
                                    running: homeMediaTitleClip.shouldScroll && home.visible && homeMarqueePrimary.implicitWidth > 0
                                    loops: Animation.Infinite
                                    PropertyAction { value: 0 }
                                    PauseAnimation { duration: 2800 }
                                    NumberAnimation {
                                        from: 0
                                        to: -(homeMarqueePrimary.implicitWidth + homeMarqueeRow.spacing)
                                        duration: Math.max(4500, Math.round((homeMarqueePrimary.implicitWidth + homeMarqueeRow.spacing) * 32))
                                    }
                                    PropertyAction { value: 0 }
                                }
                                Text { renderType: Text.NativeRendering;
                                    id: homeMarqueePrimary
                                    text: homeMediaTitleClip.trackText
                                    textFormat: Text.PlainText
                                    color: Style.textPrimary
                                    font.family: Style.fontDisplay
                                    font.pixelSize: Style.px(15, rootItem.setting("fontScale",115))
                                    font.weight: Font.DemiBold
                                }
                                Text { renderType: Text.NativeRendering;
                                    text: homeMediaTitleClip.trackText
                                    textFormat: Text.PlainText
                                    color: Style.textPrimary
                                    font.family: Style.fontDisplay
                                    font.pixelSize: Style.px(15, rootItem.setting("fontScale",115))
                                    font.weight: Font.DemiBold
                                }
                            }
                            TapHandler { onTapped: rootItem.activeTab = 0 }
                        }
                        Text { renderType: Text.NativeRendering; Layout.fillWidth: true; text: rootItem.currentPlayer ? rootItem.currentPlayer.artist : ""; textFormat: Text.PlainText; color: Style.textSecondary; font.family: Style.fontText; font.pixelSize: Style.px(Style.sizeLabel, rootItem.setting("fontScale",115)); elide: Text.ElideRight }
                        NotchLevelSlider {
                            Layout.fillWidth: true
                            from: 0; to: Math.max(1, parent.effLength > 0 ? parent.effLength : 1)
                            value: Math.min(to, Math.max(0, parent.effPos))
                            scrollable: false
                            thickness: 6
                            enabled: !!rootItem.currentPlayer && rootItem.currentPlayer.canSeek && parent.effLength > 0
                            Accessible.name: "Track position"
                            onMoved: if(rootItem.currentPlayer && rootItem.currentPlayer.canSeek) {
                                const target = Math.round(value);
                                rootItem.currentPlayer.position = target;
                                if (rootItem.seekMediaPosition) rootItem.seekMediaPosition(target);
                            }
                        }
                        RowLayout {
                            Layout.fillWidth: true
                            Text { renderType: Text.NativeRendering;
                                text: parent.parent.live ? I18n.t(rootItem, "media.live_badge") : (rootItem.mediaPositionKnown === false && rootItem.mediaPositionEstimated !== true) ? "—" : home.formatTime(parent.parent.effPos)
                                color: Style.textTertiary
                                font.family: Style.fontNumbers
                                font.pixelSize: Style.px(10, rootItem.setting("fontScale",115))
                                font.features: ({ "tnum": 1 })
                            }
                            Item { Layout.fillWidth: true }
                            Text { renderType: Text.NativeRendering;
                                text: parent.parent.live ? "" : (rootItem.mediaMetaPending === true && !(parent.parent.effLength > 0)) ? "—" : (rootItem.mediaPositionKnown === false && rootItem.mediaPositionEstimated !== true) ? (parent.parent.effLength > 0 ? home.formatTime(parent.parent.effLength) : "") : (parent.parent.effLength > 0 && parent.parent.effPos <= parent.parent.effLength + 5000000)
                                    ? ("−" + home.formatTime(Math.max(0, parent.parent.effLength - parent.parent.effPos)) + " · " + home.formatTime(parent.parent.effLength))
                                    : ""
                                color: Style.textTertiary
                                font.family: Style.fontNumbers
                                font.pixelSize: Style.px(10, rootItem.setting("fontScale",115))
                                font.features: ({ "tnum": 1 })
                            }
                        }
                    }
                    IslandButton { text: I18n.t(rootItem, "media.prev"); iconName: "media-skip-backward"; enabled: !!rootItem.currentPlayer && rootItem.currentPlayer.canGoPrevious; onClicked: if(rootItem.currentPlayer)rootItem.currentPlayer.Previous(); reducedMotion: rootItem.reduceMotion }
                    IslandButton { text: rootItem.isPlaying ? I18n.t(rootItem, "media.pause") : I18n.t(rootItem, "media.play"); enabled: !!rootItem.currentPlayer && !!(rootItem.isPlaying ? rootItem.currentPlayer.canPause : (rootItem.currentPlayer.canPlay !== undefined ? rootItem.currentPlayer.canPlay : rootItem.currentPlayer.canPause)); iconName: rootItem.isPlaying ? "media-playback-pause" : "media-playback-start"; prominent: true; onClicked: if(rootItem.currentPlayer) rootItem.currentPlayer.PlayPause(); reducedMotion: rootItem.reduceMotion }
                    IslandButton { text: I18n.t(rootItem, "media.next"); enabled: !!rootItem.currentPlayer && rootItem.currentPlayer.canGoNext; iconName: "media-skip-forward"; onClicked: if(rootItem.currentPlayer) rootItem.currentPlayer.Next(); reducedMotion: rootItem.reduceMotion }
                }
              }
            }
        }
        // Spare height stays under the content instead of stretching it.
        Item { Layout.fillHeight: true }
                }
                Loader {
                    id: ccCustomizerLoader
                    active: home.ccExpanded && home.displayedCustomize
                    visible: active
                    anchors.fill: parent
                    sourceComponent: Component {
                        ControlCenterCustomizer {
                            rootItem: home.rootItem
                            groupOrderSetting: home.ccGroupOrder
                            hiddenGroupsSetting: home.ccHiddenGroups
                            hiddenTilesSetting: home.ccHiddenTiles
                            tileUsageSetting: home.ccTileUsage
                            widgetsSetting: home.ccWidgets
                            headerSlotsSetting: home.ccHeaderSlots
                            onWriteSetting: (key, val) => home._writeCcSetting(key, val)
                            onResetAll: {
                                home._writeCcSetting("ccGroupOrder", CCCatalog.defaultGroupOrderString);
                                home._writeCcSetting("ccHiddenGroups", "");
                                home._writeCcSetting("ccHiddenTiles", "");
                                home._writeCcSetting("ccTileUsage", "{}");
                                home._writeCcSetting("ccWidgets", "");
                                home._writeCcSetting("ccHeaderSlots", "wifi,bluetooth,battery,notifications");
                            }
                            onDoneRequested: home.toggleCustomizeMode()
                        }
                    }
                }
                Loader {
                    id: ccGroupPaneLoader
                    active: home.ccExpanded && !home.displayedCustomize && home.displayedGroup !== "home"
                    visible: active
                    anchors.fill: parent
                    sourceComponent: Component {
                        ControlCenterGroups {
                            rootItem: home.rootItem
                            homeView: home
                            activeGroup: home.displayedGroup
                            groupOrderSetting: home.ccGroupOrder
                            hiddenGroupsSetting: home.ccHiddenGroups
                        }
                    }
                }
                // Compact single-row CPU / RAM / GPU / VRAM usage overlay anchored cleanly above the circular header tiles
                // without colliding with headerLeft (clock/date) across 480px..720px widths and 100%..135% font scales.
                Row {
                    id: homeCpuRamOverlay
                    objectName: "homeCpuRamOverlay"
                    visible: (!home.ccExpanded || (!home.displayedCustomize && home.displayedGroup === "home")) && !rootItem.indicatorActive && rootItem.setting("showSystemMeter", true)
                    anchors.right: parent.right
                    anchors.rightMargin: 2
                    y: header.y + Math.max(homePagerDots.visible ? 16 : 0, headerRight.y + tileRow.y - height - 5)
                    readonly property real availW: Math.max(120, mainArea.width - headerLeft.implicitWidth - 10)
                    readonly property int spacingPx: availW < 205 ? 4 : availW < 240 ? 6 : 9
                    spacing: spacingPx
                    readonly property int rawPx: Math.max(8, Style.px(9.5, rootItem.setting("fontScale", 115)))
                    // Fit all 4 side-by-side percentage labels into availW with zero binding dependency on own implicitWidth.
                    readonly property int meterPx: Math.max(7, Math.min(rawPx, Math.floor((availW - 3 * spacingPx) / 20.5)))
                    opacity: meterHover.hovered ? 1.0 : 0.88
                    scale: meterTap.pressed ? 0.96 : 1.0
                    Behavior on scale { enabled: !rootItem.reduceMotion; SpringAnimation { spring: 5; damping: 0.85 } }
                    HoverHandler { id: meterHover; cursorShape: Qt.PointingHandCursor }
                    TapHandler { id: meterTap; onTapped: if (rootItem && typeof rootItem.openControlCenter === "function") rootItem.openControlCenter() }
                    HeaderMeterLabel { objectName: "homeHeaderCpuText"; px: homeCpuRamOverlay.meterPx; metric: "CPU"; pct: home.cpuUsage }
                    HeaderMeterLabel { objectName: "homeHeaderRamText"; px: homeCpuRamOverlay.meterPx; metric: "RAM"; pct: home.ramUsage }
                    HeaderMeterLabel { objectName: "homeHeaderGpuText"; px: homeCpuRamOverlay.meterPx; metric: "GPU"; pct: home.gpuUsage }
                    HeaderMeterLabel { objectName: "homeHeaderVramText"; px: homeCpuRamOverlay.meterPx; metric: "VRAM"; pct: home.vramUsage }
                }
                // Unified 4-dot sliding page indicator in top-right corner of the main menu.
                ControlCenterPagerDots {
                    id: homePagerDots
                    objectName: "homePagerDots"
                    visible: (!home.ccExpanded || (!home.displayedCustomize && home.displayedGroup === "home")) && !rootItem.indicatorActive && homePagerDots.pagesModel.length > 1
                    anchors.top: parent.top
                    anchors.right: parent.right
                    z: homePagerDots.hoverExpanded ? 25 : 8
                    rootItem: home.rootItem
                    activeGroup: home.activeGroup
                    activeTab: -1
                    groupOrderSetting: home.ccGroupOrder
                    hiddenGroupsSetting: home.ccHiddenGroups
                    onEntrySelected: (groupId, tabId, stepDir) => home.navigatePagerEntry(groupId, tabId, stepDir)
                    onStepRequested: stepDir => home.stepPager(stepDir)
                }
            }
            // Translucent click-to-dismiss scrim when a connectivity/display submenu opens inside Control Center.
            Rectangle {
                anchors.fill: parent
                z: 9
                radius: 18
                color: "#52000000"
                visible: home.openMenu !== "" && home.ccExpanded && home.displayedGroup !== "home"
                opacity: visible ? 1 : 0
                Behavior on opacity { enabled: !rootItem.reduceMotion; NumberAnimation { duration: 150 } }
                MouseArea {
                    anchors.fill: parent
                    onClicked: home.openMenu = ""
                }
            }
            // Over the page, aligned under header tiles or Control Center cards cleanly.
            QuickMenu {
                availableHeight: home.pageHeight + home.menuExtra - y + 8
                id: quickMenu
                z: 10
                rootItem: home.rootItem
                shown: home.openMenu
                netTools: home.netTools; btTools: home.btTools; powerTools: powerTools; stateTools: stateTools
                speedMap: home.speedMap; speedTesting: speedTools.busy; speedError: speedTools.error
                onRunSpeedtest: home.runSpeedtest()
                power: home.rootItem.powerControls || null
                profiles: home.profileList
                activeProfile: home.activeProfile
                profileTarget: home.profileTarget
                profileError: home.profileError
                lowPowerActive: home.lowPowerActive
                lowPowerBundleEnabled: home.lowPowerBundleEnabled
                lowPowerStepsJson: home.lowPowerStepsJson
                lowPowerScreenPercent: home.lowPowerScreenPercent
                lowPowerBusy: lowPowerTools.busy
                lowPowerError: lowPowerTools.error || ""
                onRequestProfile: profile => home.setProfile(profile)
                onToggleLowPower: enable => home.setLowPowerMode(enable)
                onStepChanged: (stepId, enable) => home._writeLowPowerSetting("lowPowerSteps", LowPower.setStepJson(home.lowPowerStepsJson, stepId, enable))
                onResetAllSteps: home._writeLowPowerSetting("lowPowerSteps", LowPower.allEnabledJson())
                onSetScreenCap: pct => home._writeLowPowerSetting("lowPowerScreenPercent", pct)
                onSetBundleEnabled: enable => home._writeLowPowerSetting("lowPowerBundleEnabled", enable)
                radios: home.radios
                x: (home.ccExpanded && home.displayedGroup === "connectivity" && home.openMenu === "wifi")
                    ? 0
                    : Math.max(0, parent.width - width)
                y: (home.ccExpanded && home.displayedGroup !== "home")
                    ? 40
                    : (header.y + header.height + 6)
                transformOrigin: (home.ccExpanded && home.displayedGroup === "connectivity" && home.openMenu === "wifi") ? Item.TopLeft : Item.TopRight
                onSetRadio: (target, enable) => home.rootItem.setRadio(target, enable)
                onCloseRequested: home.openMenu = ""
            }
        }
    }
}
