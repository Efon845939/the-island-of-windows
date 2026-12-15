// SPDX-License-Identifier: GPL-3.0-or-later
import QtQuick
import org.kde.plasma.core as PlasmaCore
import "IslandStyle.js" as Style

PlasmaCore.Dialog {
    id: satellite
    required property var rootItem
    required property var agenda
    property rect anchorRect: Qt.rect(0, 0, 0, 0)
    property rect displayRect: Qt.rect(0, 0, 0, 0)
    property bool anchorReady: false
    property rect settledAnchorRect: Qt.rect(0, 0, 0, 0)
    property rect settledDisplayRect: Qt.rect(0, 0, 0, 0)
    property bool hasSettledAnchor: false
    readonly property bool followAnchor: anchorReady && rootItem.gestureStage === 0
        && (!rootItem.contextState.fullscreen || rootItem.gameContextActive === true)
    function syncSettledAnchor() {
        if (!followAnchor || anchorRect.width <= 0 || anchorRect.height <= 0 || displayRect.width <= 0 || displayRect.height <= 0) return;
        settledAnchorRect = anchorRect;
        settledDisplayRect = displayRect;
        hasSettledAnchor = true;
    }
    onFollowAnchorChanged: syncSettledAnchor()
    onAnchorRectChanged: syncSettledAnchor()
    onDisplayRectChanged: syncSettledAnchor()
    readonly property rect effAnchor: (followAnchor || !hasSettledAnchor) && anchorRect.width > 0 && anchorRect.height > 0 ? anchorRect : settledAnchorRect
    readonly property rect effDisplay: (followAnchor || !hasSettledAnchor) && displayRect.width > 0 && displayRect.height > 0 ? displayRect : settledDisplayRect
    readonly property real gap: 10
    readonly property real rightSpace: effDisplay.x + effDisplay.width - (effAnchor.x + effAnchor.width) - gap - 8
    readonly property real leftSpace: effAnchor.x - effDisplay.x - gap - 8
    readonly property bool showTitle: agenda.showDetails !== false
    readonly property real compactContentWidth: Math.max(88, Math.min(136, compactCountdownText.implicitWidth + 42))
    readonly property real desiredWidth: showTitle ? (rootItem.gameCompactMediaMode === true ? 138 : 168) : compactContentWidth
    readonly property bool placeRight: rightSpace >= desiredWidth || rightSpace >= leftSpace
    readonly property real availableSpace: placeRight ? rightSpace : leftSpace
    readonly property real minSpace: Math.min(150, desiredWidth)
    readonly property real capsuleWidth: Math.max(1, Math.min(desiredWidth, availableSpace))
    readonly property real capsuleHeight: rootItem.gameContextActive === true ? effAnchor.height : Math.max(28, Math.min(34, effAnchor.height - 4))
    readonly property bool popupBlocked: rootItem.calendarBlockedByPopup !== undefined
        ? rootItem.calendarBlockedByPopup === true
        : (rootItem.islandVisible === true || rootItem.hasAlert === true)
    readonly property bool surfaceBlocked: rootItem.calendarBlockedByPopup !== undefined
        ? rootItem.calendarBlockedByPopup === true
        : rootItem.islandVisible === true
    readonly property bool permitted: anchorReady && agenda.hasEvent && availableSpace >= minSpace && effAnchor.height >= 30
        && rootItem.setting("showUpcomingIsland", true) && rootItem.gestureStage === 0 && rootItem.gestureMinimized !== true
        && !popupBlocked && rootItem.calendarPopupOpening !== true
        && (!rootItem.contextState.fullscreen || rootItem.gameContextActive === true)
    property real presence: 0
    property var animTimer: NumberAnimation {
        id: presenceAnim
        target: satellite
        property: "presence"
    }
    function syncPresence() {
        presenceAnim.stop();
        if (rootItem.reduceMotion) {
            presence = permitted ? 1 : 0;
            return;
        }
        presenceAnim.easing.type = permitted ? Easing.OutCubic : Easing.InOutQuad;
        presenceAnim.duration = permitted ? 225 : 155;
        presenceAnim.to = permitted ? 1 : 0;
        presenceAnim.start();
    }
    onPermittedChanged: syncPresence()
    property var motionWatch: Connections {
        target: satellite.rootItem
        function onReduceMotionChanged() { satellite.syncPresence(); }
    }
    Component.onCompleted: {
        syncSettledAnchor();
        presence = permitted ? 1 : 0;
    }
    readonly property real easedPresence: Math.max(0, Math.min(1, presence))
    title: "Efon Calendar Satellite"
    backgroundHints: PlasmaCore.Dialog.NoBackground
    location: PlasmaCore.Types.Floating
    type: PlasmaCore.Dialog.CriticalNotification
    flags: Qt.Tool | Qt.FramelessWindowHint | Qt.WindowDoesNotAcceptFocus
    outputOnly: false
    hideOnWindowDeactivate: false
    visible: easedPresence > 0.01 && (anchorReady || hasSettledAnchor) && availableSpace >= minSpace && !surfaceBlocked
    opacity: 1
    // Fixed-origin transparent Wayland canvas: KWin Wayland ignores live top-level Dialog.x/y changes while mapped,
    // so we move capsuleSlot inside a static centered strip and mask input strictly to the visible capsule.
    readonly property real canvasWidth: Math.max(1, effDisplay.width)
    readonly property real canvasHeight: 64
    readonly property real targetX: Math.round(placeRight ? effAnchor.x + effAnchor.width + gap : effAnchor.x - gap - capsuleWidth)
    readonly property real targetY: rootItem.gameContextActive === true ? Math.round(effAnchor.y) : Math.round(effAnchor.y + (effAnchor.height - capsuleHeight) / 2)
    x: effDisplay.width > 0 ? Math.round(effDisplay.x + (effDisplay.width - canvasWidth) / 2) : 0
    y: effDisplay.height > 0 ? Math.round(effDisplay.y) : 0
    // Match the clipped, scaled capsule while it grows. A fading capsule has no input.
    readonly property rect capsuleInputRect: {
        if (!permitted || easedPresence <= 0.01) return Qt.rect(-1, -1, 0, 0);
        const scale = surface.scale;
        const startX = surface.x + (placeRight ? 0 : surface.width * (1 - scale));
        const startY = surface.y + surface.height * (1 - scale) / 2;
        const left = Math.max(0, startX);
        const top = Math.max(0, startY);
        const right = Math.min(capsuleSlot.width, startX + surface.width * scale);
        const bottom = Math.min(capsuleSlot.height, startY + surface.height * scale);
        return Qt.rect(capsuleSlot.x + left, capsuleSlot.y + top, Math.max(0, right - left), Math.max(0, bottom - top));
    }
    readonly property bool capsuleHovered: capsuleHover.hovered && permitted
    function showEvent() { if (permitted) rootItem.openCalendarEvent(agenda.event); }
    mainItem: Item {
        width: satellite.canvasWidth
        height: satellite.canvasHeight
        Loader {
            active: satellite.visible
            source: Qt.resolvedUrl("NativeGlass.qml")
            onLoaded: {
                item.targetWindow = satellite;
                item.surfaceRect = Qt.binding(function() { return satellite.capsuleInputRect; });
                item.radius = Qt.binding(function() { return surface.r * surface.scale; });
                item.glassEnabled = false;
            }
        }
        Item {
            id: capsuleSlot
            objectName: "calendarCapsuleSlot"
            x: Math.round(satellite.targetX - satellite.x)
            y: Math.round(satellite.targetY - satellite.y)
            width: satellite.capsuleWidth
            height: satellite.capsuleHeight
            clip: true
            Rectangle {
                id: surface; objectName: "calendarSatelliteSurface"
            readonly property real p: satellite.easedPresence
            readonly property real beadWidth: Math.min(parent.width, satellite.capsuleHeight)
            readonly property real widthProgress: 1 - Math.pow(1 - p, 2.2)
            width: Math.round(beadWidth + (parent.width - beadWidth) * widthProgress)
            height: parent.height
            x: satellite.placeRight ? Math.round(-8 * (1 - p)) : Math.round(parent.width - width + 8 * (1 - p))
            y: 0
            readonly property real r: Math.min(width, height) / 2
            topLeftRadius: satellite.rootItem.gameContextActive === true ? 0 : r
            topRightRadius: satellite.rootItem.gameContextActive === true ? 0 : r
            bottomLeftRadius: r
            bottomRightRadius: r
            color: satellite.rootItem.gameContextActive === true ? Qt.rgba(0, 0, 0, 0.36) : "#000000"
            antialiasing: true
            clip: true
            // Hold a solid liquid body as the droplet splits from or merges into the island edge.
            opacity: p <= 0 ? 0 : Math.min(1, 0.78 * Math.min(1, p * 2.4) + 0.22 * p)
            scale: 0.76 + 0.24 * p
            transformOrigin: satellite.placeRight ? Item.Left : Item.Right
            Item {
                width: satellite.capsuleWidth; height: satellite.capsuleHeight
                x: satellite.placeRight ? Math.round((surface.p - 1) * 10) : Math.round(surface.width - width + (1 - surface.p) * 10)
                opacity: Math.max(0, Math.min(1, (satellite.easedPresence - 0.30) / 0.70))
                IslandIcon { x: 10; anchors.verticalCenter: parent.verticalCenter; width: 14; height: 14; iconName: "calendar"; tint: Style.textSecondary }
                // 31..60 min lead window: show only the calendar icon and countdown.
                Text {
                    id: compactCountdownText
                    objectName: "upcomingEventCompactCountdown"
                    visible: !satellite.showTitle
                    x: 29
                    width: parent.width - x - 10
                    anchors.verticalCenter: parent.verticalCenter
                    text: satellite.agenda.countdown
                    textFormat: Text.PlainText
                    elide: Text.ElideRight
                    color: Style.textPrimary
                    font.family: Style.fontNumbers
                    font.pixelSize: Style.px(10.5, satellite.rootItem.setting("fontScale", 115))
                    font.weight: Font.Medium
                    font.features: ({ "tnum": 1 })
                }
                // <= 30 min left or active: reveal event title alongside countdown.
                Column {
                    visible: satellite.showTitle
                    x: 31; anchors.verticalCenter: parent.verticalCenter; width: parent.width - x - 10; spacing: 0
                    Text { objectName: "upcomingEventTitle"; visible: satellite.showTitle; width: parent.width; text: satellite.agenda.title; textFormat: Text.PlainText; elide: Text.ElideRight; color: Style.textPrimary; font.family: Style.fontText; font.pixelSize: Style.px(10.5, satellite.rootItem.setting("fontScale", 115)); font.weight: Font.Medium }
                    Text { objectName: "upcomingEventCountdown"; visible: satellite.showTitle; width: parent.width; text: satellite.agenda.countdown; textFormat: Text.PlainText; elide: Text.ElideRight; color: Style.textSecondary; font.family: Style.fontNumbers; font.pixelSize: Style.px(9, satellite.rootItem.setting("fontScale", 115)); font.features: ({ "tnum": 1 }) }
                }
            }
            HoverHandler {
                id: capsuleHover
                enabled: satellite.permitted
            }
            TapHandler { objectName: "calendarSatelliteTap"; onTapped: satellite.showEvent() }
            Accessible.role: Accessible.Button
            Accessible.onPressAction: satellite.showEvent()
            Accessible.name: satellite.agenda.title + ", " + satellite.agenda.countdown
        }
        }
    }
}
