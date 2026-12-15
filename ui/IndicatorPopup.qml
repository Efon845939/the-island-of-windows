// SPDX-License-Identifier: GPL-3.0-or-later
// Volume / brightness / keyboard indicator: a small black capsule that slides out just below the closed pill,
// instead of the whole pill turning into the indicator. Output only: no focus, no input, no reserved space.
import QtQuick
import QtQuick.Window
import org.kde.plasma.core as PlasmaCore
import "IslandStyle.js" as Style

PlasmaCore.Dialog {
    id: popup
    required property var rootItem
    property real anchorX: 0
    property real anchorY: 0
    readonly property bool detached: rootItem.detachedPassive !== undefined
        ? rootItem.detachedPassive === true
        : (rootItem.isPlaying === true || rootItem.gameContextActive === true || rootItem.gestureMinimized === true || rootItem.meetingContextActive === true)
    // 0 = hidden (tucked cleanly below the pill), 1 = shown; snappy GPU fade+slide in a static canvas.
    property real shown: rootItem.indicatorActive && detached ? 1 : 0
    Behavior on shown { enabled: !rootItem.reduceMotion; NumberAnimation { duration: 80; easing.type: Easing.OutCubic } }
    title: "Efon Island Indicator"
    visible: shown > 0.01
    backgroundHints: PlasmaCore.Dialog.NoBackground
    location: PlasmaCore.Types.Floating
    type: PlasmaCore.Dialog.CriticalNotification
    flags: Qt.Tool | Qt.FramelessWindowHint | Qt.WindowDoesNotAcceptFocus | Qt.WindowTransparentForInput
    outputOnly: true
    hideOnWindowDeactivate: false
    x: Math.round(anchorX - width / 2)
    y: Math.round(anchorY)
    // Anchor strictly below the real rendered closed pill (overlay rect first, panel body fallback).
    function place() {
        const stageHidden = rootItem.gestureStage >= 2;
        const fs = !!(rootItem.contextState && rootItem.contextState.fullscreen && rootItem.contextState.outputValid);
        const fsRect = fs ? rootItem.contextState.outputRect : Qt.rect(0, 0, 0, 0);
        const overlayRect = rootItem.closedPillScreenRect;
        let pillRect = Qt.rect(0, 0, 0, 0);
        if (overlayRect && overlayRect.width > 0 && overlayRect.height > 0) {
            pillRect = overlayRect;
        } else if (fs) {
            pillRect = Qt.rect(fsRect.x + fsRect.width / 2 - 100, fsRect.y + 6, 200, rootItem.compactHeight);
        } else {
            const compact = rootItem.compactRepresentationItem;
            if (!compact) return;
            if (typeof compact.bodyGlobalRect === "function") {
                pillRect = compact.bodyGlobalRect();
            } else {
                const p = compact.mapToGlobal(0, (compact.height - rootItem.compactHeight) / 2 + 8);
                pillRect = Qt.rect(p.x, p.y, compact.width, rootItem.compactHeight);
            }
        }
        anchorX = pillRect.x + pillRect.width / 2;
        anchorY = stageHidden
            ? (fs ? fsRect.y + 8 : 8)
            : Math.max(8, pillRect.y + pillRect.height + 6);
    }
    Component.onCompleted: place()
    // Held in a property: a PlasmaCore.Dialog only takes the mainItem as a child.
    property var placeWatch: Connections {
        target: popup.rootItem
        function onIndicatorActiveChanged() { if (popup.rootItem.indicatorActive && popup.detached) popup.place(); }
        function onIndicatorLabelChanged() { if (popup.rootItem.indicatorActive && popup.detached) popup.place(); }
        function onIndicatorValueChanged() { if (popup.rootItem.indicatorActive && popup.detached) popup.place(); }
        function onClosedPillScreenRectChanged() { if ((popup.visible || popup.rootItem.indicatorActive) && popup.detached) popup.place(); }
    }
    mainItem: Item {
        id: container
        // Static transparent canvas prevents per-frame Wayland surface resize/reposition jitter.
        width: 460
        height: 36
        Rectangle {
            id: capsule
            objectName: "indicatorCapsule"
            readonly property string resolvedIcon: Style.resolveOsdIcon(popup.rootItem.indicatorIcon, popup.rootItem.indicatorLabel, false)
            readonly property bool iconOnly: popup.rootItem.indicatorValue < 0 && Style.isProfileOsdIcon(resolvedIcon)
            readonly property real maxTextW: 340
            readonly property real contentW: contentRow.implicitWidth + 30
            width: iconOnly ? 44 : Math.max(185, Math.min(420, Math.round(contentW)))
            Behavior on width { enabled: !popup.rootItem.reduceMotion && popup.shown > 0.08; NumberAnimation { duration: 75; easing.type: Easing.OutCubic } }
            height: 30
            anchors.horizontalCenter: parent.horizontalCenter
            radius: height / 2
            color: "#000000"
            antialiasing: true
            opacity: popup.shown
            y: 2 * popup.shown
            scale: 0.94 + 0.06 * popup.shown
            Row {
                id: contentRow
                anchors.centerIn: parent
                spacing: capsule.iconOnly ? 0 : 10
                IslandIcon {
                    anchors.verticalCenter: parent.verticalCenter
                    width: 16; height: 16
                    iconName: capsule.resolvedIcon
                    tint: Style.textPrimary
                }
                Rectangle {
                    visible: popup.rootItem.indicatorValue >= 0
                    anchors.verticalCenter: parent.verticalCenter
                    width: 130; height: 4; radius: 2
                    color: Style.trackSoft
                    Rectangle {
                        height: parent.height; radius: 2
                        color: Style.textPrimary
                        width: parent.width * Math.min(1, Math.max(0, popup.rootItem.indicatorValue / Math.max(1, popup.rootItem.indicatorMaximum)))
                        Behavior on width { enabled: !popup.rootItem.reduceMotion; NumberAnimation { duration: 55; easing.type: Easing.OutQuad } }
                    }
                }
                Text {
                    id: indicatorText
                    visible: !capsule.iconOnly
                    anchors.verticalCenter: parent.verticalCenter
                    width: popup.rootItem.indicatorValue >= 0 ? implicitWidth : Math.min(implicitWidth, capsule.maxTextW)
                    elide: Text.ElideRight
                    maximumLineCount: 1
                    text: popup.rootItem.indicatorValue >= 0 ? popup.rootItem.indicatorValue + "%" : popup.rootItem.indicatorLabel
                    textFormat: Text.PlainText
                    color: Style.textPrimary
                    font.family: popup.rootItem.indicatorValue >= 0 ? Style.fontNumbers : Style.fontText
                    font.pixelSize: Style.px(11, popup.rootItem.setting("fontScale", 115))
                    font.weight: Font.DemiBold
                    font.features: ({ "tnum": 1 })
                }
            }
        }
    }
}
