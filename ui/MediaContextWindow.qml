// SPDX-License-Identifier: GPL-3.0-or-later
// Small output-only surface: no keyboard focus, pointer interception or reserved screen space.
import QtQuick
import QtQuick.Window
import org.kde.plasma.core as PlasmaCore
import "IslandStyle.js" as Style

PlasmaCore.Dialog {
    id: attached
    required property var rootItem
    required property var contextState
    required property var activity
    // Unknown/disconnected output: keep the panel fallback; never attach to a different monitor.
    readonly property var targetScreen: {
        const screens = Qt.application.screens;
        for (let i = 0; i < screens.length; i++)
            if (screens[i].name === (contextState.outputValid ? contextState.screenName : (fullPillOverlay ? retainedScreenName : ""))) return screens[i];
        return null;
    }
    property string retainedScreenName: ""
    property rect retainedScreenRect: Qt.rect(0, 0, 0, 0)
    function rememberScreen() {
        if (contextState.outputValid && targetScreen) {
            retainedScreenName = contextState.screenName;
            retainedScreenRect = contextState.outputRect;
        }
    }
    property var screenWatch: Connections {
        target: attached.contextState
        function onStateChanged() { Qt.callLater(attached.rememberScreen); }
    }
    // KWin briefly publishes an empty active window during focus transfer. Keep the same real output;
    // a named unknown/disconnected output still fails closed instead of falling back to another monitor.
    readonly property bool ready: !!targetScreen && (contextState.outputValid || (fullPillOverlay && retainedScreenName !== ""))
    readonly property rect screenRect: contextState.outputValid ? contextState.outputRect : retainedScreenRect
    readonly property int gestureStage: rootItem.gestureStage !== undefined ? rootItem.gestureStage : (rootItem.gestureMinimized === true ? 1 : 0)
    // True in live desktop mode (where main.qml defines gestureStage); false in legacy synthetic verify_media_activity test.
    readonly property bool fullPillOverlay: rootItem.gestureStage !== undefined
    title: "Efon Media Context"
    // Live desktop: drawn over fullscreen windows, and for the three-finger notch on the normal desktop too (the
    // panel pill cannot reach the screen edge: the panel floats a few px below it). The surface morphs with one
    // spring between the pill's measured place (rootItem.pillScreenTop) and the notch at the very top, then slides
    // up out of sight for stage 2. main.qml hides the panel pill while this window is up (mediaOverlayVisible).
    property real fullscreenT: contextState.fullscreen ? 1 : 0
    property real gameTopT: attached.fullPillOverlay && rootItem && rootItem.gameContextActive === true ? 1 : 0
    Behavior on fullscreenT { enabled: !rootItem.reduceMotion; SpringAnimation { spring: 6; damping: 0.9; epsilon: 0.001 } }
    Behavior on gameTopT { enabled: !rootItem.reduceMotion; SpringAnimation { spring: 6; damping: 0.9; epsilon: 0.001 } }
    // A single closed surface owns both desktop and fullscreen modes. No panel/window crossfade.
    readonly property real handoffOpacity: 1
    readonly property real targetWindowWidth: fullPillOverlay ? Math.max(76, Math.min(760, screenRect.width)) : (activity.hidden ? 24 : 96)
    readonly property real targetWindowX: Math.round(screenRect.x + screenRect.width / 2 - targetWindowWidth / 2)
    readonly property real targetWindowY: Math.round(screenRect.y)
    // Screen coordinates computed from target window origin rather than Wayland QWindow::x/y readback.
    readonly property rect bodyScreenRect: Qt.rect(targetWindowX + contextBody.x, targetWindowY + contextBody.y, contextBody.width, contextBody.height)
    readonly property bool pillMorphing: Math.abs(fullscreenT) > 0.02
        || Math.abs(notchT) > 0.02
        || Math.abs(hideT) > 0.02
        || Math.abs(gameTopT) > 0.02
        || Math.abs(contextBody.width - pillW) > 1.5
        || Math.abs(contextBody.height - pillH) > 1.5
        || Math.abs(pillW - rootItem.compactWidth) > 1.5
        || Math.abs(pillH - rootItem.compactHeight) > 1.5
    // Horizontal mode switches only change width; ignore them so the calendar satellite glides with the pill.
    readonly property bool calendarMorphBlocked: (rootItem && rootItem.gameContextActive === true ? false : Math.abs(fullscreenT) > 0.02)
        || Math.abs(notchT) > 0.02
        || Math.abs(hideT) > 0.02
        || Math.abs(contextBody.height - pillH) > 1.5
        || Math.abs(pillH - rootItem.compactHeight) > 1.5
    property real notchT: gestureStage >= 1 ? 1 : 0
    property real hideT: gestureStage >= 2 ? 1 : 0
    Behavior on notchT { enabled: !rootItem.reduceMotion; SpringAnimation { spring: 3.6; damping: 0.82; epsilon: 0.002 } }
    Behavior on hideT { enabled: !rootItem.reduceMotion; SpringAnimation { spring: 3.6; damping: 0.9; epsilon: 0.002 } }
    readonly property bool morphing: notchT > 0.002 && hideT < 0.998
    readonly property real pillTop: Math.max(0, Number(rootItem.pillScreenTop) || 0)
    // Size of the normal closed pill, kept while the notch is up (compactWidth/Height switch to the notch size
    // the moment the stage changes, which would make the morph start from the wrong shape).
    // Animated with VorssaintMotion so closing media glides smoothly back to idle size instead of snapping.
    property real pillW: pillMotion.currentWidth
    property real pillH: pillMotion.currentHeight
    property var pillSizeMotion: VorssaintMotion {
        id: pillMotion
        targetWidth: (attached.rootItem && attached.rootItem.gestureMinimized !== true)
            ? Number(attached.rootItem.compactWidth || 165)
            : pillMotion.targetWidth
        targetHeight: (attached.rootItem && attached.rootItem.gestureMinimized !== true)
            ? Number(attached.rootItem.compactHeight || 34)
            : pillMotion.targetHeight
        reducedMotion: !!(attached.rootItem && attached.rootItem.reduceMotion)
    }
    Component.onCompleted: { rememberScreen(); }
    visible: fullPillOverlay ? ready && hideT < 0.998
        : activity.active && ready && contextState.fullscreen && !rootItem.islandVisible
    readonly property real presentationOpacity: fullPillOverlay ? (rootItem.closedSurfaceOpacity !== undefined
        ? rootItem.closedSurfaceOpacity : (rootItem.islandVisible ? 0 : 1)) : 1
    opacity: 1
    backgroundHints: PlasmaCore.Dialog.NoBackground
    location: PlasmaCore.Types.Floating
    type: PlasmaCore.Dialog.CriticalNotification
    flags: Qt.Tool | Qt.FramelessWindowHint | Qt.WindowDoesNotAcceptFocus | (fullPillOverlay ? 0 : Qt.WindowTransparentForInput)
    outputOnly: !fullPillOverlay
    hideOnWindowDeactivate: false
    readonly property real panelCenter: rootItem.pillScreenCenter !== undefined && rootItem.pillScreenCenter > 0
        ? rootItem.pillScreenCenter : screenRect.width / 2
    readonly property real alignedPanelCenter: screenRect.width > 0 && Math.abs(panelCenter - screenRect.width / 2) <= 24
        ? screenRect.width / 2 : panelCenter
    readonly property real centerX: screenRect.width / 2 + (alignedPanelCenter - screenRect.width / 2) * (1 - Math.max(0, Math.min(1, fullscreenT)))
    x: targetWindowX
    y: targetWindowY
    property var bodyMaterial: Loader {
        active: attached.fullPillOverlay
        source: Qt.resolvedUrl("NativeGlass.qml")
        onLoaded: {
            item.targetWindow = attached;
            item.surfaceRect = Qt.binding(function() {
                if (attached.presentationOpacity <= 0.01 || contextBody.width < 1 || contextBody.height < 1)
                    return Qt.rect(-1, -1, 0, 0);
                return Qt.rect(contextBody.x, contextBody.y, contextBody.width, contextBody.height);
            });
            item.radius = Qt.binding(function() { return contextBody.topCornerRadius; });
            item.glassEnabled = false;
        }
    }
    mainItem: Rectangle {
        objectName: "mediaAttachedSurface"
        opacity: attached.presentationOpacity
        layer.enabled: attached.fullPillOverlay && opacity > 0.001 && opacity < 0.999
        readonly property real targetFsTop: (attached.pillTop > 0 && attached.pillTop <= 14) ? attached.pillTop : 8
        readonly property real baseTop: attached.pillTop + (targetFsTop - attached.pillTop) * Math.max(0, Math.min(1, attached.fullscreenT))
        readonly property real fullTop: baseTop * (1 - Math.max(0, Math.min(1, attached.gameTopT)))
        width: attached.targetWindowWidth
        height: attached.fullPillOverlay ? 180 : (activity.hidden ? 4 : 24)
        color: attached.fullPillOverlay ? "transparent" : "#050505"
        topLeftRadius: 0; topRightRadius: 0
        bottomLeftRadius: activity.hidden ? 2 : 8
        bottomRightRadius: activity.hidden ? 2 : 8
        GlassSurface {
            id: contextBody
            visible: attached.fullPillOverlay
            readonly property real t: attached.notchT
            readonly property real topEdgeT: Math.max(Math.max(0, Math.min(1, t)), Math.max(0, Math.min(1, attached.gameTopT)))
            width: Math.round(attached.pillW + (76 - attached.pillW) * t)
            height: Math.round(attached.pillH + (20 - attached.pillH) * t)
            x: Math.round((parent.width - width) / 2 + attached.centerX - attached.screenRect.width / 2)
            y: Math.round(parent.fullTop * (1 - t) - attached.hideT * (height + 4))
            radius: Math.min(height / 2, height / 2 + (8 - height / 2) * t)
            topCornerRadius: radius * (1 - topEdgeT)
            outlineEnabled: rootItem.setting("outlineEnabled", true)
            solid: true
            fillOpacity: attached.fullPillOverlay ? (1 - 0.64 * Math.max(0, Math.min(1, attached.gameTopT))) : 1
            clip: true
            HoverHandler {
                id: contextHover
                enabled: !attached.contextState.fullscreen
                onHoveredChanged: {
                    const pt = contextHover.point.position;
                    const onCtrl = typeof overlayFace.pointInMeetingControls === "function" && overlayFace.pointInMeetingControls(pt);
                    if (hovered && onCtrl && typeof rootItem.markPillControlActivity === "function") {
                        rootItem.markPillControlActivity();
                        if (typeof rootItem.hoverIsland === "function") rootItem.hoverIsland(false);
                        return;
                    }
                    const guardActive = rootItem.pillControlGuardActive !== undefined ? (rootItem.pillControlGuardActive === true) : (Number(rootItem.pillControlGuardUntilMs || 0) > Date.now());
                    const guarded = onCtrl || rootItem.pillControlHovered === true || guardActive;
                    if (typeof rootItem.hoverIsland === "function" && (!hovered || !guarded)) rootItem.hoverIsland(hovered);
                }
                onPointChanged: {
                    if (hovered && typeof overlayFace.pointInMeetingControls === "function" && overlayFace.pointInMeetingControls(contextHover.point.position)) {
                        if (typeof rootItem.markPillControlActivity === "function") rootItem.markPillControlActivity();
                        if (typeof rootItem.hoverIsland === "function") rootItem.hoverIsland(false);
                    }
                }
            }
            MouseArea {
                id: contextBgClick
                anchors.fill: parent
                z: -1
                acceptedButtons: Qt.LeftButton
                hoverEnabled: false
                enabled: rootItem.closedSurfaceInteractive !== undefined ? rootItem.closedSurfaceInteractive : !rootItem.islandVisible
                onClicked: mouse => {
                    if (typeof overlayFace.pointInMeetingControls === "function" && overlayFace.pointInMeetingControls(Qt.point(mouse.x, mouse.y))) return;
                    if (attached.gestureStage > 0 || rootItem.gestureMinimized === true) {
                        rootItem.gestureStage = 0;
                        rootItem.gestureMinimized = false;
                        return;
                    }
                    if (rootItem.setting("returnHome", true)) rootItem.activeTab = rootItem.defaultOpenTab !== undefined ? rootItem.defaultOpenTab : -1;
                    rootItem.openIsland();
                }
            }
            PillFace {
                id: overlayFace
                z: 2
                rootItem: attached.rootItem
                anchors.fill: parent
                // Body first, then content: the face is hidden while the shape morphs and returns at either end.
                // Content matches the target shape (notch clock vs. full pill), so it may only show once the surface has
                // reached that shape: never full-pill content inside a notch-sized body or the other way round.
                readonly property real settle: rootItem.gestureMinimized === true ? Math.max(0, Math.min(1, (parent.t - 0.85) / 0.15)) : Math.max(0, Math.min(1, (0.15 - parent.t) / 0.15))
                opacity: overlayFace.bodyFit * settle * settle * (3 - 2 * settle) * (1 - attached.hideT)
            }
        }
        // Wake changes only this small clock in legacy test mode, never the opened island or media controls.
        Text {
            objectName: "mediaAttachedClock"
            visible: !attached.fullPillOverlay && !activity.hidden
            anchors.centerIn: parent
            text: rootItem.shortTimeString
            color: Style.textPrimary
            font.family: Style.fontNumbers
            font.pixelSize: Style.px(9, rootItem.setting("fontScale", 115))
            font.weight: Font.DemiBold
            font.features: ({"tnum": 1})
        }
    }
}
