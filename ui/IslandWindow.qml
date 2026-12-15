import QtQuick
import QtQuick.Window
import org.kde.plasma.core as PlasmaCore

PlasmaCore.Dialog {
    id: window
    required property var rootItem
    property real anchorCenter: 0
    property real anchorTop: 0
    property real lastFollowCenter: 0
    property real lastFollowTop: 0
    property bool contextAnchorGlide: false
    property var anchorGlideTimer: Timer {
        id: anchorGlideTimer
        interval: 320
        onTriggered: window.contextAnchorGlide = false
    }
    property var contextWatch: Connections {
        target: window.rootItem.contextState || null
        ignoreUnknownSignals: true
        function onFullscreenChanged() {
            if (window.visible && window.alertOnly && !window.rootItem.reduceMotion) {
                window.contextAnchorGlide = true;
                anchorGlideTimer.restart();
                Qt.callLater(window.followPill);
            }
        }
    }
    Behavior on anchorCenter { enabled: window.contextAnchorGlide && !window.rootItem.reduceMotion && window.visible && window.alertOnly; NumberAnimation { duration: 150; easing.type: Easing.OutCubic } }
    Behavior on anchorTop { enabled: window.contextAnchorGlide && !window.rootItem.reduceMotion && window.visible && window.alertOnly; NumberAnimation { duration: 150; easing.type: Easing.OutCubic } }
    // The panel pill returns during the last part of the same spring, before unmapping.
    readonly property real compactOpacity: visible ? scene.compactOpacity : 1
    property bool hadFocus: false
    property bool suppressCompact: false
    // Two hover sources: the panel pill (main.hoverIsland) and the island surface (IslandScene). They used
    // to write one shared flag, so "enter surface" followed by a late "leave pill" left it false and the
    // island closed ~220 ms after opening, then the pill re-hovered and opened it again (open/close loop).
    property bool pillHovered: false
    property bool surfaceHovered: false
    property bool openedByHover: false
    property bool hoverEnteredSurface: false
    readonly property bool pointerInside: pillHovered || surfaceHovered
    // When a notification banner is detached below the Discord/media pill, hovering the separate top pill must
    // neither hover-expand nor slam-close the notification card underneath.
    readonly property bool alertPointerInside: detachedAlert ? surfaceHovered : pointerInside
    // Hover may open the island only after the pointer has left both sources once since the last close,
    // so a close (Esc, Meta+V, header swipe) under a resting cursor is not undone by the pill 90 ms later.
    property bool hoverArmed: true
    // Short guard after (re)presenting the island: the remap and the still-growing surface produce leave /
    // deactivate events that must not close it. A close they asked for is replayed when the guard ends.
    property bool settling: false
    // Separate deferred closes: a pointer leave is replayed only if the pointer is still outside, a window
    // deactivate only if the window is still inactive.
    property bool closeDeferredLeave: false
    property bool closeDeferredDeactivate: false
    property bool detachedAlert: false
    property bool remapping: false
    property bool handoffClosingReady: false
    property bool pendingAlertPresent: false
    readonly property bool handoffOpeningReady: visible && !detachedAlert && presentFrame.running
    property bool alertOnly: false
    property bool indicatorOnly: false
    property bool alertExpanded: false
    property double alertExpandGuardUntil: 0
    property bool alertExpandedSawPointer: false
    property bool alertReplying: scene ? scene.alertReplying === true : false
    property bool alertWebPreview: scene ? scene.alertWebPreview === true : false
    onAlertWebPreviewChanged: {
        if (alertWebPreview && visible && alertOnly) {
            alertExpanded = true;
            alertLeaveDelay.stop();
            if (rootItem && typeof rootItem.holdAlert === "function") rootItem.holdAlert();
        } else if (!alertWebPreview && visible && alertOnly && !pointerInside) {
            alertLeaveDelay.interval = 90;
            alertLeaveDelay.restart();
        }
    }
    readonly property bool passive: alertOnly || indicatorOnly
    readonly property rect screenBoundsRect: {
        if (rootItem && rootItem.contextState && rootItem.contextState.outputValid && rootItem.contextState.outputRect.width > 0)
            return rootItem.contextState.outputRect;
        return Qt.rect(Screen.virtualX, Screen.virtualY, Screen.width, Screen.height);
    }
    readonly property bool alertPreferLeft: {
        if (!rootItem || rootItem.gameContextActive !== true || Number(rootItem.gestureStage || 0) >= 2) return false;
        const outR = screenBoundsRect;
        const overlayRect = rootItem.closedPillScreenRect;
        const scale = Number(rootItem.islandScale) || 1;
        const pillW = (overlayRect && overlayRect.width > 0) ? overlayRect.width : (rootItem.compactWidth * scale);
        if ((!rootItem.contextState || !rootItem.contextState.outputValid) && (outR.width < 960 || anchorCenter < outR.x || anchorCenter > outR.x + outR.width))
            return false;
        const rightRoom = (outR.x + outR.width) - (anchorCenter + pillW / 2) - 14;
        const leftRoom = (anchorCenter - pillW / 2) - outR.x - 14;
        return rightRoom < (320 * scale + 8) && leftRoom > rightRoom;
    }
    // Only keyboard-driven opens (Meta -> HOME/search), text-input tabs (AI=5, Tools=6, Launcher=9),
    // or active inline notification reply request an AppletPopup that accepts keyboard focus.
    // Notifications panel (tab 1) also stays open until focus loss / clicking outside rather than closing on pointer leave.
    readonly property bool clickOutsideOnly: !passive && rootItem.activeTab === 1
    readonly property bool wantsKeyboard: (!passive && (rootItem.metaOpened === true || rootItem.gestureOpened === true || rootItem.activeTab === 1 || rootItem.activeTab === 5 || rootItem.activeTab === 6 || rootItem.activeTab === 9)) || (alertOnly && (alertReplying || alertWebPreview))
    // True while the full island is open (or opening); false while it is closing or hidden.
    readonly property bool islandOpen: visible && !passive && scene.opened
    // Chat gets a 3 s pointer-leave grace only. Focus loss always closes the UI;
    // the assistant backend and loaded chat page remain alive, preserving stream/draft/history.
    readonly property bool lingering: !passive && rootItem.activeTab === 5
    readonly property int lingerDelay: 3000
    title: "Efon Dynamic Island"
    visible: false
    backgroundHints: PlasmaCore.Dialog.NoBackground
    location: PlasmaCore.Types.Floating
    type: wantsKeyboard ? PlasmaCore.Dialog.AppletPopup : (passive || (rootItem.contextState && rootItem.contextState.fullscreen)) ? PlasmaCore.Dialog.CriticalNotification : PlasmaCore.Dialog.Notification
    flags: Qt.Tool | Qt.FramelessWindowHint | (wantsKeyboard ? 0 : Qt.WindowDoesNotAcceptFocus)
    hideOnWindowDeactivate: false
    onWantsKeyboardChanged: {
        if (!visible || (passive && !alertOnly) || remapping) return;
        // Never unmap/remap the dialog mid-session when moving from keyboard-enabled tabs/gestures
        // to browse tabs (e.g. Weather), as unmapping causes close/reopen flicker and hover drops.
        if (!wantsKeyboard && (scene.opened || presentFrame.running)) return;
        Qt.callLater(remapFocusMode);
    }
    function remapFocusMode() {
        if (!visible || (!scene.opened && !alertOnly) || (passive && !alertOnly) || remapping) return;
        remapping = true;
        const keepOpened = scene.opened;
        const keepPillHover = pillHovered;
        const keepSurfaceHover = surfaceHovered;
        const keepOpenedByHover = openedByHover;
        const keepEntered = hoverEnteredSurface;
        hadFocus = false;
        presentFrame.stop();
        visible = false;
        scene.opened = keepOpened;
        pillHovered = keepPillHover;
        surfaceHovered = keepSurfaceHover;
        openedByHover = keepOpenedByHover;
        hoverEnteredSurface = keepEntered;
        beginSettle();
        visible = true;
        remapping = false;
        if (wantsKeyboard) Qt.callLater(takeKeyboard);
    }
    x: Math.round(anchorCenter - width / 2)
    y: Math.round(anchorTop)
    onActiveChanged: {
        if (remapping) return;
        if (active) {
            hadFocus = true;
            if (wantsKeyboard && scene) {
                if (alertOnly && alertReplying && typeof scene.focusReplyInput === "function") scene.focusReplyInput();
                else if (rootItem.activeTab !== 9 || !activeFocusItem || activeFocusItem === contentItem) scene.forceActiveFocus();
            }
        } else if (hadFocus) focusLost();
    }
    onWindowDeactivated: if (!remapping && hadFocus) focusLost()
    function focusLost() {
        if (remapping || !visible || (passive && !(alertReplying || alertWebPreview))) return;
        if (!passive && Date.now() < pairedControlCenterUntilMs) return;
        if (alertReplying && scene) scene.alertReplying = false;
        if (alertWebPreview && scene && typeof scene.closeAlertWebPreview === "function") scene.closeAlertWebPreview();
        closeIsland();
    }
    mainItem: IslandScene {
        id: scene
        rootItem: window.rootItem
        detachedAlert: window.detachedAlert
        alertOnly: window.alertOnly
        indicatorOnly: window.indicatorOnly
        alertExpanded: window.alertExpanded
        preferLeftAlert: window.alertPreferLeft
        nativeGlass: materialLoader.item ? materialLoader.item.blurAvailable : false
        onCollapsed: {
            // A present or Wayland remap is pending (closeIsland stops presentFrame first), so ignore stale collapses.
            if (presentFrame.running || window.pendingAlertPresent || window.remapping) return;
            const wasDetached = window.detachedAlert;
            if (window.alertOnly) {
                if (typeof window.rootItem.markAlertIdsRead === "function") {
                    const ids = (window.rootItem.alertStackIds && window.rootItem.alertStackIds.length)
                        ? window.rootItem.alertStackIds
                        : (window.rootItem.alertId ? [window.rootItem.alertId] : []);
                    window.rootItem.markAlertIdsRead(ids);
                }
                if (typeof window.rootItem.clearAlertState === "function") window.rootItem.clearAlertState();
                else window.rootItem.hasAlert = false;
                if (window.rootItem.alertIsPrivate !== undefined) window.rootItem.alertIsPrivate = false;
                window.alertExpanded = false;
                window.alertExpandGuardUntil = 0;
                window.alertExpandedSawPointer = false;
                window.alertLeaveTimer.stop();
                window.alertOnly = false;
            }
            if (!wasDetached && !presentFrame.running && !window.rootItem.reduceMotion && window.rootItem.mediaOverlayVisible === true) {
                // Keep the collapsed pill surface mapped solidly until MediaContextWindow commits its 1.0 buffer & mask.
                window.handoffClosingReady = true;
                unmapDelay.restart();
                return;
            }
            window.finishCloseHandoff();
        }
        onCloseRequested: window.closeIsland()
        onExpandAlertRequested: window.expandAlert()
        onPointerChanged: inside => window.surfacePointerChanged(inside)
    }
    property var unmapTimer: Timer {
        id: unmapDelay
        interval: 36
        repeat: false
        onTriggered: window.finishCloseHandoff()
    }
    property var alertRemapTimer: Timer {
        id: deferredAlertPresent
        interval: 1
        repeat: false
        onTriggered: {
            if (window.pendingAlertPresent) {
                window.pendingAlertPresent = false;
                window.presentAlert();
            }
        }
    }
    property var closeWatchdogTimer: Timer {
        id: closeWatchdog
        interval: 680
        repeat: false
        onTriggered: {
            if (window.visible && !scene.opened && !presentFrame.running && !window.pendingAlertPresent && !window.remapping && !window.handoffClosingReady && !unmapDelay.running) {
                scene.collapsed();
            }
        }
    }
    function finishCloseHandoff() {
        closeWatchdog.stop();
        closeWatchdog.stop();
        unmapDelay.stop();
        deferredAlertPresent.stop();
        pendingAlertPresent = false;
        handoffClosingReady = false;
        indicatorOnly = false;
        visible = false;
        hadFocus = false;
        detachedAlert = false;
        hoverArmed = !pointerInside;
    }
    property var material: Loader {
        id: materialLoader
        source: Qt.resolvedUrl("NativeGlass.qml")
        onLoaded: {
            item.targetWindow = window;
            item.surfaceRect = Qt.binding(function() { return scene.surfaceRect; });
            item.radius = Qt.binding(function() { return scene.sideGameAlert ? 0 : Math.min(scene.surfaceRect.height / 2, scene.surfaceRadius * scene.islandScale); });
            if ("topRadius" in item) item.topRadius = Qt.binding(function() { return (scene.sideGameAlert || (scene.fullIsland && scene.topEdgeAttached)) ? 0 : -1; });
            if ("secondaryRect" in item) item.secondaryRect = Qt.binding(function() { return scene.railSurfaceRect !== undefined ? scene.railSurfaceRect : Qt.rect(0, 0, 0, 0); });
            if ("secondaryRadius" in item) item.secondaryRadius = Qt.binding(function() { return scene.railRadius !== undefined ? scene.railRadius * scene.islandScale : 24; });
            item.glassEnabled = Qt.binding(function() { return window.rootItem.glassEnabled && scene.fullIsland && scene.phase > 0.15; });
        }
    }
    property var frameTimer: Timer {
        id: presentFrame
        interval: 16
        onTriggered: {
            scene.opened = true;
            if (window.wantsKeyboard && (!window.activeFocusItem || window.activeFocusItem === window.contentItem)) window.takeKeyboard();
        }
    }
    function directControlGuard() {
        return !!rootItem && (rootItem.pillControlHovered === true
            || (rootItem.pillControlGuardActive !== undefined ? rootItem.pillControlGuardActive === true : Number(rootItem.pillControlGuardUntilMs || 0) > Date.now()));
    }
    property var hoverTimer: Timer {
        id: hoverDelay; interval: window.rootItem.setting("hoverDelay",90)
        onTriggered: {
            if (!window.hoverArmed || (window.visible && !window.alertOnly) || (!window.alertOnly && window.rootItem.gestureMinimized === true) || window.directControlGuard()) return;
            // Hovering a notification banner expands the notification card to view full text and media;
            // during games keep it compact until clicked so accidental cursor passes do not cover the HUD.
            if (window.visible && window.alertOnly) {
                if (!window.alertPointerInside) return;
                if (window.rootItem && window.rootItem.gameContextActive === true) {
                    if (typeof window.rootItem.holdAlert === "function") window.rootItem.holdAlert();
                } else {
                    window.expandAlert();
                }
                return;
            }
            if (!window.pointerInside || (window.rootItem && window.rootItem.gameContextActive === true)) return;
            if (!window.visible && window.rootItem.setting("returnHome",true)) window.rootItem.activeTab = window.rootItem.defaultOpenTab !== undefined ? window.rootItem.defaultOpenTab : -1;
            if (window.rootItem.metaOpened !== undefined) window.rootItem.metaOpened = false;
            window.openedByHover = true;
            window.hoverEnteredSurface = false;
            window.openIsland();
        }
    }
    property var leaveTimer: Timer {
        id: leaveDelay; interval: window.lingering ? window.lingerDelay : window.rootItem.setting("closeDelay",220)
        onTriggered: { if (!window.pointerInside && Date.now() >= window.tabSwitchGuardUntilMs) window.closeIsland(); }
    }
    property var alertLeaveTimer: Timer {
        id: alertLeaveDelay; interval: 90
        onTriggered: {
            if (!window.visible || !window.alertOnly || !window.alertExpanded || window.alertReplying || window.alertWebPreview) return;
            if (!window.pointerInside && window.alertExpandedSawPointer && Date.now() >= window.alertExpandGuardUntil) {
                window.closeIsland();
            }
        }
    }
    property var suppressionTimer: Timer {
        id: suppression; interval: 1000
        onTriggered: window.suppressCompact = false
    }
    property var settleTimer: Timer {
        id: settleGuard; interval: 700
        onTriggered: {
            window.settling = false;
            const replayLeave = window.closeDeferredLeave;
            const replayDeactivate = window.closeDeferredDeactivate;
            window.closeDeferredLeave = false;
            window.closeDeferredDeactivate = false;
            if (!window.islandOpen && !(window.alertOnly && window.alertReplying)) return;
            if (replayDeactivate && window.wantsKeyboard && !window.active && Date.now() >= window.pairedControlCenterUntilMs && Date.now() >= window.tabSwitchGuardUntilMs) {
                window.closeIsland();
            } else if (replayLeave && !window.pointerInside && !window.clickOutsideOnly && Date.now() >= window.pairedControlCenterUntilMs && Date.now() >= window.tabSwitchGuardUntilMs) leaveDelay.restart();
        }
    }
    function cancelHoverOpen() {
        hoverDelay.stop();
        if (calendarGateRunning && openedByHover) {
            calendarGateRunning = false;
            openedByHover = false;
        }
    }
    function beginSettle() { closeDeferredLeave = false; closeDeferredDeactivate = false; settling = true; settleGuard.restart(); }
    function endSettle() { settleGuard.stop(); settling = false; closeDeferredLeave = false; closeDeferredDeactivate = false; }
    function pillPointerChanged(inside) { pillHovered = inside; pointerUpdated(); }
    function surfacePointerChanged(inside) { surfaceHovered = inside; if (inside) hoverEnteredSurface = true; pointerUpdated(); }
    // A hidden surface cannot be hovered; Qt may not deliver a leave when the window is unmapped.
    onVisibleChanged: if (!visible && !remapping) { surfaceHovered = false; hadFocus = false; openedByHover = false; hoverEnteredSurface = false; }
    function pointerUpdated() {
        if (alertOnly) {
            if (alertPointerInside) {
                leaveDelay.stop();
                alertLeaveDelay.stop();
                if (alertExpanded) {
                    alertExpandedSawPointer = true;
                    if (rootItem && typeof rootItem.holdAlert === "function") rootItem.holdAlert();
                }
                if (hoverArmed && !directControlGuard() && rootItem.setting("hoverEnabled", true)) hoverDelay.restart();
                return;
            }
            hoverArmed = true;
            cancelHoverOpen();
            if (!visible) return;
            if (settling) { closeDeferredLeave = true; return; }
            if (alertExpanded) {
                if (alertReplying || alertWebPreview) return;
                if (alertExpandGuardUntil > 0) {
                    const remain = alertExpandGuardUntil - Date.now();
                    if (remain > 0) {
                        if (alertExpandedSawPointer) {
                            alertLeaveDelay.interval = Math.max(90, Math.round(remain + 40));
                            alertLeaveDelay.restart();
                        }
                        return;
                    }
                    if (!alertExpandedSawPointer) return;
                }
                alertLeaveDelay.interval = 90;
                alertLeaveDelay.restart();
                return;
            }
            if (rootItem.hasAlert && typeof rootItem.releaseAlert === "function") rootItem.releaseAlert();
            return;
        }
        if (pointerInside) {
            leaveDelay.stop();
            alertLeaveDelay.stop();
            if (hoverArmed && !visible && rootItem.gestureMinimized !== true && rootItem.gameContextActive !== true && !directControlGuard() && rootItem.setting("hoverEnabled",true)) hoverDelay.restart();
            return;
        }
        if (openedByHover && !hoverEnteredSurface && visible && !passive) return;
        hoverArmed = true;
        cancelHoverOpen();
        if (!visible) return;
        if (settling) { closeDeferredLeave = true; return; }
        if (indicatorOnly && rootItem.indicatorActive) return;
        if (clickOutsideOnly) return;
        if (Date.now() < tabSwitchGuardUntilMs) return;
        leaveDelay.restart();
    }
    // Centre of the panel capsule and the top of its body, in screen coordinates (null without a pill).
    function pillPoint() {
        const overlayRect = rootItem.closedPillScreenRect;
        if (overlayRect && overlayRect.width > 0 && overlayRect.height > 0) {
            return Qt.point(overlayRect.x + overlayRect.width / 2, overlayRect.y);
        }
        if (rootItem.contextState && rootItem.contextState.fullscreen && rootItem.contextState.outputValid) {
            const r = rootItem.contextState.outputRect;
            const fsTop = rootItem.gameContextActive === true ? 0
                : (rootItem.pillScreenTop !== undefined && Number(rootItem.pillScreenTop) >= 0 && Number(rootItem.pillScreenTop) <= 14 ? Number(rootItem.pillScreenTop) : 8);
            return Qt.point(r.x + r.width / 2, r.y + fsTop);
        }
        const compact = rootItem.compactRepresentationItem;
        if (!compact) return null;
        if (typeof compact.bodyGlobalRect === "function") {
            const rect = compact.bodyGlobalRect();
            return Qt.point(rect.x + rect.width / 2, rect.y);
        }
        return compact.mapToGlobal(compact.width / 2, (compact.height - rootItem.compactHeight) / 2);
    }
    // A banner sits exactly over the pill (no islandOffsetX: that moves only the opened island). The pill may
    // still be moving when the banner appears (its width springs to the banner width, and the panel lays the
    // applet out again), so the banner follows it for as long as it is up.
    function followPill() {
        const point = pillPoint();
        if (!point || !alertOnly || !visible) return;
        const wantDetached = rootItem.detachedPassive !== undefined
            ? rootItem.detachedPassive === true
            : (rootItem.isPlaying === true || rootItem.gameContextActive === true || rootItem.gestureMinimized === true || rootItem.meetingContextActive === true);
        if (!detachedAlert && wantDetached && rootItem.gameContextActive !== true && !alertReplying) {
            presentAlert();
            return;
        }
        if (rootItem.contextState && rootItem.contextState.fullscreen && !wantDetached && detachedAlert) {
            detachedAlert = false;
            presentAlert();
            return;
        }
        if (Math.abs(point.x - lastFollowCenter) > 1.5) { lastFollowCenter = point.x; anchorCenter = point.x; }
        const stageHidden = Number(rootItem.gestureStage || 0) >= 2;
        const sideGame = rootItem.gameContextActive === true && !stageHidden;
        const overlayRect = rootItem.closedPillScreenRect;
        const pillH = (overlayRect && overlayRect.height > 0) ? overlayRect.height : rootItem.compactHeight;
        const top = stageHidden ? Math.max(8, point.y) : (sideGame ? point.y : point.y + (detachedAlert ? pillH + 6 : 0));
        if (Math.abs(top - lastFollowTop) > 1.5) { lastFollowTop = top; anchorTop = top; }
    }
    property var followTimer: Timer {
        interval: 40; repeat: true
        running: window.alertOnly && window.visible
        onTriggered: window.followPill()
    }
    function presentAlert() {
        closeWatchdog.stop();
        if (handoffClosingReady) finishCloseHandoff();
        if (visible && !passive && (scene.opened || presentFrame.running)) return;
        unmapDelay.stop();
        handoffClosingReady = false;
        deferredAlertPresent.stop();
        pendingAlertPresent = false;
        cancelHoverOpen();
        suppression.stop(); suppressCompact = false;
        contextAnchorGlide = false; anchorGlideTimer.stop();
        const wasVisible = visible;
        const wasAlertOnly = alertOnly;
        const wasDetached = detachedAlert;
        const prevAnchorTop = anchorTop;
        const nextDetached = rootItem.detachedPassive !== undefined
            ? rootItem.detachedPassive === true
            : (rootItem.isPlaying === true || rootItem.gameContextActive === true || rootItem.gestureMinimized === true || rootItem.meetingContextActive === true);
        // Set alert mode & type flags BEFORE sizing/positioning so Dialog updates cleanly prior to mapping.
        detachedAlert = nextDetached;
        const point = pillPoint();
        const nextCenter = point ? point.x : Screen.virtualX + Screen.width / 2 + rootItem.setting("islandOffsetX",0);
        const stageHidden = Number(rootItem.gestureStage || 0) >= 2;
        const sideGame = rootItem.gameContextActive === true && !stageHidden;
        const overlayRect = rootItem.closedPillScreenRect;
        const pillH = (overlayRect && overlayRect.height > 0) ? overlayRect.height : rootItem.compactHeight;
        const nextTop = point
            ? (stageHidden ? Math.max(8, point.y) : (sideGame ? point.y : point.y + (nextDetached ? pillH + 6 : 0)))
            : Screen.virtualY + rootItem.setting("passiveTopInset",8);
        lastFollowCenter = nextCenter;
        lastFollowTop = nextTop;
        const keepExpanded = wasVisible && wasAlertOnly && alertExpanded && alertPointerInside && !(rootItem && rootItem.gameContextActive === true);
        if (!keepExpanded) {
            alertExpanded = false;
            alertExpandGuardUntil = 0;
            alertExpandedSawPointer = false;
            alertLeaveDelay.stop();
        }
        // Only tear down and remap on Wayland when switching window role/attachment or jumping Y far away;
        // do not read window.y on Wayland since QWindow::y() is often 0 and would flicker every notification update.
        const needsWaylandRemap = wasVisible && (!wasAlertOnly || wasDetached !== nextDetached || Math.abs(Math.round(prevAnchorTop) - Math.round(nextTop)) > 12);
        alertOnly = true; indicatorOnly = false;
        anchorCenter = nextCenter;
        anchorTop = nextTop;
        scene.reserveForAlert();
        if (needsWaylandRemap) {
            remapping = true;
            presentFrame.stop();
            scene.opened = false;
            visible = false;
            remapping = false;
            pendingAlertPresent = true;
            deferredAlertPresent.restart();
            return;
        }
        if (!wasVisible) {
            scene.opened = false;
            visible = true;
            presentFrame.restart();
        } else if (!scene.opened && !presentFrame.running) {
            presentFrame.restart();
        }
        // A new arrival under a resting pointer must expand only this notification.
        hoverArmed = true;
        pointerUpdated();
    }
    function presentIndicator() {
        if (handoffClosingReady) finishCloseHandoff();
        if(visible && !passive)return;
        closeWatchdog.stop();
        unmapDelay.stop();
        handoffClosingReady = false;
        deferredAlertPresent.stop();
        pendingAlertPresent = false;
        const alreadyIndicator=visible && indicatorOnly;
        // Not used by main.qml any more (volume and brightness show inside the closed pill); kept for the tests and
        // aligned to the pill like a banner.
        const point=pillPoint();
        detachedAlert = false;
        anchorCenter=point?point.x:Screen.virtualX+Screen.width/2+rootItem.setting("islandOffsetX",0);anchorTop=point?point.y:Screen.virtualY+rootItem.setting("passiveTopInset",10);
        alertExpanded=false;
        scene.reserveForIndicator();
        indicatorOnly=true;alertOnly=false;
        if(!alreadyIndicator){scene.opened=false;visible=true;presentFrame.restart();}
    }
    function endIndicator(){if(indicatorOnly)closeIsland();}
    property double tabSwitchGuardUntilMs: 0
    function beginTabSwitchGuard(durationMs) {
        tabSwitchGuardUntilMs = Math.max(tabSwitchGuardUntilMs, Date.now() + (Number(durationMs) || 950));
        leaveDelay.stop();
        if (settling) closeDeferredLeave = false;
    }
    function expandAlert() {
        if (!visible || !alertOnly) return;
        alertLeaveDelay.stop();
        alertExpandGuardUntil = Date.now() + 360;
        alertExpandedSawPointer = alertPointerInside;
        alertExpanded = true;
        if (rootItem) {
            if (typeof rootItem.markCurrentAlertRead === "function") rootItem.markCurrentAlertRead();
            if (alertPointerInside && typeof rootItem.holdAlert === "function") rootItem.holdAlert();
            else if (typeof rootItem.releaseAlert === "function") rootItem.releaseAlert();
        }
    }
    function endAlert() {
        if (alertOnly && !alertPointerInside && !alertReplying) {
            rootItem.hasAlert = false;
            alertExpanded = false;
            closeIsland();
        }
    }
    property bool calendarGateRunning: false
    property double pairedControlCenterUntilMs: 0
    function beginPairedControlCenterGuard(durationMs) {
        pairedControlCenterUntilMs = Math.max(pairedControlCenterUntilMs, Date.now() + (Number(durationMs) || 1800));
    }
    property var calendarGateWatch: Connections {
        target: window.rootItem
        ignoreUnknownSignals: true
        function onCalendarSatelliteVisibleChanged() {
            if (window.calendarGateRunning && window.rootItem.calendarSatelliteVisible === false) {
                // Keep the fade gate active until the popup takes ownership of the surface.
                Qt.callLater(window.finishCalendarGate);
            }
        }
    }
    function finishCalendarGate() {
        if (calendarGateRunning && rootItem.calendarSatelliteVisible === false) openIsland();
    }
    function openIsland() {
        // Pointer opens wait for the drawn capsule; keyboard and gesture actions stay immediate.
        if (rootItem.metaOpened !== true && rootItem.gestureOpened !== true
                && (!visible || (passive && detachedAlert))
                && rootItem.calendarSatelliteVisible === true && !rootItem.reduceMotion) {
            calendarGateRunning = true;
            return;
        }

        closeWatchdog.stop();
        unmapDelay.stop();
        handoffClosingReady = false;
        deferredAlertPresent.stop();
        pendingAlertPresent = false;
        suppression.stop(); suppressCompact = false;
        leaveDelay.stop(); hoverDelay.stop();
        // Already the full island (open, or closing): just (re)open in place.
        if (visible && !passive) { calendarGateRunning = false; scene.opened = true; if (window.wantsKeyboard) Qt.callLater(window.takeKeyboard); return; }
        const isFS = !!(rootItem.contextState && rootItem.contextState.fullscreen && rootItem.contextState.outputValid);
        const overlayRect = rootItem.closedPillScreenRect;
        let point = null;
        if (overlayRect && overlayRect.width > 0 && overlayRect.height > 0) {
            point = Qt.point(overlayRect.x + overlayRect.width / 2, overlayRect.y);
        } else if (isFS) {
            const r = rootItem.contextState.outputRect;
            const fsTop = rootItem.gameContextActive === true ? 0
                : (rootItem.pillScreenTop !== undefined && Number(rootItem.pillScreenTop) >= 0 && Number(rootItem.pillScreenTop) <= 14 ? Number(rootItem.pillScreenTop) : 8);
            point = Qt.point(r.x + r.width / 2, r.y + fsTop);
        } else {
            const compact = rootItem.compactRepresentationItem;
            if (!compact) { calendarGateRunning = false; return; }
            if (typeof compact.bodyGlobalRect === "function") {
                const rect = compact.bodyGlobalRect();
                point = Qt.point(rect.x + rect.width / 2, rect.y);
            } else point = compact.mapToGlobal(compact.width / 2, (compact.height - rootItem.compactHeight) / 2);
        }
        // A Meta-opened compact/hidden notch lives at the screen edge, not at the normal panel pill.
        if (rootItem.restoreGestureStage > 0) {
            const screenTop = rootItem.contextState && rootItem.contextState.outputValid ? rootItem.contextState.outputRect.y : Screen.virtualY;
            point = Qt.point(point.x, screenTop);
        }
        // A passive banner is a Notification-type, no-focus window anchored at passiveTopInset. Turning it
        // into the island in place changed type and flags on a mapped window (KWin remaps it: spurious
        // leave/deactivate -> close -> re-hover -> open loop) and kept the banner's anchor and reserve size
        // (the clipped "Bildirimler" header). Unmap it first, then present the island fresh from the pill.
        remapping = true;
        if (visible) { presentFrame.stop(); visible = false; }
        detachedAlert = false; alertOnly = false; indicatorOnly = false; alertExpanded = false;
        if (typeof rootItem.clearAlertState === "function") rootItem.clearAlertState();
        else rootItem.hasAlert = false;
        if (rootItem.alertIsPrivate !== undefined) rootItem.alertIsPrivate = false;
        anchorCenter = point.x + rootItem.setting("islandOffsetX",0);
        // Opened island keeps the exact same top edge and position as the closed pill.
        anchorTop = Math.round(point.y);
        scene.pillInset = 0;
        scene.openInset = 0;
        scene.reserveForIsland();
        scene.opened = false;
        beginSettle();
        visible = true;
        remapping = false;
        calendarGateRunning = false;
        presentFrame.restart();
    }
    // Keyboard-driven open (Meta -> app search): ask the compositor for keyboard focus as well. KWin normally
    // focuses an AppletPopup when it maps; this is only a request, a passive banner never asks.
    function takeKeyboard() {
        if (!window.visible || !window.wantsKeyboard) return;
        window.requestActivate();
        if (window.alertOnly && window.alertReplying && scene && typeof scene.focusReplyInput === "function") {
            scene.focusReplyInput();
            return;
        }
        // Keep focus on LauncherView's field once loaded & enabled; capture in scene beforehand.
        if (!window.activeFocusItem || window.activeFocusItem === window.contentItem || window.activeFocusItem === scene || rootItem.activeTab !== 9 || !scene.opened) {
            scene.forceActiveFocus();
        }
    }
    function closeIsland() {
        calendarGateRunning = false;
        deferredAlertPresent.stop();
        pendingAlertPresent = false;
        if (handoffClosingReady) return;
        closeWatchdog.stop();
        unmapDelay.stop();
        handoffClosingReady = false;
        if (typeof rootItem.restoreClosedMode === "function") rootItem.restoreClosedMode();
        if (typeof rootItem.clearNotifWebPreview === "function" && rootItem.notifWebPreviewUrl) rootItem.clearNotifWebPreview();
        if (alertOnly) {
            if (scene && scene.alertWebPreview && typeof scene.closeAlertWebPreview === "function") scene.closeAlertWebPreview();
            if (typeof rootItem.holdAlert === "function") rootItem.holdAlert();
            rootItem.hasAlert = false;
        }
        presentFrame.stop(); hoverDelay.stop(); leaveDelay.stop(); alertLeaveDelay.stop(); endSettle();
        hoverArmed = !pointerInside;
        alertExpandGuardUntil = 0;
        alertExpandedSawPointer = false;
        suppressCompact = false;
        scene.opened = false;
        if (scene.reveal < 0.002) {
            if (alertOnly) {
                if (typeof rootItem.markAlertIdsRead === "function") {
                    const ids = (rootItem.alertStackIds && rootItem.alertStackIds.length)
                        ? rootItem.alertStackIds
                        : (rootItem.alertId ? [rootItem.alertId] : []);
                    rootItem.markAlertIdsRead(ids);
                }
                if (typeof rootItem.clearAlertState === "function") rootItem.clearAlertState();
                alertExpanded = false;
                alertOnly = false;
            }
            indicatorOnly = false;
            detachedAlert = false;
            visible = false;
        } else {
            closeWatchdog.restart();
        }
    }
    function toggle() {
        // A passive banner (alert / indicator) also has scene.opened; treat it as not open so toggle opens
        // the island instead of only closing the banner.
        if (visible && !passive && scene.opened) closeIsland();
        else {
            if (rootItem.setting("returnHome",true)) rootItem.activeTab = rootItem.defaultOpenTab !== undefined ? rootItem.defaultOpenTab : -1;
            openIsland();
        }
    }
}
