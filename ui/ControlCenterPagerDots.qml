// SPDX-License-Identifier: GPL-3.0-or-later
import QtQuick
import "IslandStyle.js" as Style
import "ControlCenterCatalog.js" as CCCatalog
import "I18n.js" as I18n

// 4-dot sliding page indicator shared across Home and every Control Center tab:
// - Shows at most 4 dots by default (active morphs into a golden pill, edge dots scale smoothly).
// - Hovering the dots smoothly expands into an icon pill strip showing ALL tabs for direct click.
// - Ongoing background activities (e.g. active AI chat) pin to the start of the dots.
// - After closing & reopening, a separate chip beside the dots offers one-click return to the last used tab.
Item {
    id: pager
    required property var rootItem
    property string activeGroup: "home"
    property int activeTab: -1
    property string groupOrderSetting: CCCatalog.defaultGroupOrderString
    property string hiddenGroupsSetting: ""
    property bool showLastShortcut: true

    signal entrySelected(string groupId, int tabId, int stepDir)
    signal stepRequested(int stepDir)

    readonly property int maxVisibleDots: 4
    readonly property real dotSize: 6
    readonly property real activeDotWidth: 18
    readonly property real dotSpacing: 5
    readonly property real dotPitch: dotSize + dotSpacing
    readonly property real expandedItemSize: 20
    readonly property real expandedSpacing: 4
    readonly property bool reducedMotion: !!(rootItem && rootItem.reduceMotion === true)

    property bool hoverExpanded: false
    property string hoveredTitle: ""

    readonly property var pagesModel: {
        const _lang = I18n.langCode(pager.rootItem);
        const _rev = (pager.rootItem && pager.rootItem.ccRevision !== undefined) ? Number(pager.rootItem.ccRevision) : 0;
        const _aiPin = !!(pager.rootItem && pager.rootItem.aiSessionPinned === true);
        const _aiBusy = !!(pager.rootItem && pager.rootItem.assistant && pager.rootItem.assistant.busy === true);
        const _rec = !!(pager.rootItem && (pager.rootItem.screenRecording === true || pager.rootItem.gameReplayActive === true));
        void _lang;
        void _rev;
        void _aiPin;
        void _aiBusy;
        void _rec;
        const list = CCCatalog.visibleGroups(pager.groupOrderSetting, pager.hiddenGroupsSetting, pager.rootItem);
        return (list && list.length > 0) ? list : [CCCatalog.entryById("home", pager.rootItem)];
    }
    readonly property string resolvedActiveId: CCCatalog.activeGroupIdFor(pager.activeTab, pager.activeGroup)
    readonly property int currentIndex: {
        for (let i = 0; i < pagesModel.length; i++) {
            if (pagesModel[i].id === resolvedActiveId) return i;
        }
        return 0;
    }

    readonly property string lastGroupId: (pager.rootItem && pager.rootItem.reopenLastGroupId !== undefined)
        ? String(pager.rootItem.reopenLastGroupId || "")
        : ""
    readonly property var lastEntry: {
        if (!pager.showLastShortcut || !lastGroupId || lastGroupId === resolvedActiveId) return null;
        for (let i = 0; i < pagesModel.length; i++) {
            if (pagesModel[i].id === lastGroupId) return pagesModel[i];
        }
        return null;
    }

    readonly property int visibleSlots: hoverExpanded ? pagesModel.length : Math.min(maxVisibleDots, pagesModel.length)
    readonly property real compactViewportWidth: visibleSlots > 0
        ? (Math.max(0, Math.min(maxVisibleDots, pagesModel.length) - 1) * dotSize + activeDotWidth + Math.max(0, Math.min(maxVisibleDots, pagesModel.length) - 1) * dotSpacing)
        : activeDotWidth
    readonly property real expandedViewportWidth: pagesModel.length > 0
        ? (pagesModel.length * expandedItemSize + Math.max(0, pagesModel.length - 1) * expandedSpacing)
        : expandedItemSize
    readonly property real activeCapsuleWidth: hoverExpanded ? (expandedViewportWidth + 4) : compactViewportWidth

    property int windowStart: 0
    function syncWindowStart() {
        const total = pagesModel.length;
        const cur = currentIndex;
        if (total <= maxVisibleDots || cur <= 0) {
            windowStart = 0;
            return;
        }
        if (cur >= total - 1) {
            windowStart = Math.max(0, total - maxVisibleDots);
            return;
        }
        if (cur >= windowStart + maxVisibleDots - 1) {
            windowStart = Math.min(total - maxVisibleDots, cur - (maxVisibleDots - 2));
        } else if (cur <= windowStart) {
            windowStart = Math.max(0, cur - 1);
        } else if (windowStart > total - maxVisibleDots) {
            windowStart = Math.max(0, total - maxVisibleDots);
        }
    }
    onCurrentIndexChanged: syncWindowStart()
    onPagesModelChanged: syncWindowStart()
    Component.onCompleted: syncWindowStart()

    Timer {
        id: collapseDelay
        interval: 240
        repeat: false
        onTriggered: {
            if (!capsuleHover.hovered && pager.hoveredTitle === "") {
                pager.hoverExpanded = false;
                pager.hoveredTitle = "";
            }
        }
    }

    function navigateToEntry(entry, idxHint) {
        if (!entry) return;
        const dir = (typeof idxHint === "number" ? idxHint : 0) >= pager.currentIndex ? 1 : -1;
        if (pager.rootItem && pager.rootItem.controlCenterStepDir !== undefined) {
            pager.rootItem.controlCenterStepDir = dir;
        }
        if (pager.rootItem && typeof pager.rootItem.selectSidebarEntry === "function") {
            pager.rootItem.selectSidebarEntry(entry.id, Number(entry.tab));
        } else {
            pager.entrySelected(entry.id, Number(entry.tab), dir);
        }
    }

    visible: pagesModel.length > 1
    implicitWidth: outerRow.implicitWidth
    implicitHeight: 20
    width: implicitWidth
    height: implicitHeight
    clip: false
    z: hoverExpanded ? 25 : 4

    Row {
        id: outerRow
        anchors.right: parent.right
        anchors.verticalCenter: parent.verticalCenter
        spacing: 6

        Rectangle {
            id: dotsCapsule
            objectName: "ccPagerDotsCapsule"
            anchors.verticalCenter: parent.verticalCenter
            implicitWidth: pager.activeCapsuleWidth
            implicitHeight: pager.hoverExpanded ? 24 : 16
            width: implicitWidth
            height: implicitHeight
            radius: height / 2
            color: "transparent"
            border.width: 0
            border.color: "transparent"
            clip: true

            Behavior on implicitWidth {
                enabled: !pager.reducedMotion
                NumberAnimation { duration: 210; easing.type: Easing.OutCubic }
            }
            Behavior on implicitHeight {
                enabled: !pager.reducedMotion
                NumberAnimation { duration: 180; easing.type: Easing.OutCubic }
            }
            Behavior on color {
                enabled: !pager.reducedMotion
                ColorAnimation { duration: 160 }
            }

            HoverHandler {
                id: capsuleHover
                onHoveredChanged: {
                    if (hovered) {
                        collapseDelay.stop();
                        pager.hoverExpanded = true;
                    } else {
                        collapseDelay.restart();
                    }
                }
            }

            WheelHandler {
                target: null
                onWheel: event => {
                    const delta = event.angleDelta.y !== 0 ? event.angleDelta.y : event.angleDelta.x;
                    if (!delta) return;
                    const step = delta < 0 ? 1 : -1;
                    if (pager.rootItem && typeof pager.rootItem.stepControlCenterGroup === "function") {
                        pager.rootItem.stepControlCenterGroup(-delta);
                    } else {
                        pager.stepRequested(step);
                    }
                    event.accepted = true;
                }
            }

            Row {
                id: dotsStrip
                objectName: "ccPagerDotsStrip"
                anchors.verticalCenter: parent.verticalCenter
                x: pager.hoverExpanded ? 2 : (-pager.windowStart * pager.dotPitch)
                spacing: pager.hoverExpanded ? pager.expandedSpacing : pager.dotSpacing

                Behavior on x {
                    enabled: !pager.reducedMotion
                    NumberAnimation { duration: 210; easing.type: Easing.OutCubic }
                }
                Behavior on spacing {
                    enabled: !pager.reducedMotion
                    NumberAnimation { duration: 190; easing.type: Easing.OutCubic }
                }

                Repeater {
                    model: pager.pagesModel
                    delegate: Rectangle {
                        id: dotPill
                        required property var modelData
                        required property int index
                        readonly property bool isCurrent: index === pager.currentIndex
                        readonly property bool isOngoing: !!(modelData && modelData.ongoing === true)
                        readonly property bool inWindow: pager.hoverExpanded
                            ? true
                            : (index >= pager.windowStart && index < pager.windowStart + pager.maxVisibleDots)
                        readonly property bool isLeadingPeek: !pager.hoverExpanded && inWindow && !isCurrent && index === pager.windowStart && pager.windowStart > 0
                        readonly property bool isTrailingPeek: !pager.hoverExpanded && inWindow && !isCurrent && index === pager.windowStart + pager.maxVisibleDots - 1 && (pager.windowStart + pager.maxVisibleDots) < pager.pagesModel.length

                        objectName: "ccPagerDot_" + modelData.id
                        anchors.verticalCenter: parent ? parent.verticalCenter : undefined
                        width: pager.hoverExpanded
                            ? pager.expandedItemSize
                            : (isCurrent ? pager.activeDotWidth : pager.dotSize)
                        height: pager.hoverExpanded ? pager.expandedItemSize : pager.dotSize
                        radius: height / 2
                        scale: (!pager.hoverExpanded && !inWindow)
                            ? 0.45
                            : (pager.hoverExpanded ? (dotHover.hovered ? 1.24 : (isCurrent ? 1.08 : 1.0)) : ((isLeadingPeek || isTrailingPeek) ? 0.72 : 1.0))
                        opacity: !inWindow ? 0.0 : ((isLeadingPeek || isTrailingPeek) ? 0.56 : 1.0)
                        color: pager.hoverExpanded
                            ? "transparent"
                            : (isCurrent ? Style.gold : (isOngoing ? "#c8f0c36d" : (dotHover.hovered ? "#90ffffff" : "#44ffffff")))
                        border.width: 0
                        border.color: "transparent"

                        Behavior on width {
                            enabled: !pager.reducedMotion
                            NumberAnimation { duration: 195; easing.type: Easing.OutCubic }
                        }
                        Behavior on height {
                            enabled: !pager.reducedMotion
                            NumberAnimation { duration: 185; easing.type: Easing.OutCubic }
                        }
                        Behavior on scale {
                            enabled: !pager.reducedMotion
                            NumberAnimation { duration: 170; easing.type: Easing.OutCubic }
                        }
                        Behavior on opacity {
                            enabled: !pager.reducedMotion
                            NumberAnimation { duration: 165; easing.type: Easing.OutCubic }
                        }
                        Behavior on color {
                            enabled: !pager.reducedMotion
                            ColorAnimation { duration: 130 }
                        }

                        IslandIcon {
                            anchors.centerIn: parent
                            width: 14
                            height: 14
                            visible: pager.hoverExpanded
                            opacity: pager.hoverExpanded ? 1.0 : 0.0
                            iconName: String(dotPill.modelData.icon || "sparkles")
                            tint: dotPill.isCurrent ? "#ffffff" : (dotHover.hovered ? Style.gold : (dotPill.isOngoing ? "#8ae5a6" : "#d8ffffff"))
                        }

                        Rectangle {
                            visible: pager.hoverExpanded && dotPill.isCurrent
                            anchors.horizontalCenter: parent.horizontalCenter
                            anchors.bottom: parent.bottom
                            width: 10
                            height: 2
                            radius: 1
                            color: Style.gold
                        }

                        HoverHandler {
                            id: dotHover
                            enabled: dotPill.inWindow
                            cursorShape: Qt.PointingHandCursor
                            onHoveredChanged: {
                                if (hovered) {
                                    collapseDelay.stop();
                                    pager.hoverExpanded = true;
                                    pager.hoveredTitle = String(dotPill.modelData.title || "");
                                } else {
                                    if (pager.hoveredTitle === String(dotPill.modelData.title || "")) {
                                        pager.hoveredTitle = "";
                                    }
                                    collapseDelay.restart();
                                }
                            }
                        }

                        TapHandler {
                            enabled: dotPill.inWindow
                            onTapped: pager.navigateToEntry(dotPill.modelData, dotPill.index)
                        }
                    }
                }
            }
        }

        // Subtle separator between the dots pill and the standalone last-used tab shortcut.
        Rectangle {
            visible: pager.lastEntry !== null && !pager.hoverExpanded
            anchors.verticalCenter: parent.verticalCenter
            width: 1
            height: 10
            color: "#28ffffff"
        }

        Rectangle {
            id: lastUsedChip
            objectName: "ccLastUsedTabButton"
            visible: pager.lastEntry !== null && !pager.hoverExpanded
            anchors.verticalCenter: parent.verticalCenter
            implicitWidth: 20
            implicitHeight: 16
            width: implicitWidth
            height: implicitHeight
            radius: 8
            color: "transparent"
            border.width: 0
            border.color: "transparent"
            scale: lastMouse.containsMouse ? 1.16 : 1.0

            Behavior on scale {
                enabled: !pager.reducedMotion
                SpringAnimation { spring: 5.5; damping: 0.8 }
            }
            Behavior on color {
                enabled: !pager.reducedMotion
                ColorAnimation { duration: 130 }
            }

            IslandIcon {
                anchors.centerIn: parent
                width: 12
                height: 12
                iconName: pager.lastEntry ? String(pager.lastEntry.icon || "sparkles") : "sparkles"
                tint: lastMouse.containsMouse ? Style.gold : "#ccffffff"
            }

            MouseArea {
                id: lastMouse
                anchors.fill: parent
                anchors.margins: -3
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onEntered: if (pager.lastEntry) pager.hoveredTitle = String(pager.lastEntry.title || "")
                onExited: if (pager.lastEntry && pager.hoveredTitle === String(pager.lastEntry.title || "")) pager.hoveredTitle = ""
                onClicked: if (pager.lastEntry) pager.navigateToEntry(pager.lastEntry, 0)
            }
        }
    }

    // Floating caption label beside the dots bar so it never overlaps the CPU/RAM meters below.
    Rectangle {
        id: hoverCaptionPill
        objectName: "ccPagerHoverCaption"
        visible: pager.hoveredTitle !== "" && (pager.hoverExpanded || lastMouse.containsMouse)
        anchors.verticalCenter: outerRow.verticalCenter
        anchors.right: outerRow.left
        anchors.rightMargin: 8
        implicitWidth: hoverCaptionText.implicitWidth + 4
        implicitHeight: 18
        radius: 9
        color: "transparent"
        border.width: 0
        border.color: "transparent"
        z: 40

        Text {
            id: hoverCaptionText
            anchors.centerIn: parent
            text: pager.hoveredTitle
            textFormat: Text.PlainText
            color: "#e6ffffff"
            font.family: Style.fontText
            font.pixelSize: 11
            font.weight: Font.DemiBold
        }
    }
}
