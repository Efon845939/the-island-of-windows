// SPDX-License-Identifier: GPL-3.0-or-later
// Linux adaptation of Vorssaint surface presentation; see THIRD_PARTY.md.
import QtQuick
import QtQuick.Layouts
import QtQuick.Controls as QQC2
import QtQuick.Effects
import org.kde.kirigami as Kirigami
import "VorssaintMotion.js" as Motion
import "IslandStyle.js" as Style
import "LinkText.js" as LinkText
import "ControlCenterCatalog.js" as CCCatalog
import "I18n.js" as I18n

Item {
    id: scene
    required property var rootItem
    property bool opened: false
    property bool detachedAlert: false
    property bool alertOnly: false
    property bool indicatorOnly: false
    property bool preferLeftAlert: false
    readonly property bool sideGameAlert: alertOnly && !!rootItem && rootItem.gameContextActive === true && Number(rootItem.gestureStage || 0) < 2
    readonly property bool gameAlertMode: alertOnly && !!rootItem && rootItem.gameContextActive === true
    readonly property bool compactGameAlert: gameAlertMode && !alertExpanded
    readonly property real centerPillVisualWidth: {
        const _cw = rootItem ? rootItem.compactWidth : 0;
        const overlayRect = rootItem && rootItem.closedPillScreenRect ? rootItem.closedPillScreenRect : null;
        if (overlayRect && overlayRect.width > 0) return overlayRect.width;
        const compact = rootItem ? rootItem.compactRepresentationItem : null;
        if (compact && typeof compact.bodyGlobalRect === "function") {
            const br = compact.bodyGlobalRect();
            if (br && br.width > 0) return br.width;
        }
        return _cw * islandScale;
    }
    readonly property bool sidebarVisible: false
    readonly property real ccSideGap: 0
    readonly property real ccSideWidth: 0
    readonly property real ccSideExtra: 0
    readonly property real maxIslandScreenWidth: Math.max(rootItem.expandedWidth, Math.floor(((rootItem.screenWidth || 1920) - 24) / Math.max(0.8, islandScale)))
    readonly property real maxIslandScreenHeight: Math.max(700, Math.floor(((rootItem.screenHeight || 1080) - 44) / Math.max(0.8, islandScale)))
    readonly property bool assistantSidePanelOpen: rootItem.activeTab === 5 && ((rootItem.assistant && rootItem.assistant.browserOpen === true && rootItem.assistantSideMode === "browser") || rootItem.assistantTerminalOpen === true || (rootItem.assistantSideMode !== undefined && rootItem.assistantSideMode !== ""))
    readonly property bool assistantBrowserSideOpen: rootItem.activeTab === 5 && (rootItem.assistantSideMode === "browser" || (!rootItem.assistantSideMode && !rootItem.assistantTerminalOpen && !!(rootItem.assistant && rootItem.assistant.browserOpen === true)))
    readonly property real maxBrowserPanelWidth: Math.max(840, maxIslandScreenWidth - 360)
    readonly property real maxBrowserTabHeight: Math.max(540, maxIslandScreenHeight - bottomInset - Math.max(0, openHeightExtra) - 24)
    readonly property real expandedWidth: indicatorOnly ? 320
        : alertOnly ? (alertWebPreview ? (gameAlertMode ? 404 : 480) : compactGameAlert ? 208 : (gameAlertMode ? 320 : (alertExpanded ? 460 : 370)))
        : assistantSidePanelOpen
            ? Math.min(Math.max(rootItem.expandedWidth + Math.max(260, Math.min(maxBrowserPanelWidth, Number(rootItem.assistantSidePanelWidth || 300))) + 16, 760), maxIslandScreenWidth)
            : rootItem.expandedWidth
    readonly property real reveal: phase
    signal collapsed()
    signal closeRequested()
    signal expandAlertRequested()
    signal pointerChanged(bool inside)
    // The window is sized once, before it is mapped, to hold the largest shape of the current mode, and keeps
    // that size until it hides. Input and blur follow the surface through the window mask, so the spare room is
    // click-through. Resizing the window on every tab switch made the compositor show a stale buffer for a
    // frame, which was the flicker between menus.
    property real reserveWidth: rootItem.compactWidth
    property real reserveHeight: rootItem.compactHeight
    readonly property int tallestPage: 594 + Math.max(0, openHeightExtra)
    // Added to every page's height in the opened island (settings: "Açık ada yüksekliği").
    readonly property int openHeightExtra: Math.max(-30, Math.min(200, Number(rootItem.setting("openHeightExtra",0)) || 0))
    function reserveForIsland() {
        reserveWidth = Math.max(1460, maxIslandScreenWidth);
        reserveHeight = Math.max(maxIslandScreenHeight, Math.max(660, gameHeight, homeHeight + 240, notifHeight, weatherHeight) + 212 + Math.max(pillInset, openInset));
    }
    function reserveForAlert() {
        const gameSide = !!rootItem && rootItem.gameContextActive === true && Number(rootItem.gestureStage || 0) < 2;
        const outW = (rootItem && rootItem.contextState && rootItem.contextState.outputValid && rootItem.contextState.outputRect.width > 0)
            ? rootItem.contextState.outputRect.width
            : 1920;
        const pillW = (rootItem && rootItem.closedPillScreenRect && rootItem.closedPillScreenRect.width > 0)
            ? rootItem.closedPillScreenRect.width
            : (rootItem ? Math.max(rootItem.compactWidth || 0, 260) : 260);
        reserveWidth = gameSide
            ? Math.max(760, Math.min(Math.max(760, outW - 16), Math.round(pillW + 980)))
            : Math.max(760, (rootItem ? rootItem.compactWidth : 200) + 24);
        reserveHeight = alertTallest + 24;
    }
    function reserveForIndicator() { reserveWidth = 364; reserveHeight = rootItem.compactHeight + 22; }
    // Where the surface sits in the window: at the pill when closed, at the gap below the screen edge when open.
    property real pillInset: 0
    property real openInset: 0
    // A passive banner the pointer rests on shows its whole text.
    property bool alertExpanded: false
    property double lastAlertExpandMs: 0
    property bool alertMediaLightbox: false
    property bool alertReplyRequested: false
    property bool alertReplying: false
    property bool alertWebPreview: false
    property string alertWebPreviewUrl: ""
    property double lastAlertLinkTapMs: 0
    function openAlertWebPreview(url) {
        const clean = String(url || "").trim();
        if (!LinkText.isValidWebUrl(clean) || !scene.alertOnly) return false;
        scene.alertMediaLightbox = false;
        scene.alertReplyRequested = false;
        scene.alertReplying = false;
        scene.alertWebPreviewUrl = clean;
        scene.alertWebPreview = true;
        if (!scene.alertExpanded) scene.expandAlertRequested();
        if (rootItem && typeof rootItem.holdAlert === "function") rootItem.holdAlert();
        if (rootItem && rootItem.webPreviewBridge) {
            const w = Math.max(240, Math.round((scene.gameAlertMode ? 404 : 480) - 24));
            const h = Math.max(180, Math.round((scene.gameAlertMode ? 388 : 476) - 58));
            rootItem.webPreviewBridge.openUrl(clean, w, h);
        }
        return true;
    }
    function closeAlertWebPreview() {
        scene.alertWebPreview = false;
        scene.alertWebPreviewUrl = "";
        if (rootItem && rootItem.webPreviewBridge) rootItem.webPreviewBridge.stopPreview();
    }
    function focusReplyInput() {
        if (alertOnly && alertReplyRow.visible && alertReplyInput.visible) alertReplyInput.forceActiveFocus();
    }
    onAlertExpandedChanged: {
        if (alertExpanded && alertOnly && rootItem) {
            if (typeof rootItem.markAlertIdsRead === "function" && rootItem.alertStackIds && rootItem.alertStackIds.length) {
                rootItem.markAlertIdsRead(rootItem.alertStackIds);
            } else if (typeof rootItem.markAlertIdRead === "function") {
                rootItem.markAlertIdRead(rootItem.alertId);
            }
        }
        if (!alertExpanded) { closeAlertWebPreview(); alertMediaLightbox = false; alertReplyRequested = false; alertReplying = false; alertReplyInput.text = ""; alertScroll.contentY = 0; }
    }
    // Raw reveal: how far the surface has travelled from the pill to the current page height.
    readonly property real openPhase: Math.max(0, Math.min(1, (motion.currentHeight - (detachedAlert ? 0 : rootItem.compactHeight)) / Math.max(1, contentHeight - (detachedAlert ? 0 : rootItem.compactHeight))))
    // Once the island has fully opened, switching tabs only resizes it. contentHeight jumps to the new
    // page at once while the surface is still at the old height, so openPhase would dip (surface fade,
    // content opacity 0, glass lip closed) and then come back: the tab-switch flicker. Hold the reveal at 1
    // until the island closes or changes mode (alert/indicator -> full island).
    property bool fullyOpen: false
    onOpenPhaseChanged: if (opened && openPhase >= 0.999 && !fullyOpen) Qt.callLater(function() { if (scene.opened && scene.openPhase >= 0.999) scene.fullyOpen = true; })
    onOpenedChanged: if (!opened) { fullyOpen = false; pageOut.stop(); pageIn.stop(); page.opacity = 1; pageShift.x = 0; pageShift.y = 0; shownTab = wantedTab; }
    onAlertOnlyChanged: { fullyOpen = false; if (!alertOnly) { closeAlertWebPreview(); alertMediaLightbox = false; alertReplyRequested = false; alertReplying = false; alertReplyInput.text = ""; alertScroll.contentY = 0; } }
    onIndicatorOnlyChanged: fullyOpen = false
    readonly property real phase: fullyOpen ? 1 : openPhase
    // Opening can SHRINK width: the media pill may be wider than the configured home menu.
    readonly property real widthProgress: {
        const delta = expandedWidth - rootItem.compactWidth;
        return Math.abs(delta) < 1 ? phase : Math.max(0, Math.min(1, (motion.currentWidth - rootItem.compactWidth) / delta));
    }
    // Hand back only when BOTH dimensions nearly match the closed surface. A width-only ratio
    // could show the closed pill while a tall, shrinking menu was still drawing a second face.
    readonly property real compactOpacity: {
        if (!fullIsland || scene.opened) return 0;
        const remaining = Math.max(Math.abs(motion.currentWidth - rootItem.compactWidth), Math.abs(motion.currentHeight - rootItem.compactHeight));
        const t = Math.max(0, Math.min(1, remaining / 8));
        return 1 - t * t * (3 - 2 * t);
    }
    readonly property real faceOpacity: detachedAlert || (fullIsland && rootItem.gestureStage >= 2) ? 0 : (1 - (fullIsland ? contentFade : alertContentFade))
    readonly property real contentProgress: fullyOpen ? 1 : Math.min(phase, widthProgress)
    readonly property real lipOpenness: fullyOpen ? 1 : Motion.glassOpenness(motion.currentHeight, contentHeight)
    // Content fades in over the reveal (smoothstep), overlapping with faceOpacity to eliminate black void.
    readonly property real contentFade: {
        const t = Math.max(0, Math.min(1, (contentProgress - 0.25) / 0.45));
        return t * t * (3 - 2 * t);
    }
    readonly property real alertContentFade: {
        if (!opened && alertOnly) {
            const hp = motion.currentHeight / Math.max(1, contentHeight);
            const tClose = Math.max(0, Math.min(1, (hp - 0.35) / 0.45));
            return tClose * tClose * (3 - 2 * tClose);
        }
        const t = Math.max(0, Math.min(1, (phase - 0.25) / 0.45));
        return t * t * (3 - 2 * t);
    }
    // islandScale: the surface is scaled from its top centre; the window and the blur rect use the scaled size.
    readonly property real islandScale: rootItem.islandScale || 1
    readonly property rect surfaceRect: Qt.rect(surface.x + surface.width * (1 - islandScale) / 2, surface.y, surface.width * islandScale, surface.height * islandScale)
    readonly property real railRadius: 24
    readonly property rect railSurfaceRect: Qt.rect(0, 0, 0, 0)
    readonly property rect combinedVisualRect: surfaceRect
    function notifyPointerState() { scene.pointerChanged(mainSurfaceHover.hovered); }
    property bool nativeGlass: false
    // The island floats below the screen edge with four equal corners: a capsule at the start of the reveal,
    // growing to the configured radius as it opens. Passive banners keep the pill radius.
    readonly property bool fullIsland: !alertOnly && !indicatorOnly
    readonly property bool topEdgeAttached: !!rootItem && (rootItem.gameContextActive === true || Number(rootItem.restoreGestureStage || 0) > 0 || Number(rootItem.gestureStage || 0) >= 1)
    readonly property real pillRadius: Math.min(surface.height / 2, 28)
    readonly property real expandedRadius: Math.max(20, Math.min(56, rootItem.setting("cornerRadius",40)))
    readonly property real surfaceRadius: fullIsland ? Math.min(surface.height / 2, pillRadius + (expandedRadius - pillRadius) * phase) : (compactGameAlert && sideGameAlert) ? Math.min(surface.height / 2, 12) : (gameAlertMode && (alertExpanded || alertWebPreview)) ? Math.min(surface.height / 2, 18) : (alertOnly && (alertExpanded || alertWebPreview)) ? Math.min(surface.height / 2, 20) : pillRadius
    // Extra padding inside the opened island so nothing sits in the corner curves (half at the top, half at the bottom).
    readonly property int bottomInset: 8
    readonly property real homeHeight: {
        if (scene.shownTab === -1 && page && page.item && page.item.naturalHeight > 0) {
            return Math.ceil(page.item.naturalHeight + 36 + Math.max(0, -openHeightExtra)) + (rootItem.homeMenuExtra || 0);
        }
        const fs = Math.max(0.85, Math.min(1.4, (Number(rootItem.setting("fontScale", 115)) || 115) / 100));
        return Math.round(240 + Math.max(0, (fs - 1.0) * 65))
            - (rootItem.setting("showVolumeControl", true) ? 0 : 46)
            - (rootItem.setting("showBrightnessControl", true) ? 0 : 46)
            - (rootItem.setting("showQuickControls", true) ? 0 : 50)
            + (rootItem.hasMedia && rootItem.setting("showMedia", true) ? Math.round(110 * fs) : 0)
            + ((rootItem.meetingCardActive !== undefined ? rootItem.meetingCardActive === true : rootItem.meetingContextActive === true) ? Math.round(98 * fs) : 0)
            + (rootItem.homeMenuExtra || 0);
    }
    readonly property bool privatePreviewVisible: alertExpanded && rootItem.setting("whatsappHoverPreview", true)
    readonly property string displayAlertTitle: rootItem.alertTitle || "Yeni mesaj"
    readonly property int alertStackCount: rootItem && rootItem.alertStackCount !== undefined ? Number(rootItem.alertStackCount) : 1
    readonly property string displayAlertMessage: rootItem.alertIsPrivate && !privatePreviewVisible
        ? (alertStackCount > 1 ? (alertStackCount + " yeni mesaj") : "Yeni mesaj")
        : alertExpanded && rootItem.alertStackedText
            ? rootItem.alertStackedText
            : (!alertExpanded && alertStackCount > 1 && rootItem.alertMessage)
                ? ("(" + alertStackCount + ") " + rootItem.alertMessage)
                : (rootItem.alertMessage || "")
    readonly property string displayAlertAvatar: rootItem.alertAvatar !== undefined ? (rootItem.alertAvatar || "") : ""
    readonly property string displayAlertPicture: rootItem.alertIsPrivate && !privatePreviewVisible ? "" : (rootItem.alertPicture || "")
    readonly property string displayAlertImage: displayAlertPicture || displayAlertAvatar
    readonly property bool displayAlertHasPhoto: !!(rootItem && rootItem.alertHasMediaPreview === true && !!scene.displayAlertPicture)
    readonly property bool showExpandedPhoto: scene.alertExpanded && !scene.compactGameAlert && scene.displayAlertHasPhoto
    readonly property bool alertMediaTextOnlyFallback: scene.alertExpanded && !scene.compactGameAlert && !scene.displayAlertHasPhoto && !showInlineReply && !showAlertActions && /^\s*(?:[^:\n]{1,60}:\s*)?(?:📷\s*)?(?:fotoğraf|resim|görsel|video(?:\s*\([^)]+\))?|photo|image|sticker|gif)\s*$/i.test(String(scene.displayAlertMessage || "").replace(/\u200e/g, ""))
    readonly property real expandedPhotoHeight: showExpandedPhoto ? (scene.gameAlertMode ? 104 : 164) : 0
    // Passive alert: 16 px margins + title line + message lines. Two lines at rest, the whole text while hovered.
    TextMetrics {
        id: alertMetrics
        font.pixelSize: Math.round(13 * rootItem.setting("fontScale",115) / 100)
        text: scene.displayAlertMessage
    }
    readonly property int alertMaxLines: gameAlertMode ? 4 : 12
    readonly property bool alertPicAvailable: !!scene.displayAlertPicture
    readonly property real alertAvailableWidth: (gameAlertMode ? 320 : (alertExpanded ? 460 : 370)) - (gameAlertMode ? 20 : (alertExpanded ? 28 : 24)) - 10 - (gameAlertMode ? 38 : ((alertExpanded && alertPicAvailable && !scene.showExpandedPhoto) ? 56 : 36))
    readonly property var stackedAlertList: (alertExpanded && !compactGameAlert && rootItem && rootItem.alertStackEntries && rootItem.alertStackEntries.length > 1)
        ? ((rootItem.alertIsPrivate && !privatePreviewVisible) ? [] : rootItem.alertStackEntries) : []
    readonly property var alertWebLinks: (rootItem && rootItem.alertIsPrivate && !privatePreviewVisible)
        ? []
        : LinkText.extractUrls(scene.displayAlertMessage)
    readonly property bool alertHasWebLinks: LinkText.extractUrls(
        String(rootItem && rootItem.alertMessage || "") + "\n" + String(rootItem && rootItem.alertStackedText || "")
    ).length > 0
    readonly property bool alertHasExpandedLinkPills: alertExpanded && !compactGameAlert && !alertWebPreview && alertWebLinks.length > 0
    readonly property bool isResourceAlert: !!(rootItem && rootItem.alertCustomReplyKind !== undefined && rootItem.alertCustomReplyKind === "resource_guard")
    readonly property var resourceAlertProcesses: (isResourceAlert && alertExpanded && !compactGameAlert && rootItem && rootItem.resourceGuardProcesses !== undefined && rootItem.resourceGuardProcesses)
        ? rootItem.resourceGuardProcesses.slice(0, 3) : []
    readonly property bool showInlineReply: alertExpanded && !compactGameAlert && !isResourceAlert && rootItem && (scene.alertReplyRequested || (rootItem.alertCanReply === true && (!rootItem.alertIsPrivate || privatePreviewVisible)))
    readonly property bool showAlertActions: (alertExpanded || isResourceAlert) && !compactGameAlert && !showInlineReply && !!(rootItem && rootItem.alertActionNames && rootItem.alertActionNames.length > 0)
    // Deterministic hidden text probes bound to alertAvailableWidth so wrapped banners never clip or create layout loops.
    Text { renderType: Text.NativeRendering;
        id: alertMsgProbe
        visible: false
        width: Math.max(100, scene.alertAvailableWidth)
        text: LinkText.toStyledHtml(scene.displayAlertMessage, "#7ac7ff", scene.alertExpanded)
        textFormat: Text.StyledText
        font.family: Style.fontText
        font.pixelSize: Style.px(Style.sizeBody, rootItem.setting("fontScale", 115))
        wrapMode: Text.Wrap
        maximumLineCount: scene.alertExpanded ? scene.alertMaxLines : 2
    }
    Text { renderType: Text.NativeRendering;
        id: alertUnsupportedProbe
        visible: false
        width: Math.max(100, scene.alertAvailableWidth)
        text: (rootItem && rootItem.alertReplyUnsupportedText !== undefined && rootItem.alertReplyUnsupportedText)
            ? String(rootItem.alertReplyUnsupportedText)
            : "Tarayıcı bildirimden doğrudan yanıt göndermeyi desteklemiyor"
        textFormat: Text.PlainText
        font.family: Style.fontText
        font.pixelSize: Style.px(Style.sizeMicro, rootItem.setting("fontScale", 115))
        wrapMode: Text.Wrap
        maximumLineCount: 2
    }
    readonly property real alertLineHeight: alertMsgProbe.font.pixelSize * 1.45
    readonly property real alertMaxTextHeight: Math.ceil((scene.alertExpanded ? scene.alertMaxLines : 2) * alertLineHeight)
    readonly property int alertLines: {
        if (stackedAlertList.length > 1) {
            return Math.max(2, Math.min(alertMaxLines, Math.ceil(alertStackCol.implicitHeight / Math.max(10, alertLineHeight))));
        }
        return Math.max(1, Math.min(alertExpanded ? alertMaxLines : 2, Math.ceil(alertMsgProbe.implicitHeight / Math.max(10, alertLineHeight))));
    }
    function alertHeightFor(lines) {
        const photoH = gameAlertMode ? 38 : ((alertExpanded && alertPicAvailable && !scene.showExpandedPhoto) ? 56 : 36);
        const padV = gameAlertMode ? 20 : (alertExpanded ? 26 : 24);
        const minH = gameAlertMode ? 58 : 72;
        const headerH = Math.ceil(Style.px(Style.sizeCaption, rootItem.setting("fontScale", 115)) * 1.4);
        const fallbackBodyH = lines * alertLineHeight;
        const measuredBody = stackedAlertList.length > 1
            ? Math.min(alertMaxTextHeight, Math.max(alertLineHeight, alertStackCol.implicitHeight))
            : Math.min(alertMaxTextHeight, Math.max(alertLineHeight, alertMsgProbe.implicitHeight));
        const bodyH = lines === alertLines ? Math.max(fallbackBodyH * 0.85, measuredBody) : fallbackBodyH;
        const inlinePhotoExtra = scene.expandedPhotoHeight > 0 ? (scene.expandedPhotoHeight + 6) : 0;
        const mediaFallbackExtra = scene.alertMediaTextOnlyFallback ? 32 : 0;
        const hasQuoteHint = !!(rootItem && rootItem.alertCanReply === true && rootItem.alertQuoteSnippet !== undefined && String(rootItem.alertQuoteSnippet || "") !== "");
        const replyExtra = showInlineReply
            ? ((rootItem && rootItem.alertCanReply === true) ? (38 + (hasQuoteHint ? 20 : 0)) : Math.ceil(alertUnsupportedProbe.implicitHeight + 6 + 28 + 8))
            : 0;
        const actionsExtra = showAlertActions ? 36 : 0;
        const rgListExtra = (scene.resourceAlertProcesses && scene.resourceAlertProcesses.length > 0) ? (scene.resourceAlertProcesses.length * 32 + 8) : 0;
        const linkPillsExtra = scene.alertHasExpandedLinkPills ? 30 : 0;
        const textH = padV + 4 + headerH + bodyH + inlinePhotoExtra + mediaFallbackExtra + replyExtra + linkPillsExtra + actionsExtra + rgListExtra;
        return Math.max(minH, Math.max(photoH + padV, Math.ceil(textH)));
    }
    readonly property real compactGameAlertHeight: {
        const textH = Math.ceil(Style.px(Style.sizeCaption - 1, rootItem.setting("fontScale",115)) * 1.45 + 10);
        const pillH = (sideGameAlert && rootItem && rootItem.closedPillScreenRect && rootItem.closedPillScreenRect.height > 0)
            ? rootItem.closedPillScreenRect.height / islandScale
            : 0;
        return Math.max(24, Math.min(28, Math.max(textH - 2, Math.round(pillH))));
    }
    readonly property real alertHeight: compactGameAlert ? compactGameAlertHeight : (alertWebPreview ? (gameAlertMode ? 388 : 476) : (alertMediaLightbox && !!displayAlertImage ? 320 : alertHeightFor(alertLines)))
    readonly property real alertTallest: Math.max((alertHasWebLinks || alertWebPreview || isResourceAlert) ? 500 : 364, alertHeightFor(alertMaxLines) + 74)
    readonly property real notifHeight: {
        const cornerExtra = expandedRadius > 44 ? Math.round((expandedRadius - 44) * 0.5) : 0;
        if (scene.shownTab === 1 && page && page.item && page.item.naturalHeight > 0) {
            return Math.ceil(page.item.naturalHeight + 76 + cornerExtra + Math.max(0, -openHeightExtra));
        }
        return (rootItem.notifCount > 0 ? 440 : 220) + Math.max(0, -openHeightExtra);
    }
    readonly property real gameHeight: {
        if (scene.shownTab === 10 && page && page.item && page.item.naturalHeight > 0) {
            return Math.ceil(page.item.naturalHeight + 76 + Math.max(0, -openHeightExtra));
        }
        return (368 + (rootItem.hasMedia && rootItem.setting("showMedia", true) ? 84 : 0) + ((rootItem.meetingInGameActive !== undefined ? rootItem.meetingInGameActive === true : rootItem.meetingDiscordInGame === true) ? 98 : 0)) + Math.max(0, -openHeightExtra);
    }
    readonly property real weatherHeight: {
        const cornerExtra = expandedRadius > 44 ? Math.round((expandedRadius - 44) * 0.5) : 0;
        if (scene.shownTab === 3 && page && page.item && page.item.naturalHeight > 0) {
            return Math.ceil(page.item.naturalHeight + 80 + cornerExtra + Math.max(0, -openHeightExtra));
        }
        return 336 + Math.max(0, -openHeightExtra);
    }
    readonly property real railTopBottomPad: 0
    readonly property real railMinHeight: 0
    readonly property real rawTabHeight: rootItem.activeTab === -1 ? Math.max(110,homeHeight)
        : rootItem.activeTab === 0 ? 380 : rootItem.activeTab === 1 ? notifHeight
        : rootItem.activeTab === 10 ? gameHeight
        : rootItem.activeTab === 9 ? 440 : rootItem.activeTab === 8 ? 420 : rootItem.activeTab === 7 ? 450 : rootItem.activeTab === 6 ? 500 : rootItem.activeTab === 2 ? 370 : rootItem.activeTab === 3 ? weatherHeight : rootItem.activeTab === 4 ? 420 : rootItem.activeTab === 5 ? Math.max((rootItem.assistant.pendingRepair || rootItem.assistant.pendingEdit ? 590 : 470), assistantBrowserSideOpen ? Math.max(470, Math.min(maxBrowserTabHeight, Number((rootItem.assistantSidePanelHeight !== undefined && Number(rootItem.assistantSidePanelHeight) > 0) ? rootItem.assistantSidePanelHeight : 600))) : 0) : 300
    readonly property real contentHeight: indicatorOnly ? rootItem.compactHeight + 10 : alertOnly ? alertHeight : bottomInset + openHeightExtra + Math.max(railMinHeight, rawTabHeight)
    implicitWidth: Math.ceil(reserveWidth * islandScale)
    implicitHeight: Math.ceil(reserveHeight * islandScale)
    width: implicitWidth
    height: implicitHeight
    focus: (!scene.alertOnly && !scene.indicatorOnly) || (scene.alertOnly && (scene.alertReplying || scene.alertWebPreview))
    Keys.onEscapePressed: {
        if (scene.alertWebPreview) scene.closeAlertWebPreview();
        closeRequested();
    }
    // App search (tab 9), e.g. opened with Meta: until LauncherView's search field has focus (old page still
    // fading out, Loader gap) typed keys land here. They are kept in rootItem.launcherSeed, in order, and
    // LauncherView takes them over, so nothing typed inside the island is lost. Escape is handled above.
    Keys.onPressed: (event) => {
        if (scene.alertOnly || scene.indicatorOnly) return;
        if ((event.modifiers & Qt.ControlModifier) && !(event.modifiers & Qt.MetaModifier) && (event.key === Qt.Key_Tab || event.key === Qt.Key_Backtab)) {
            const dir = (event.key === Qt.Key_Backtab || (event.modifiers & Qt.ShiftModifier)) ? -1 : 1;
            if (rootItem && typeof rootItem.stepControlCenterGroup === "function") rootItem.stepControlCenterGroup(dir, true);
            else content.stepPagerFallback(dir);
            event.accepted = true;
            return;
        }
        if (rootItem.activeTab === -1 && rootItem.metaOpened === true) {
            if (event.modifiers & (Qt.ControlModifier | Qt.AltModifier | Qt.MetaModifier)) return;
            if (!event.text || event.text.charCodeAt(0) < 32 || event.text === "\u007f") return;
            rootItem.launcherFocusRequest++;
            rootItem.launcherSeed = event.text;
            rootItem.launcherEnterPending = false;
            rootItem.activeTab = 9;
            event.accepted = true;
            return;
        }
        if (rootItem.activeTab !== 9) return;
        if (event.modifiers & (Qt.ControlModifier | Qt.AltModifier | Qt.MetaModifier)) return;
        if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) { rootItem.launcherEnterPending = true; event.accepted = true; return; }
        if (event.key === Qt.Key_Backspace) { rootItem.launcherSeed = String(rootItem.launcherSeed || "").slice(0, -1); event.accepted = true; return; }
        if (event.key === Qt.Key_Tab || event.key === Qt.Key_Backtab) { event.accepted = true; return; }
        const typed = event.text;
        if (!typed || typed.charCodeAt(0) < 32 || typed === "\u007f") return;
        rootItem.launcherSeed = String(rootItem.launcherSeed || "") + typed;
        event.accepted = true;
    }
    function linkAtSurfacePoint(sx, sy) {
        if (!scene.alertOnly || scene.alertWebPreview || scene.compactGameAlert) return "";
        if (rootItem && rootItem.alertIsPrivate && !scene.privatePreviewVisible) return "";
        if (alertMsgText.visible) {
            const p = surface.mapToItem(alertMsgText, sx, sy);
            const hit = alertMsgText.linkAt(p.x, p.y);
            if (hit) return hit;
        }
        if (alertStackCol.visible) {
            for (let i = 0; i < alertStackCol.children.length; i++) {
                const rowItem = alertStackCol.children[i];
                if (!rowItem || !rowItem.children) continue;
                for (let j = 0; j < rowItem.children.length; j++) {
                    const child = rowItem.children[j];
                    if (child && typeof child.linkAt === "function") {
                        const cp = surface.mapToItem(child, sx, sy);
                        const chit = child.linkAt(cp.x, cp.y);
                        if (chit) return chit;
                    }
                }
            }
        }
        return "";
    }
    // Liquid piece-detaching choreography when paired Island Control Center opens ("adadan parça kopması").
    property real detachProgress: 0
    property real surfaceRecoilX: 0
    Behavior on surfaceRecoilX { enabled: !rootItem.reduceMotion; SpringAnimation { spring: 8.5; damping: 0.56; epsilon: 0.05 } }
    readonly property int _detachSeq: (rootItem && rootItem.controlCenterDetachSeq !== undefined) ? Number(rootItem.controlCenterDetachSeq) : 0
    on_DetachSeqChanged: {
        if (_detachSeq <= 0 || rootItem.reduceMotion || scene.alertOnly || scene.indicatorOnly) return;
        scene.detachProgress = 0;
        scene.surfaceRecoilX = 0;
        detachAnim.restart();
    }
    onDetachProgressChanged: {
        if (detachProgress >= 0.43 && detachProgress <= 0.50 && surfaceRecoilX === 0) {
            surfaceRecoilX = -3.5;
            recoilResetTimer.restart();
        }
        if (detachProgress > 0 && detachProgress < 0.48 && detachNeckCanvas.visible) {
            detachNeckCanvas.requestPaint();
        }
    }
    Timer { id: recoilResetTimer; interval: 90; onTriggered: scene.surfaceRecoilX = 0 }
    NumberAnimation {
        id: detachAnim
        target: scene
        property: "detachProgress"
        from: 0
        to: 1
        duration: 640
        easing.type: Easing.Linear
    }
    VorssaintMotion {
        id: motion
        targetWidth: scene.opened || scene.detachedAlert ? scene.expandedWidth : rootItem.compactWidth
        targetHeight: scene.opened ? scene.contentHeight : (scene.detachedAlert || (scene.fullIsland && rootItem.gestureStage >= 2)) ? 0 : rootItem.compactHeight
        reducedMotion: rootItem.reduceMotion
        onSettled: if (!scene.opened) scene.collapsed()
    }
    // One surface changes shape. Opened it is the liquid glass panel; banners stay opaque like the pill.
    GlassSurface {
        id: surface
        x: {
            if (scene.sideGameAlert) {
                const visualW = width * scene.islandScale;
                const gap = 8 * scene.islandScale;
                const pillHalf = scene.centerPillVisualWidth / 2;
                const visualLeft = scene.preferLeftAlert
                    ? Math.max(8, scene.width / 2 - pillHalf - gap - visualW)
                    : Math.max(8, Math.min(scene.width - visualW - 8, scene.width / 2 + pillHalf + gap));
                return visualLeft - width * (1 - scene.islandScale) / 2;
            }
            return (parent.width - width) / 2 + scene.surfaceRecoilX;
        }
        y: scene.fullIsland ? scene.pillInset + (scene.openInset - scene.pillInset) * scene.phase : 0
        width: motion.currentWidth
        height: motion.currentHeight
        scale: scene.islandScale
        transformOrigin: Item.Top
        radius: scene.surfaceRadius
        topCornerRadius: (scene.sideGameAlert || (scene.fullIsland && scene.topEdgeAttached)) ? 0 : scene.surfaceRadius
        bottomCornerRadius: scene.surfaceRadius
        fillOpacity: (scene.compactGameAlert && scene.sideGameAlert) ? 0.56 : (scene.sideGameAlert ? 0.94 : 1)
        outlineEnabled: rootItem.setting("outlineEnabled",true)
        glassStart: 1 - Math.max(0, Math.min(100, Number(rootItem.setting("glassCoverage",100)))) / 100
        glassOpenness: scene.nativeGlass ? scene.lipOpenness * rootItem.setting("glassStrength",100) / 100 : 0
        clip: true
        highlighted: true
        // Keep the full island surface opaque through close handoff; MediaContextWindow renders above it on
        // desktop, so crossfading two Wayland windows produces alpha washout and FBO layer.enabled flicker.
        opacity: 1
        HoverHandler { id: mainSurfaceHover; onHoveredChanged: scene.notifyPointerState() }
        solid: scene.alertOnly || scene.indicatorOnly
        // On normal desktop a banner click opens its application; during a game expand the notification in-place.
        TapHandler {
            enabled: scene.alertOnly && !scene.alertMediaLightbox && !scene.alertReplying && !scene.alertWebPreview
            gesturePolicy: TapHandler.WithinBounds
            longPressThreshold: 0.36
            onPressedChanged: {
                if (pressed && scene.alertOnly && rootItem && typeof rootItem.holdAlert === "function") {
                    rootItem.holdAlert();
                }
            }
            onLongPressed: {
                if (!scene.alertOnly) return;
                scene.lastAlertExpandMs = Date.now();
                scene.alertReplyRequested = true;
                if (!scene.alertExpanded) scene.expandAlertRequested();
                if (rootItem && typeof rootItem.holdAlert === "function") rootItem.holdAlert();
                if (rootItem && rootItem.alertCanReply === true) {
                    scene.alertReplying = true;
                    Qt.callLater(scene.focusReplyInput);
                }
            }
            onTapped: (eventPoint, _button) => {
                if (scene.alertWebPreview || (Date.now() - scene.lastAlertLinkTapMs) < 350) return;
                const pt = eventPoint && eventPoint.position ? eventPoint.position : Qt.point(-1, -1);
                const hitLink = pt.x >= 0 ? scene.linkAtSurfacePoint(pt.x, pt.y) : "";
                if (hitLink) {
                    scene.lastAlertLinkTapMs = Date.now();
                    scene.openAlertWebPreview(hitLink);
                    return;
                }
                if (scene.rootItem && scene.rootItem.gameContextActive === true && !scene.alertExpanded) {
                    scene.lastAlertExpandMs = Date.now();
                    scene.expandAlertRequested();
                    return;
                }
                if (scene.alertExpanded && (Date.now() - scene.lastAlertExpandMs) < 400) {
                    return;
                }
                if (rootItem && typeof rootItem.activateAlert === "function") {
                    const opened = rootItem.activateAlert();
                    if (!opened && scene.rootItem && scene.rootItem.gameContextActive === true && scene.alertExpanded && typeof rootItem.dismissAlert === "function") {
                        rootItem.dismissAlert();
                    }
                }
            }
        }
        Item {
            x:20;y:0;width:parent.width-40;height:12
            visible:!scene.alertOnly && !scene.indicatorOnly
            DragHandler {
                target:null
                onActiveChanged:if(!active && rootItem.setting("headerGestures",true)){
                    if(translation.x>70){
                        if(rootItem && typeof rootItem.stepControlCenterGroup==="function")rootItem.stepControlCenterGroup(-1);
                        else rootItem.activeTab=-1;
                    }
                    else if(translation.x < -70){
                        if(rootItem && typeof rootItem.stepControlCenterGroup==="function")rootItem.stepControlCenterGroup(1);
                        else rootItem.activeTab=6;
                    }
                    if(translation.y>70 || translation.y < -45)scene.closeRequested();
                }
            }
        }
        IndicatorView {
            visible: scene.indicatorOnly
            rootItem: scene.rootItem
            anchors.fill: parent; anchors.leftMargin: 16; anchors.rightMargin: 16; anchors.topMargin: 8; anchors.bottomMargin: 8
            opacity: scene.alertContentFade
        }
        RowLayout {
            visible: scene.alertOnly && !scene.alertWebPreview
            anchors.fill: parent
            anchors.leftMargin: scene.compactGameAlert ? 7 : (scene.gameAlertMode ? 10 : (scene.alertExpanded ? 14 : 12))
            anchors.rightMargin: scene.compactGameAlert ? 7 : (scene.gameAlertMode ? 10 : (scene.alertExpanded ? 14 : 12))
            anchors.topMargin: scene.compactGameAlert ? 0 : (scene.gameAlertMode ? 10 : (scene.alertExpanded ? 13 : 12))
            anchors.bottomMargin: scene.compactGameAlert ? 0 : (scene.gameAlertMode ? 10 : (scene.alertExpanded ? 13 : 12))
            spacing: scene.compactGameAlert ? 6 : 10
            opacity: scene.alertContentFade
            Item {
                Layout.preferredWidth: scene.compactGameAlert ? 14 : (scene.gameAlertMode ? 38 : ((scene.alertExpanded && !!scene.displayAlertPicture && !scene.showExpandedPhoto) ? 56 : 36))
                Layout.preferredHeight: Layout.preferredWidth
                Layout.alignment: scene.compactGameAlert ? Qt.AlignVCenter : Qt.AlignTop
                Behavior on Layout.preferredWidth { enabled: !rootItem.reduceMotion && !scene.compactGameAlert; NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }
                Behavior on Layout.preferredHeight { enabled: !rootItem.reduceMotion && !scene.compactGameAlert; NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }
                Item {
                    id: alertAvatarSource; anchors.fill: parent
                    clip: true
                    readonly property string avatarOrFallbackSource: (scene.showExpandedPhoto && scene.displayAlertAvatar && scene.displayAlertAvatar !== scene.displayAlertPicture)
                        ? scene.displayAlertAvatar
                        : (scene.showExpandedPhoto ? "" : (scene.displayAlertAvatar || scene.displayAlertImage))
                    readonly property bool isAnimMedia: /\.(gif|webp)(\?|$)/i.test(avatarOrFallbackSource)
                    AnimatedImage { id: alertAnimPic; objectName: "alertPreviewAnimImage"; anchors.fill: parent; source: alertAvatarSource.isAnimMedia ? alertAvatarSource.avatarOrFallbackSource : ""; fillMode: Image.PreserveAspectCrop; playing: visible; visible: alertAvatarSource.isAnimMedia && !!alertAvatarSource.avatarOrFallbackSource && status === AnimatedImage.Ready }
                    RoundedImage { id: alertPic; objectName: "alertPreviewImage"; anchors.fill: parent; source: alertAvatarSource.isAnimMedia ? "" : alertAvatarSource.avatarOrFallbackSource; radius: width / 2; visible: !alertAvatarSource.isAnimMedia && !!alertAvatarSource.avatarOrFallbackSource && status === Image.Ready }
                    Kirigami.Icon { anchors.fill: parent; visible: !!rootItem.alertIcon && (!alertAvatarSource.avatarOrFallbackSource || (!alertAnimPic.visible && alertPic.status !== Image.Ready)); source: rootItem.alertIcon }
                    Rectangle {
                        anchors.fill: parent; radius: width / 2; color: "#22ffffff"
                        visible: !rootItem.alertIcon && (!alertAvatarSource.avatarOrFallbackSource || (!alertAnimPic.visible && alertPic.status !== Image.Ready))
                        IslandIcon { anchors.centerIn: parent; width: 18; height: 18; iconName: /whatsapp/i.test(scene.displayAlertTitle) ? "phone" : "bell"; tint: "#30d158" }
                    }
                    TapHandler {
                        enabled: scene.alertOnly && scene.alertExpanded && !!scene.displayAlertImage
                        onTapped: {
                            scene.alertMediaLightbox = !scene.alertMediaLightbox;
                            if (rootItem.holdAlert) rootItem.holdAlert();
                        }
                    }
                }
            }
            RowLayout {
                visible: scene.compactGameAlert
                Layout.fillWidth: true
                Layout.fillHeight: true
                spacing: 5
                Text { renderType: Text.NativeRendering;
                    Layout.maximumWidth: compactAlertMsgText.visible ? 84 : 170
                    Layout.alignment: Qt.AlignVCenter
                    verticalAlignment: Text.AlignVCenter
                    text: scene.displayAlertTitle
                    textFormat: Text.PlainText; font.family: Style.fontText
                    font.pixelSize: Style.px(Style.sizeCaption - 1, rootItem.setting("fontScale",115))
                    font.weight: Font.DemiBold; color: Style.textSecondary
                    elide: Text.ElideRight; maximumLineCount: 1
                }
                Text { renderType: Text.NativeRendering;
                    id: compactAlertMsgText
                    visible: text !== ""
                    Layout.fillWidth: true
                    Layout.alignment: Qt.AlignVCenter
                    verticalAlignment: Text.AlignVCenter
                    text: scene.displayAlertMessage
                    textFormat: Text.PlainText; font.family: Style.fontText
                    font.pixelSize: Style.px(Style.sizeCaption - 1, rootItem.setting("fontScale",115))
                    color: Style.textPrimary
                    elide: Text.ElideRight; maximumLineCount: 1
                }
            }
            ColumnLayout {
                visible: !scene.compactGameAlert
                Layout.fillWidth: true; spacing: 4
                RowLayout {
                    Layout.fillWidth: true
                    Text { renderType: Text.NativeRendering; Layout.fillWidth: true; text: scene.displayAlertTitle; textFormat: Text.PlainText; font.family: Style.fontText; font.pixelSize: Style.px(Style.sizeCaption, rootItem.setting("fontScale",115)); font.weight: Font.DemiBold; color: Style.textSecondary; elide: Text.ElideRight }
                    Text { renderType: Text.NativeRendering; text: rootItem.shortTimeString; font.family: Style.fontNumbers; font.pixelSize: Style.px(Style.sizeMicro, rootItem.setting("fontScale",115)); font.features: ({ "tnum": 1 }); color: Style.textTertiary }
                }
                Flickable {
                    id: alertScroll
                    objectName: "alertScroll"
                    readonly property real lineH: scene.alertLineHeight
                    readonly property real maxTextH: scene.alertMaxTextHeight
                    readonly property real measuredH: scene.stackedAlertList.length > 1 ? alertStackCol.implicitHeight : alertMsgText.implicitHeight
                    Layout.fillWidth: true
                    Layout.preferredHeight: Math.min(maxTextH, Math.max(lineH, measuredH))
                    clip: scene.alertExpanded && contentHeight > height
                    interactive: scene.alertExpanded && contentHeight > height
                    boundsBehavior: Flickable.StopAtBounds
                    contentWidth: width
                    contentHeight: measuredH
                    WheelHandler {
                        enabled: scene.alertExpanded && alertScroll.contentHeight > alertScroll.height
                        onWheel: event => {
                            const maxY = Math.max(0, alertScroll.contentHeight - alertScroll.height);
                            alertScroll.contentY = Math.max(0, Math.min(maxY, alertScroll.contentY - event.angleDelta.y * 0.5));
                            event.accepted = true;
                        }
                    }
                    Column {
                        id: alertStackCol
                        visible: scene.stackedAlertList.length > 1
                        width: Math.max(100, scene.alertAvailableWidth)
                        spacing: 6
                        Repeater {
                            model: scene.stackedAlertList
                            delegate: Column {
                                required property var modelData
                                width: alertStackCol.width
                                spacing: 1
                                RowLayout {
                                    width: parent.width
                                    spacing: 6
                                    Text { renderType: Text.NativeRendering;
                                        Layout.fillWidth: true
                                        text: modelData.sender || ""
                                        textFormat: Text.PlainText
                                        font.family: Style.fontText
                                        font.pixelSize: Style.px(10.5, rootItem.setting("fontScale", 115))
                                        font.weight: Font.DemiBold
                                        color: Style.textSecondary
                                        elide: Text.ElideRight
                                    }
                                    Text { renderType: Text.NativeRendering;
                                        text: modelData.time || ""
                                        textFormat: Text.PlainText
                                        font.family: Style.fontNumbers
                                        font.pixelSize: Style.px(9.5, rootItem.setting("fontScale", 115))
                                        font.features: ({ "tnum": 1 })
                                        color: Style.textTertiary
                                    }
                                }
                                Text { renderType: Text.NativeRendering;
                                    width: parent.width
                                    text: LinkText.toStyledHtml(modelData.text || "", "#7ac7ff", true)
                                    textFormat: Text.StyledText
                                    font.family: Style.fontText
                                    font.pixelSize: Style.px(Style.sizeBody, rootItem.setting("fontScale", 115))
                                    color: Style.textPrimary
                                    wrapMode: Text.Wrap
                                    onLinkActivated: link => { scene.lastAlertLinkTapMs = Date.now(); scene.openAlertWebPreview(link); }
                                    HoverHandler { cursorShape: parent.hoveredLink !== "" ? Qt.PointingHandCursor : Qt.ArrowCursor }
                                }
                            }
                        }
                    }
                    Text { renderType: Text.NativeRendering;
                        id: alertMsgText
                        objectName: "alertMessageText"
                        visible: scene.stackedAlertList.length <= 1
                        width: Math.max(100, scene.alertAvailableWidth)
                        text: LinkText.toStyledHtml(scene.displayAlertMessage, "#7ac7ff", scene.alertExpanded)
                        textFormat: Text.StyledText; font.family: Style.fontText
                        font.pixelSize: Style.px(Style.sizeBody, rootItem.setting("fontScale",115))
                        color: Style.textPrimary
                        maximumLineCount: scene.alertExpanded ? 9999 : 2
                        wrapMode: Text.Wrap; elide: scene.alertExpanded ? Text.ElideNone : Text.ElideRight
                        onLinkActivated: link => { scene.lastAlertLinkTapMs = Date.now(); scene.openAlertWebPreview(link); }
                        HoverHandler { cursorShape: alertMsgText.hoveredLink !== "" ? Qt.PointingHandCursor : Qt.ArrowCursor }
                    }
                }
                Flow {
                    id: alertWebLinksRow
                    objectName: "alertWebLinksRow"
                    visible: scene.alertHasExpandedLinkPills
                    Layout.fillWidth: true
                    Layout.topMargin: 2
                    spacing: 6
                    Repeater {
                        model: scene.alertWebLinks.slice(0, 2)
                        delegate: QQC2.AbstractButton {
                            id: linkChip
                            required property string modelData
                            implicitHeight: 24
                            implicitWidth: Math.min(scene.alertAvailableWidth, linkChipRow.implicitWidth + 18)
                            padding: 0
                            hoverEnabled: true
                            Accessible.name: LinkText.domainOf(modelData) + " preview"
                            onClicked: scene.openAlertWebPreview(modelData)
                            background: Rectangle {
                                radius: Style.capsule(height)
                                color: linkChip.down ? Style.fillPress : linkChip.hovered ? Style.fillHover : "#2258a6ff"
                                border.width: 0.75
                                border.color: linkChip.hovered ? "#887ac7ff" : "#447ac7ff"
                            }
                            contentItem: Item {
                                Row {
                                    id: linkChipRow
                                    anchors.centerIn: parent
                                    spacing: 5
                                    IslandIcon { anchors.verticalCenter: parent.verticalCenter; width: 11; height: 11; iconName: "globe"; tint: "#7ac7ff" }
                                    Text { renderType: Text.NativeRendering;
                                        anchors.verticalCenter: parent.verticalCenter
                                        text: LinkText.domainOf(linkChip.modelData) + " · Preview"
                                        textFormat: Text.PlainText
                                        color: "#9cd6ff"
                                        font.family: Style.fontText
                                        font.pixelSize: Style.px(Style.sizeMicro, rootItem.setting("fontScale", 115))
                                        font.weight: Font.Medium
                                        elide: Text.ElideRight
                                    }
                                }
                            }
                        }
                    }
                }
                Rectangle {
                    id: alertExpandedPhotoBox
                    objectName: "alertExpandedPhotoBox"
                    visible: scene.showExpandedPhoto && scene.expandedPhotoHeight > 0
                    Layout.fillWidth: true
                    Layout.topMargin: 2
                    Layout.preferredHeight: scene.expandedPhotoHeight
                    radius: 12
                    color: "#141418"
                    border.width: 0.75
                    border.color: Style.edge
                    clip: true
                    readonly property bool isAnimMedia: /\.(gif|webp)(\?|$)/i.test(scene.displayAlertPicture)
                    AnimatedImage {
                        id: expandedPhotoAnim
                        objectName: "alertExpandedPhotoAnim"
                        anchors.fill: parent
                        source: alertExpandedPhotoBox.isAnimMedia ? scene.displayAlertPicture : ""
                        fillMode: Image.PreserveAspectCrop
                        playing: visible
                        visible: alertExpandedPhotoBox.isAnimMedia && status === AnimatedImage.Ready
                    }
                    Image {
                        id: expandedPhotoImg
                        objectName: "alertExpandedPhotoImg"
                        anchors.fill: parent
                        anchors.margins: 2
                        sourceSize: Qt.size(520, 520)
                        source: alertExpandedPhotoBox.isAnimMedia ? "" : scene.displayAlertPicture
                        fillMode: Image.PreserveAspectFit
                        asynchronous: true
                        visible: !alertExpandedPhotoBox.isAnimMedia && status === Image.Ready
                    }
                    Rectangle {
                        visible: expandedPhotoImg.visible || expandedPhotoAnim.visible
                        anchors.right: parent.right; anchors.bottom: parent.bottom; anchors.margins: 6
                        width: zoomBadgeRow.implicitWidth + 12; height: 20; radius: 10
                        color: "#b80b0b0e"; border.width: 0.5; border.color: "#38ffffff"
                        Row {
                            id: zoomBadgeRow
                            anchors.centerIn: parent; spacing: 3
                            IslandIcon { anchors.verticalCenter: parent.verticalCenter; width: 10; height: 10; iconName: "zoom-in"; tint: "#ffffff" }
                            Text { renderType: Text.NativeRendering; anchors.verticalCenter: parent.verticalCenter; text: "Zoom"; textFormat: Text.PlainText; color: "#ffffff"; font.family: Style.fontText; font.pixelSize: Style.px(9.5, rootItem.setting("fontScale", 115)); font.weight: Font.Medium }
                        }
                    }
                    TapHandler {
                        enabled: scene.showExpandedPhoto
                        onTapped: {
                            scene.alertMediaLightbox = true;
                            if (rootItem && typeof rootItem.holdAlert === "function") rootItem.holdAlert();
                        }
                    }
                }
                RowLayout {
                    objectName: "alertMediaTextFallbackRow"
                    visible: scene.alertMediaTextOnlyFallback
                    Layout.fillWidth: true
                    Layout.topMargin: 2
                    spacing: 8
                    Text { renderType: Text.NativeRendering;
                        Layout.fillWidth: true
                        text: "Preview not provided by app"
                        textFormat: Text.PlainText
                        color: Style.textSecondary
                        font.family: Style.fontText
                        font.pixelSize: Style.px(Style.sizeMicro, rootItem.setting("fontScale", 115))
                        elide: Text.ElideRight
                    }
                    NotchPillButton {
                        objectName: "alertMediaOpenChatBtn"
                        textScale: rootItem.setting("fontScale", 115)
                        text: "Open chat"
                        onClicked: if (rootItem && typeof rootItem.activateAlert === "function") rootItem.activateAlert()
                    }
                }
                ColumnLayout {
                    id: alertResourceList
                    objectName: "alertResourceList"
                    visible: scene.resourceAlertProcesses && scene.resourceAlertProcesses.length > 0
                    Layout.fillWidth: true
                    Layout.topMargin: 2
                    spacing: 4
                    Repeater {
                        model: scene.resourceAlertProcesses || []
                        delegate: Rectangle {
                            required property var modelData
                            Layout.fillWidth: true
                            Layout.preferredHeight: 28
                            radius: Style.radiusField
                            color: Style.fill
                            border.width: 1
                            border.color: modelData.stopped ? "#55f0c36d" : Style.edge
                            RowLayout {
                                anchors.fill: parent
                                anchors.leftMargin: 8
                                anchors.rightMargin: 6
                                spacing: 6
                                Text { renderType: Text.NativeRendering;
                                    Layout.fillWidth: true
                                    text: String(modelData.name || "Process") + " · " + (Number(modelData.rssMb || 0) >= 1024 ? (Math.round(Number(modelData.rssMb) / 102.4) / 10 + " GB") : (Math.round(Number(modelData.rssMb || 0)) + " MB")) + (Number(modelData.vramMb || 0) >= 64 ? (" · " + Math.round(Number(modelData.vramMb)) + "M VRAM") : "") + (modelData.stopped ? " · Frozen" : (" · " + Math.round(Number(modelData.cpuPct || 0)) + "%"))
                                    textFormat: Text.PlainText
                                    color: modelData.stopped ? Style.gold : Style.textPrimary
                                    font.family: Style.fontText
                                    font.pixelSize: Style.px(Style.sizeMicro, rootItem.setting("fontScale", 115))
                                    elide: Text.ElideRight
                                    maximumLineCount: 1
                                }
                                NotchPillButton {
                                    textScale: rootItem.setting("fontScale", 115)
                                    text: modelData.stopped ? I18n.t(rootItem, "rg.resume") : I18n.t(rootItem, "common.stop")
                                    onClicked: if (rootItem && typeof rootItem.runResourceGuardAction === "function") rootItem.runResourceGuardAction(modelData.stopped ? "resume" : "stop", String(modelData.id || ""))
                                }
                                NotchPillButton {
                                    textScale: rootItem.setting("fontScale", 115)
                                    text: "Kill"
                                    onClicked: if (rootItem && typeof rootItem.runResourceGuardAction === "function") rootItem.runResourceGuardAction("kill", String(modelData.id || ""))
                                }
                            }
                        }
                    }
                }
                Flow {
                    id: alertActionRow
                    objectName: "alertActionRow"
                    visible: scene.showAlertActions
                    Layout.fillWidth: true
                    Layout.topMargin: 2
                    spacing: 6
                    Repeater {
                        model: (rootItem && rootItem.alertActionNames) ? rootItem.alertActionNames : []
                        delegate: NotchPillButton {
                            required property string modelData
                            required property int index
                            textScale: rootItem.setting("fontScale", 115)
                            text: (rootItem && rootItem.alertActionLabels && rootItem.alertActionLabels[index]) ? rootItem.alertActionLabels[index] : modelData
                            onClicked: if (rootItem && typeof rootItem.invokeAlertAction === "function") rootItem.invokeAlertAction(modelData)
                        }
                    }
                }
                ColumnLayout {
                    id: alertReplyRow
                    objectName: "alertReplyRow"
                    visible: scene.showInlineReply
                    readonly property bool canDirectReply: !!(rootItem && rootItem.alertCanReply === true)
                    readonly property string quoteSnippet: (rootItem && rootItem.alertQuoteSnippet !== undefined) ? String(rootItem.alertQuoteSnippet || "") : ""
                    Layout.fillWidth: true
                    Layout.topMargin: 2
                    spacing: 4
                    function submitReply() {
                        const msg = alertReplyInput.text.trim();
                        if (!msg) return;
                        if (rootItem && typeof rootItem.sendAlertReply === "function" && rootItem.sendAlertReply(msg)) {
                            alertReplyInput.text = "";
                            scene.alertReplyRequested = false;
                            scene.alertReplying = false;
                        }
                    }
                    Text { renderType: Text.NativeRendering;
                        id: alertReplyQuoteHint
                        objectName: "alertReplyQuoteHint"
                        visible: alertReplyRow.canDirectReply && alertReplyRow.quoteSnippet !== ""
                        Layout.fillWidth: true
                        text: "\u21a9 " + alertReplyRow.quoteSnippet
                        textFormat: Text.PlainText
                        color: Style.textSecondary
                        font.family: Style.fontText
                        font.pixelSize: Style.px(Style.sizeMicro, rootItem.setting("fontScale", 115))
                        elide: Text.ElideRight
                        maximumLineCount: 1
                    }
                    RowLayout {
                        visible: alertReplyRow.canDirectReply
                        Layout.fillWidth: true
                        spacing: 6
                        QQC2.TextField {
                            id: alertReplyInput
                            objectName: "alertReplyInput"
                            visible: alertReplyRow.canDirectReply
                            Layout.fillWidth: true
                            Layout.preferredHeight: 30
                            leftPadding: 10; rightPadding: 10
                            topPadding: 4; bottomPadding: 4
                            placeholderText: (rootItem && rootItem.alertReplyPlaceholder) || I18n.t(rootItem, "notif.reply")
                            placeholderTextColor: Style.textTertiary
                            color: Style.textPrimary
                            font.family: Style.fontText
                            font.pixelSize: Style.px(Style.sizeCaption, rootItem.setting("fontScale", 115))
                            background: Rectangle {
                                radius: 15
                                color: Style.solidHigh
                                border.width: alertReplyInput.activeFocus ? 1 : 0.75
                                border.color: alertReplyInput.activeFocus ? Style.goldStroke : Style.edge
                            }
                            onActiveFocusChanged: {
                                if (activeFocus) {
                                    scene.alertReplying = true;
                                    if (rootItem && typeof rootItem.holdAlert === "function") rootItem.holdAlert();
                                }
                            }
                            onPressed: {
                                scene.alertReplying = true;
                                if (rootItem && typeof rootItem.holdAlert === "function") rootItem.holdAlert();
                                forceActiveFocus();
                            }
                            onAccepted: alertReplyRow.submitReply()
                            Keys.onEscapePressed: {
                                scene.alertReplyRequested = false;
                                scene.alertReplying = false;
                                alertReplyInput.focus = false;
                            }
                        }
                        NotchPillButton {
                            objectName: "alertReplySendBtn"
                            visible: alertReplyRow.canDirectReply
                            textScale: rootItem.setting("fontScale", 115)
                            text: I18n.t(rootItem, "common.send")
                            enabled: alertReplyInput.text.trim().length > 0
                            onClicked: alertReplyRow.submitReply()
                        }
                    }
                    Text { renderType: Text.NativeRendering;
                        objectName: "alertReplyUnsupportedNote"
                        visible: !alertReplyRow.canDirectReply
                        Layout.fillWidth: true
                        text: (rootItem && rootItem.alertReplyUnsupportedText !== undefined && rootItem.alertReplyUnsupportedText)
                            ? String(rootItem.alertReplyUnsupportedText)
                            : "Browser does not support inline reply from notifications"
                        textFormat: Text.PlainText
                        color: Style.textSecondary
                        font.family: Style.fontText
                        font.pixelSize: Style.px(Style.sizeMicro, rootItem.setting("fontScale", 115))
                        wrapMode: Text.Wrap
                        maximumLineCount: 2
                    }
                    RowLayout {
                        visible: !alertReplyRow.canDirectReply
                        Layout.fillWidth: true
                        spacing: 6
                        Item { Layout.fillWidth: true }
                        NotchPillButton {
                            objectName: "alertReplyOpenAppBtn"
                            visible: !alertReplyRow.canDirectReply
                            textScale: rootItem.setting("fontScale", 115)
                            text: "Open chat"
                            onClicked: {
                                scene.alertReplyRequested = false;
                                if (rootItem && typeof rootItem.activateAlert === "function") rootItem.activateAlert();
                            }
                        }
                        NotchPillButton {
                            objectName: "alertReplyCloseBtn"
                            visible: !alertReplyRow.canDirectReply
                            textScale: rootItem.setting("fontScale", 115)
                            text: I18n.t(rootItem, "common.close")
                            onClicked: scene.alertReplyRequested = false
                        }
                    }
                }
            }
        }
        Item {
            id: alertLightbox
            objectName: "alertMediaLightbox"
            anchors.fill: parent
            anchors.margins: 12
            visible: scene.alertOnly && scene.alertMediaLightbox && !!scene.displayAlertImage
            z: 20
            readonly property bool isAnimMedia: /\.(gif|webp)(\?|$)/i.test(scene.displayAlertImage)
            Rectangle { anchors.fill: parent; radius: 18; color: "#e60b0b0d" }
            AnimatedImage {
                anchors.fill: parent; anchors.margins: 10
                source: alertLightbox.isAnimMedia ? scene.displayAlertImage : ""
                fillMode: Image.PreserveAspectFit; playing: visible
                visible: alertLightbox.isAnimMedia && status === AnimatedImage.Ready
            }
            Image {
                anchors.fill: parent; anchors.margins: 10
                source: alertLightbox.isAnimMedia ? "" : scene.displayAlertImage
                fillMode: Image.PreserveAspectFit; asynchronous: true
                visible: !alertLightbox.isAnimMedia && status === Image.Ready
            }
            TapHandler { onTapped: scene.alertMediaLightbox = false }
        }
        WebPreviewPane {
            id: alertWebPreviewPane
            objectName: "alertWebPreviewPane"
            visible: scene.alertOnly && scene.alertWebPreview
            anchors.fill: parent
            anchors.margins: 12
            z: 22
            opacity: scene.alertContentFade
            rootItem: scene.rootItem
            bridge: scene.rootItem ? scene.rootItem.webPreviewBridge : null
            initialUrl: scene.alertWebPreviewUrl
            compact: scene.gameAlertMode
            onBackToNotification: scene.closeAlertWebPreview()
            onCloseRequested: {
                scene.closeAlertWebPreview();
                scene.closeRequested();
            }
        }
        // Background picture (Beşiktaş theme): above the glass, below all content, opened island only (not the
        // pill or banners). Default: a public-domain eagle photo (USFWS, Wikimedia Commons), sky cut out, greyscale.
        // Settings: on/off, own picture, faintness, size (share of the island width) and position. The picture keeps
        // its own aspect ratio and is centred on the surface, which follows the spring, so it never jumps.
        Image {
            id: backdrop
            readonly property string custom: String(rootItem.setting("backgroundImage", ""))
            readonly property int place: rootItem.setting("backgroundPosition", 0)
            readonly property real ratio: implicitWidth > 0 ? implicitHeight / implicitWidth : 0.7
            visible: scene.fullIsland && rootItem.setting("backgroundImageEnabled", true) && status === Image.Ready && opacity > 0
            source: custom !== "" ? (custom.indexOf("file:") === 0 ? custom : "file://" + custom) : Qt.resolvedUrl("../images/eagle.png")
            asynchronous: true
            cache: true
            width: Math.round(rootItem.expandedWidth * Math.max(20, Math.min(100, rootItem.setting("backgroundSize", 72))) / 100)
            height: Math.min(parent.height, Math.round(width * ratio))
            x: place === 1 ? parent.width - width - 12 : place === 2 ? 12 : Math.round((parent.width - width) / 2)
            y: Math.round((parent.height - height) / 2)
            sourceSize.width: 900
            fillMode: Image.PreserveAspectFit
            smooth: true
            opacity: Math.max(0, Math.min(40, rootItem.setting("backgroundOpacity", 12))) / 100 * scene.contentFade
        }
        Item {
            id: content
            visible: !scene.alertOnly && !scene.indicatorOnly
            width: scene.expandedWidth
            height: scene.contentHeight
            x: (parent.width - width) / 2
            y: (1 - scene.phase) * -12
            opacity: scene.contentFade
            enabled: scene.opened
                property string localCcGroup: "home"
            property bool localCcCustomize: false
            property int localStepDir: 1
            function applyPagerSelection(groupId, tabId, stepDir) {
                localStepDir = stepDir || 1;
                scene.pageSlideDir = localStepDir;
                localCcCustomize = false;
                if (rootItem && typeof rootItem.selectSidebarEntry === "function") {
                    rootItem.selectSidebarEntry(groupId, tabId);
                    return;
                }
                if (rootItem && rootItem.controlCenterStepDir !== undefined) rootItem.controlCenterStepDir = localStepDir;
                if (rootItem && rootItem.controlCenterCustomize !== undefined) rootItem.controlCenterCustomize = false;
                if (tabId >= 0) {
                    localCcGroup = groupId;
                    if (rootItem && rootItem.controlCenterGroup !== undefined) rootItem.controlCenterGroup = groupId;
                    rootItem.activeTab = tabId;
                } else {
                    localCcGroup = String(groupId || "home");
                    if (rootItem && rootItem.controlCenterGroup !== undefined) rootItem.controlCenterGroup = String(groupId || "home");
                    rootItem.activeTab = -1;
                }
            }
            function stepPagerFallback(stepDir) {
                const list = CCCatalog.visibleGroups(effectiveGroupOrder, effectiveHiddenGroups, rootItem);
                if (!list || !list.length) return;
                const curId = CCCatalog.activeGroupIdFor(scene.wantedTab, (rootItem && rootItem.controlCenterGroup !== undefined) ? String(rootItem.controlCenterGroup) : localCcGroup);
                let idx = 0;
                for (let i = 0; i < list.length; i++) {
                    if (list[i].id === curId) { idx = i; break; }
                }
                const dir = stepDir >= 0 ? 1 : -1;
                const next = list[(idx + dir + list.length) % list.length];
                applyPagerSelection(next.id, Number(next.tab), dir);
            }
            readonly property int ccRev: (rootItem && rootItem.ccRevision !== undefined) ? Number(rootItem.ccRevision) : 0
            readonly property string effectiveGroupOrder: {
                void ccRev;
                return String((rootItem && typeof rootItem.setting === "function" ? rootItem.setting("ccGroupOrder", CCCatalog.defaultGroupOrderString) : undefined) || CCCatalog.defaultGroupOrderString);
            }
            readonly property string effectiveHiddenGroups: {
                void ccRev;
                return String((rootItem && typeof rootItem.setting === "function" ? rootItem.setting("ccHiddenGroups", "") : undefined) || "");
            }

            Item {
                id: mainContentPane
                clip: true
                anchors.left: parent.left
                anchors.leftMargin: 24
                anchors.right: parent.right
                anchors.rightMargin: 24
                anchors.top: parent.top
                anchors.topMargin: 16
                anchors.bottom: parent.bottom
                anchors.bottomMargin: 20

                ColumnLayout {
                    anchors.fill: parent
                    spacing: 12
                    RowLayout {
                        id: tabHeaderRow
                        visible: scene.shownTab !== -1
                        opacity: scene._headerFadingWithPage ? page.opacity : 1
                        Layout.fillWidth: true
                        z: 5
                        IslandButton {
                            objectName: "sceneBackButton"
                            visible: scene.shownTab !== -1
                            implicitWidth: 28; implicitHeight: 28
                            text: I18n.t(rootItem, "nav.back"); iconName: "go-previous"; reducedMotion: rootItem.reduceMotion
                            onClicked: {
                                content.localCcCustomize = false;
                                content.localCcGroup = "home";
                                if (rootItem && rootItem.controlCenterCustomize !== undefined) rootItem.controlCenterCustomize = false;
                                if (rootItem && rootItem.controlCenterGroup !== undefined) rootItem.controlCenterGroup = "home";
                                rootItem.activeTab = -1;
                            }
                        }
                        IndicatorView { visible: rootItem.indicatorActive; rootItem: scene.rootItem; Layout.fillWidth: true; Layout.preferredHeight: 28 }
                        Text { renderType: Text.NativeRendering;
                            visible: !rootItem.indicatorActive
                            Layout.fillWidth: true
                            text: rootItem.indicatorActive ? rootItem.indicatorLabel + (rootItem.indicatorValue>=0 ? " · "+rootItem.indicatorValue+"%" : "") : scene.shownTab === -1 ? I18n.t(rootItem, "home.title") : [I18n.t(rootItem,"nav.media"), I18n.t(rootItem,"nav.notifications"), I18n.t(rootItem,"nav.sound"), I18n.t(rootItem,"nav.weather"), I18n.t(rootItem,"nav.calendar"), I18n.t(rootItem,"nav.ai"), I18n.t(rootItem,"tools.title"), rootItem.mediaDetailMode==="lyrics"?"Lyrics":"Up Next", I18n.t(rootItem,"nav.clipboard"), I18n.t(rootItem,"nav.apps"), I18n.t(rootItem,"game.title")][scene.shownTab]
                            color: Style.textPrimary; font.family: Style.fontText; font.pixelSize: Style.px(Style.sizeTitle, rootItem.setting("fontScale",115)); font.weight: Font.DemiBold
                        }
                        Text { renderType: Text.NativeRendering; visible: scene.shownTab === -1; text: rootItem.shortTimeString; color: Style.textSecondary; font.family: Style.fontNumbers; font.pixelSize: Style.px(Style.sizeLabel, rootItem.setting("fontScale",115)); font.features: ({ "tnum": 1 }) }
                        ControlCenterPagerDots {
                            id: scenePagerDots
                            objectName: "scenePagerDots"
                            visible: scene.shownTab !== -1 && !rootItem.indicatorActive
                            Layout.alignment: Qt.AlignVCenter
                            rootItem: scene.rootItem
                            activeGroup: (rootItem && rootItem.controlCenterGroup !== undefined) ? String(rootItem.controlCenterGroup) : content.localCcGroup
                            activeTab: scene.wantedTab
                            groupOrderSetting: content.effectiveGroupOrder
                            hiddenGroupsSetting: content.effectiveHiddenGroups
                            onEntrySelected: (groupId, tabId, stepDir) => content.applyPagerSelection(groupId, tabId, stepDir)
                            onStepRequested: stepDir => content.stepPagerFallback(stepDir)
                        }
                    }
                    Loader {
                        id: page
                        clip: true
                        Layout.fillWidth: true; Layout.fillHeight: true
                        transform: Translate { id: pageShift }
                        // Wait one frame after instantiation so layouts settle before sliding/fading in.
                        onLoaded: {
                            if (scene.opened && !rootItem.reduceMotion) {
                                page.opacity = 0;
                                pageShift.x = 14 * scene.pageSlideDir;
                                Qt.callLater(function() {
                                    if (scene.opened && !pageOut.running) pageIn.restart();
                                });
                            } else {
                                scene._headerFadingWithPage = false;
                                page.opacity = 1;
                                pageShift.x = 0;
                            }
                        }
                        sourceComponent: scene.shownTab === -1 ? hub : [media, notices, mixer, weather, calendar, ai, tools, mediaDetails, clipboard, launcher, gameView][scene.shownTab]
                    }
                }
            }
        }
        Rectangle {
            objectName: "pillFaceLayer"
            visible: scene.faceOpacity > 0.001
            anchors.fill: parent
            radius: scene.surfaceRadius
            color: "transparent"
            opacity: scene.faceOpacity
            PillFace {
                objectName: "transitionPillFace"
                mirror: true
                rootItem: scene.rootItem
                width: rootItem.compactWidth; height: rootItem.compactHeight
                anchors.horizontalCenter: parent.horizontalCenter
                y: Math.round(Math.max(0, Math.min(8, (parent.height - height) / 2)))
            }
        }
    }
    // Detached piece ("adadan parça kopması") visual overlay: pinches off the island's right-bottom
    // shoulder via an animated metaball bridge and glides smoothly downward as Control Center opens.
    Item {
        id: detachPieceLayer
        objectName: "detachPieceLayer"
        visible: !scene.alertOnly && !scene.indicatorOnly && scene.detachProgress > 0.002 && scene.detachProgress < 0.998
        anchors.fill: parent
        z: surface.z + 1
        enabled: false

        readonly property real t: scene.detachProgress
        function smooth(a, b, v) {
            const k = Math.max(0, Math.min(1, (v - a) / Math.max(0.0001, b - a)));
            return k * k * (3 - 2 * k);
        }
        readonly property real budT: smooth(0.0, 0.44, t)
        readonly property real glideT: smooth(0.42, 1.0, t)
        readonly property real neckFactor: t < 0.45 ? Math.max(0, 1 - smooth(0.18, 0.45, t)) * smooth(0.02, 0.14, t) : 0
        readonly property real fadeFactor: t < 0.08 ? smooth(0.0, 0.08, t) : t > 0.72 ? (1 - smooth(0.72, 1.0, t)) : 1.0

        readonly property real anchorRight: surface.x + (surface.width / 2) + (surface.width / 2) * scene.islandScale
        readonly property real anchorY: surface.y + Math.min(surface.height * scene.islandScale * 0.72, 220 * scene.islandScale)

        readonly property real budW: Math.round(32 + 46 * budT + 148 * glideT)
        readonly property real budH: Math.round(32 + 22 * budT + 96 * glideT)
        readonly property real budCenterX: anchorRight - 14 + 92 * budT - 96 * glideT
        readonly property real budCenterY: anchorY - 12 + 34 * budT + 160 * glideT

        opacity: fadeFactor

        Canvas {
            id: detachNeckCanvas
            anchors.fill: parent
            visible: detachPieceLayer.neckFactor > 0.01
            onPaint: {
                const ctx = getContext("2d");
                ctx.clearRect(0, 0, width, height);
                const k = detachPieceLayer.neckFactor;
                if (k <= 0.01) return;
                const ax = detachPieceLayer.anchorRight - 6;
                const ay = detachPieceLayer.anchorY;
                const bx = detachPieceLayer.budCenterX;
                const by = detachPieceLayer.budCenterY;
                const h1 = 19 * k + 6;
                const h2 = 15 * k + 4;
                const mx = (ax + bx) * 0.5;
                const my = (ay + by) * 0.5;
                const waist = Math.max(2, 14 * k * k);

                ctx.fillStyle = "#0b0b0e";
                ctx.beginPath();
                ctx.moveTo(ax, ay - h1);
                ctx.quadraticCurveTo(mx, my - waist, bx, by - h2);
                ctx.lineTo(bx, by + h2);
                ctx.quadraticCurveTo(mx, my + waist, ax, ay + h1);
                ctx.closePath();
                ctx.fill();
            }
        }

        GlassSurface {
            id: detachCapsule
            objectName: "detachCapsule"
            x: Math.round(detachPieceLayer.budCenterX - width / 2)
            y: Math.round(detachPieceLayer.budCenterY - height / 2)
            width: detachPieceLayer.budW
            height: detachPieceLayer.budH
            radius: Math.min(height / 2, Math.round(18 + 8 * detachPieceLayer.budT - 4 * detachPieceLayer.glideT))
            topCornerRadius: radius
            bottomCornerRadius: radius
            solid: true
            fillOpacity: 0.96
            outlineEnabled: true
            clip: true

            ColumnLayout {
                anchors.fill: parent
                anchors.margins: 10
                spacing: 5
                opacity: Math.max(0, Math.min(1, (detachPieceLayer.t - 0.16) / 0.25))

                RowLayout {
                    Layout.fillWidth: true; spacing: 5
                    Rectangle { width: 7; height: 7; radius: 3.5; color: "#30d158" }
                    Rectangle { Layout.fillWidth: true; implicitHeight: 6; radius: 3; color: "#d8ffffff" }
                }
                Rectangle { Layout.fillWidth: true; implicitHeight: 4; radius: 2; color: "#28ffffff"
                    Rectangle { width: parent.width * 0.68; height: parent.height; radius: 2; color: "#f0c36d" }
                }
                Rectangle {
                    visible: detachCapsule.height > 62
                    Layout.fillWidth: true; implicitHeight: 4; radius: 2; color: "#22ffffff"
                    Rectangle { width: parent.width * 0.44; height: parent.height; radius: 2; color: "#8ae5a6" }
                }
            }
        }
    }
    Component { id: gameView; GameView { rootItem: scene.rootItem } }
    // Tab change: the surface starts resizing at once, the old page fades out cleanly, then the new one fades and slides in.
    property int shownTab: rootItem.activeTab
    readonly property int wantedTab: rootItem.activeTab
    property int pageSlideDir: 1
    property bool _headerFadingWithPage: false
    // Going to the app search while another page (maybe with its own text field) is shown: take the keys here
    // until the search page has loaded and focused its field.
    onWantedTabChanged: {
        if (rootItem && rootItem.controlCenterStepDir !== undefined) {
            pageSlideDir = Number(rootItem.controlCenterStepDir) || 1;
        } else if (shownTab !== -1 && wantedTab === -1) {
            pageSlideDir = -1;
        } else if (shownTab === -1 && wantedTab >= 0) {
            pageSlideDir = 1;
        }
        if ((wantedTab === 9 || (wantedTab === -1 && rootItem.metaOpened === true)) && shownTab !== wantedTab && opened) scene.forceActiveFocus();
        switchPage();
    }
    function switchPage() {
        if (shownTab === wantedTab && !pageOut.running) return;
        scene._headerFadingWithPage = (shownTab === -1 && wantedTab >= 0) || (shownTab >= 0 && wantedTab === -1);
        pageIn.stop();
        const fastSearch = wantedTab === 9 && String(rootItem.launcherSeed || "") !== "";
        if (!opened || rootItem.reduceMotion || fastSearch) {
            pageOut.stop();
            scene._headerFadingWithPage = false;
            page.opacity = 1;
            pageShift.x = 0;
            pageShift.y = 0;
            shownTab = wantedTab;
            return;
        }
        if (pageOut.running) return;
        pageOut.restart();
    }
    ParallelAnimation {
        id: pageOut
        NumberAnimation { target: page; property: "opacity"; to: 0; duration: 75; easing.type: Easing.InCubic }
        NumberAnimation { target: pageShift; property: "x"; to: -12 * scene.pageSlideDir; duration: 75; easing.type: Easing.InCubic }
        onFinished: {
            page.opacity = 0;
            pageShift.x = 14 * scene.pageSlideDir;
            // Back on the page already shown (A -> B -> A): no load will follow, so fade it back here.
            if (scene.shownTab === scene.wantedTab) pageIn.restart();
            else scene.shownTab = scene.wantedTab;
        }
    }
    ParallelAnimation {
        id: pageIn
        NumberAnimation { target: page; property: "opacity"; from: 0; to: 1; duration: 180; easing.type: Easing.OutCubic }
        NumberAnimation { target: pageShift; property: "x"; from: 14 * scene.pageSlideDir; to: 0; duration: 185; easing.type: Easing.OutCubic }
        onFinished: scene._headerFadingWithPage = false
    }
    Component { id: hub; HomeView { rootItem: scene.rootItem } }
    Component { id: media; MediaView { rootItem: scene.rootItem } }
    Component { id: notices; NotificationsView { rootItem: scene.rootItem } }
    Component { id: mixer; SoundView { rootItem: scene.rootItem } }
    Component { id: weather; WeatherView { rootItem: scene.rootItem } }
    Component { id: calendar; CalendarView { rootItem: scene.rootItem } }
    Component { id: mediaDetails; MediaDetails { rootItem: scene.rootItem } }
    Component { id: tools; ToolsView { rootItem: scene.rootItem } }
    Component { id: clipboard; ClipboardView { rootItem: scene.rootItem } }
    Component { id: launcher; LauncherView { rootItem: scene.rootItem } }
    Component { id: ai; OllamaView { rootItem: scene.rootItem } }
}
