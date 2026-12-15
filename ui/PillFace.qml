import QtQuick
import QtQuick.Layouts
import QtQuick.Controls as QQC2
import QtQuick.Effects
import org.kde.kirigami as Kirigami
import "IslandStyle.js" as Style
import "I18n.js" as I18n
import "MediaStatus.js" as MediaStatus

Item {
    id: face
    required property var rootItem
    property bool mirror: false
    readonly property color dimInk: "#808080"
    readonly property int dayHour: Number(String(rootItem.shortTimeString).split(":")[0]) || 0
    readonly property bool nightWeather: dayHour < 6 || dayHour >= 21 || String(rootItem.weatherIcon).indexOf("night") >= 0
    readonly property bool rainWeather: /showers|rain|storm/.test(String(rootItem.weatherIcon))
    readonly property bool snowWeather: /snow|sleet|hail/.test(String(rootItem.weatherIcon))
    readonly property bool clearWeather: String(rootItem.weatherIcon).indexOf("clear") >= 0
    readonly property color weatherTint: rainWeather ? "#74c0fc" : snowWeather ? "#d8f3ff" : clearWeather ? (nightWeather ? "#ffd479" : "#ffd60a") : "#f2f2f7"
    readonly property string weatherGlyphName: String(rootItem.weatherIcon || "weather-clouds").replace(/-symbolic$/, "")
    readonly property string powerIcon: rootItem.compactPowerIcon !== undefined ? rootItem.compactPowerIcon : rootItem.powerSaver ? "leaf" : ""
    readonly property bool resting: (rootItem.pillResting === true || rootItem.gestureMinimized === true) && mode === "idle"
    readonly property bool quiet: rootItem.compactQuiet === true || rootItem.gestureMinimized === true
    // Only explicit live-broadcast flags indicate LIVE; DRM/VOD sites like Disney+ omitting mpris:length show elapsed or "—" instead of a bogus LIVE badge.
    readonly property bool mediaMetaFetching: rootItem.mediaMetaPending === true && !(Number(rootItem.mediaLengthUs) > 0)
    readonly property bool mediaLive: (rootItem.mediaIsLive === true) || MediaStatus.isLiveTitle(rootItem.currentPlayer ? rootItem.currentPlayer.track : "")
    readonly property string mediaTimeDisplayText: {
        if (mediaLive) return I18n.t(rootItem, "media.live_badge");
        const timelineOk = rootItem.mediaPositionKnown === true || rootItem.mediaPositionEstimated === true;
        const len = Number(rootItem.mediaLengthUs) || 0;
        const pos = Number(rootItem.mediaPositionUs) || 0;
        if (!(len > 0)) {
            if (timelineOk && pos > 0 && rootItem.formatMediaTime) return rootItem.formatMediaTime(pos);
            return "—";
        }
        if (!timelineOk) {
            return rootItem.formatMediaTime ? rootItem.formatMediaTime(len) : "—";
        }
        if (pos > len + 5000000) return rootItem.formatMediaTime ? rootItem.formatMediaTime(pos) : "—";
        return rootItem.formatMediaTime ? ("-" + rootItem.formatMediaTime(Math.max(0, len - pos))) : "";
    }
    readonly property real weatherPillOpacity: 0.78
    readonly property bool mediaHudOnly: rootItem.mediaFocusedHud === true
    readonly property bool aiBusy: (rootItem.activeAiAgents !== undefined ? rootItem.activeAiAgents.length > 0 : ((!!rootItem.assistant && rootItem.assistant.busy) || rootItem.externalAiActive === true))
    readonly property string aiLabel: (!!rootItem.assistant && rootItem.assistant.busy) ? "Thinking…" : String(rootItem.aiStatusLabel || rootItem.externalAiLabel || "Working…")
    // Layout switches immediately on foreground-app changes; the black surface springs afterwards.
    // Reveal only the portion of the face that fits, reserving the last 20px for its fade-in.
    readonly property real contentWidth: mode === "idle" ? idleRow.implicitWidth : Math.max(0, rootItem.compactWidth - 20)
    readonly property real bodyFit: (mode === "media" || mode === "gameMedia" || mode === "meeting") ? 1 : Math.max(0, Math.min(1, (width - contentWidth) / 20))
    readonly property bool alertActive: false
    readonly property bool detachedPassive: rootItem.detachedPassive !== undefined
        ? rootItem.detachedPassive === true
        : (rootItem.isPlaying === true || rootItem.gameContextActive === true || rootItem.gestureMinimized === true || rootItem.meetingContextActive === true)
    readonly property bool attachedIndicator: rootItem.indicatorActive === true && !detachedPassive
    readonly property bool meetingPill: !quiet && rootItem.meetingContextActive === true && rootItem.gameContextActive !== true && rootItem.gestureMinimized !== true
    readonly property bool meetingWithMedia: meetingPill && !!(rootItem && rootItem.isPlaying === true && rootItem.setting("showMedia", true))
    readonly property bool gameCompactMedia: !quiet && !meetingPill && rootItem.gameCompactMediaMode === true && rootItem.gameContextActive === true && rootItem.isPlaying === true && rootItem.setting("showMedia",true)
    readonly property bool callCamOn: !!(face.rootItem && (face.rootItem.meetingCameraActive === true || face.rootItem.cameraActive === true))
    readonly property bool callCamAvailable: !face.rootItem || face.rootItem.meetingCameraAvailable === undefined || face.rootItem.meetingCameraAvailable === true
    readonly property bool callScreenOn: !!(face.rootItem && (face.rootItem.meetingScreenShareActive === true || face.rootItem.screenRecording === true))
    readonly property bool callMicMuted: !!(face.rootItem && face.rootItem.audio && face.rootItem.audio.micMuted === true)
    readonly property bool callMicLive: !!(face.rootItem && face.rootItem.meetingMicActive === true)
    readonly property bool callMicOff: callMicMuted || !callMicLive
    readonly property bool callInGame: !!(face.rootItem && (face.rootItem.meetingInGameActive !== undefined ? face.rootItem.meetingInGameActive === true : face.rootItem.meetingDiscordInGame === true))
    readonly property color callAccent: (face.rootItem && face.rootItem.meetingBrandColor !== undefined) ? face.rootItem.meetingBrandColor : "#30d158"
    readonly property string callTitle: (face.rootItem && face.rootItem.meetingAppsText)
        ? String(face.rootItem.meetingAppsText)
        : ((face.rootItem && face.rootItem.meetingPillTitleText)
            ? String(face.rootItem.meetingPillTitleText)
            : ((face.rootItem && face.rootItem.meetingAppName) ? String(face.rootItem.meetingAppName) : I18n.t(face.rootItem,"call.meeting")))
    readonly property bool anyControlHovered: !face.mirror && (
        (typeof meetingControlZone !== "undefined" && meetingControlZone.ctrlHovered)
        || (typeof gameMeetingControlZone !== "undefined" && gameMeetingControlZone.ctrlHovered)
        || (typeof mediaMeetingControlZone !== "undefined" && mediaMeetingControlZone.ctrlHovered)
        || (typeof gameMediaMeetingControlZone !== "undefined" && gameMediaMeetingControlZone.ctrlHovered)
    )
    onAnyControlHoveredChanged: {
        if (!face.mirror && face.rootItem && face.rootItem.pillControlHovered !== undefined) {
            face.rootItem.pillControlHovered = anyControlHovered;
        }
    }
    onVisibleChanged: {
        if (!visible && !face.mirror && face.rootItem && face.rootItem.pillControlHovered === true) {
            face.rootItem.pillControlHovered = false;
        }
    }
    function pointInMeetingControls(pt) {
        if (mirror) return false;
        const zones = [
            meetingControlZone,
            gameMeetingControlZone,
            mediaMeetingControlZone,
            gameMediaMeetingControlZone
        ];
        for (let i = 0; i < zones.length; i++) {
            const z = zones[i];
            if (!z || !z.visible) continue;
            let cur = z;
            let vis = true;
            while (cur && cur !== face) {
                if (!cur.visible) { vis = false; break; }
                cur = cur.parent;
            }
            if (!vis) continue;
            const p = z.mapFromItem(face, pt.x, pt.y);
            if (p.x >= 0 && p.x <= z.width && p.y >= 0 && p.y <= z.height) return true;
        }
        return false;
    }
    component PillMeetingToggles: Item {
        id: pmt
        property string objectPrefix: "meetingPill"
        property bool showScreen: false
        property int buttonWidth: 20
        property bool activeHoverEnabled: false
        readonly property bool ctrlHovered: pmt.activeHoverEnabled && pmt.visible && (pmtHover.hovered || (pmtScreenBtn.visible && pmtScreenBtn.hovered) || pmtCamBtn.hovered || pmtMicBtn.hovered)
        z: 5
        implicitWidth: ((pmtScreenBtn.visible ? 1 : 0) + 2) * pmt.buttonWidth
        HoverHandler {
            id: pmtHover
            enabled: pmt.activeHoverEnabled
            acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad | PointerDevice.Stylus
            onHoveredChanged: {
                if (hovered && face.rootItem && typeof face.rootItem.markPillControlActivity === "function") {
                    face.rootItem.markPillControlActivity();
                }
            }
        }
        Row {
            id: pmtRow
            anchors.centerIn: parent
            height: parent.height
            spacing: 0
            QQC2.AbstractButton {
                id: pmtScreenBtn
                objectName: pmt.objectPrefix + "ScreenBtn"
                visible: pmt.showScreen && face.callScreenOn
                enabled: !face.mirror
                implicitWidth: pmt.buttonWidth
                width: pmt.buttonWidth; height: pmtRow.height
                padding: 0
                focusPolicy: Qt.NoFocus
                hoverEnabled: true
                Accessible.name: "Paylaşılan ekran önizlemesi"
                onHoveredChanged: if (!face.mirror && hovered && face.rootItem && typeof face.rootItem.markPillControlActivity === "function") face.rootItem.markPillControlActivity()
                onPressed: if (face.rootItem && typeof face.rootItem.markPillControlActivity === "function") face.rootItem.markPillControlActivity()
                onClicked: if (face.rootItem && typeof face.rootItem.toggleScreenPreview === "function") face.rootItem.toggleScreenPreview()
                background: Rectangle {
                    anchors.centerIn: parent
                    width: Math.min(18, pmtScreenBtn.width - 2); height: 18
                    radius: 9
                    color: pmtScreenBtn.down ? "#4de0524a"
                        : pmtScreenBtn.hovered ? "#2ee0524a" : "#18ffffff"
                }
                contentItem: Item {
                    IslandIcon {
                        objectName: pmt.objectPrefix + "ScreenStatus"
                        anchors.centerIn: parent
                        width: 13; height: 13
                        iconName: "screen-share"
                        tint: Style.danger
                    }
                }
            }
            QQC2.AbstractButton {
                id: pmtCamBtn
                objectName: pmt.objectPrefix + "CamBtn"
                enabled: !face.mirror
                implicitWidth: pmt.buttonWidth
                width: pmt.buttonWidth; height: pmtRow.height
                padding: 0
                focusPolicy: Qt.NoFocus
                hoverEnabled: true
                Accessible.name: !face.callCamAvailable ? "No camera connected" : (face.callCamOn ? I18n.t(face.rootItem,"call.cam_off") : I18n.t(face.rootItem,"call.cam_on"))
                onHoveredChanged: if (!face.mirror && hovered && face.rootItem && typeof face.rootItem.markPillControlActivity === "function") face.rootItem.markPillControlActivity()
                onPressed: if (face.rootItem && typeof face.rootItem.markPillControlActivity === "function") face.rootItem.markPillControlActivity()
                onClicked: if (face.rootItem && typeof face.rootItem.toggleMeetingCamera === "function") face.rootItem.toggleMeetingCamera()
                background: Rectangle {
                    anchors.centerIn: parent
                    width: Math.min(18, pmtCamBtn.width - 2); height: 18
                    radius: 9
                    color: pmtCamBtn.down ? Style.fillPress
                        : pmtCamBtn.hovered ? Style.fillHover : "#18ffffff"
                }
                contentItem: Item {
                    IslandIcon {
                        objectName: pmt.objectPrefix + "CamStatus"
                        anchors.centerIn: parent
                        width: 13; height: 13
                        iconName: face.callCamOn ? "video" : "video-off"
                        tint: face.callCamOn ? "#30d158" : Style.textPrimary
                        opacity: face.callCamOn ? 1.0 : (face.callCamAvailable ? 0.92 : 0.68)
                    }
                }
            }
            QQC2.AbstractButton {
                id: pmtMicBtn
                objectName: pmt.objectPrefix + "MicBtn"
                enabled: !face.mirror
                implicitWidth: pmt.buttonWidth
                width: pmt.buttonWidth; height: pmtRow.height
                padding: 0
                focusPolicy: Qt.NoFocus
                hoverEnabled: true
                Accessible.name: face.callMicMuted ? I18n.t(face.rootItem,"sound.mic_on") : I18n.t(face.rootItem,"sound.mic_muted")
                onHoveredChanged: if (!face.mirror && hovered && face.rootItem && typeof face.rootItem.markPillControlActivity === "function") face.rootItem.markPillControlActivity()
                onPressed: if (face.rootItem && typeof face.rootItem.markPillControlActivity === "function") face.rootItem.markPillControlActivity()
                onClicked: {
                    if (face.rootItem) {
                        if (typeof face.rootItem.togglePillMic === "function") face.rootItem.togglePillMic();
                        else {
                            if (typeof face.rootItem.markPillControlActivity === "function") face.rootItem.markPillControlActivity();
                            if (face.rootItem.audio && typeof face.rootItem.audio.toggleMicMute === "function") face.rootItem.audio.toggleMicMute();
                        }
                    }
                }
                background: Rectangle {
                    anchors.centerIn: parent
                    width: Math.min(18, pmtMicBtn.width - 2); height: 18
                    radius: 9
                    color: pmtMicBtn.down ? Style.fillPress
                        : pmtMicBtn.hovered ? (face.callMicOff ? "#33ff453a" : Style.fillHover) : "#18ffffff"
                }
                contentItem: Item {
                    IslandIcon {
                        objectName: pmt.objectPrefix + "MicStatus"
                        anchors.centerIn: parent
                        width: 13; height: 13
                        iconName: face.callMicOff ? "mic-off" : "mic"
                        tint: face.callMicOff ? Style.danger : "#30d158"
                    }
                }
            }
        }
    }
    readonly property bool showPrayerPill: !face.quiet && !face.resting && (!face.rootItem || face.rootItem.gestureMinimized !== true) && !!(face.rootItem && face.rootItem.prayerPillVisible === true && String(face.rootItem.prayerPillText || "") !== "")
    component PrayerPillChip: Row {
        id: pchip
        property string objectPrefix: "prayerPill"
        readonly property real numScale: face.rootItem ? face.rootItem.setting("fontScale", 115) : 115
        readonly property color warmGold: "#f0c36d"
        readonly property string badgeText: (face.rootItem && face.rootItem.prayerPillText !== undefined) ? String(face.rootItem.prayerPillText || "") : ""
        spacing: 4
        IslandIcon {
            anchors.verticalCenter: parent.verticalCenter
            width: 13; height: 13
            iconName: "mosque"
            tint: pchip.warmGold
        }
        Text {
            objectName: pchip.objectPrefix + "Text"
            anchors.verticalCenter: parent.verticalCenter
            width: Math.min(implicitWidth, 144)
            text: pchip.badgeText
            textFormat: Text.PlainText
            color: pchip.warmGold
            font.family: Style.fontNumbers
            font.pixelSize: Style.px(10, pchip.numScale)
            font.weight: Font.DemiBold
            font.features: ({ "tnum": 1 })
            elide: Text.ElideRight
            maximumLineCount: 1
        }
    }
    readonly property string mode: quiet ? "idle" : attachedIndicator ? "indicator" : meetingPill ? "meeting" : gameCompactMedia ? "gameMedia" : rootItem.isPlaying && rootItem.setting("showMedia",true) ? "media" : "idle"
    component RhythmMark: AudioBarsMark {
        rootItem: face.rootItem
    }
    component GameCallMeta: Row {
        id: gcm
        property string prefix: "gamePillMeeting"
        property string rosterObjectName: "gamePillDiscordRoster"
        property bool compactName: false
        property real maxNameWidth: 82
        property bool showRoster: false
        spacing: 4
        readonly property real numScale: face.rootItem ? face.rootItem.setting("fontScale", 115) : 115
        MeetingLogo {
            objectName: gcm.prefix + "Logo"
            anchors.verticalCenter: parent.verticalCenter
            width: 13; height: 13
            platform: (face.rootItem && face.rootItem.meetingPlatform !== undefined) ? String(face.rootItem.meetingPlatform || "") : ""
            appName: (face.rootItem && face.rootItem.meetingAppName !== undefined) ? String(face.rootItem.meetingAppName || I18n.t(face.rootItem,"call.meeting")) : I18n.t(face.rootItem,"call.meeting")
            clientApp: (face.rootItem && face.rootItem.meetingClientApp !== undefined) ? String(face.rootItem.meetingClientApp || "") : ""
            detail: (face.rootItem && face.rootItem.meetingLogoDetail !== undefined) ? String(face.rootItem.meetingLogoDetail || "") : ((face.rootItem && face.rootItem.meetingDetailText !== undefined) ? String(face.rootItem.meetingDetailText || "") : "")
            Rectangle {
                visible: !!(face.rootItem && (face.rootItem.buzzActive === true || face.rootItem.meetingRecordingActive === true))
                width: 5; height: 5; radius: 2.5
                anchors.right: parent.right; anchors.top: parent.top
                anchors.rightMargin: -1; anchors.topMargin: -1
                color: Style.danger
                border.width: 1; border.color: "#101010"
            }
        }
        DiscordRoster {
            objectName: gcm.rosterObjectName
            visible: gcm.showRoster
            anchors.verticalCenter: parent.verticalCenter
            rootItem: face.rootItem
            compact: true
            mini: true
            mirror: face.mirror
            accentColor: face.callAccent
        }
        readonly property bool showCallName: face.callTitle !== "" && (!face.rootItem || face.rootItem.meetingCallOnlyPill === undefined ? ((String((face.rootItem && face.rootItem.meetingPlatform) || "") !== "discord" && String((face.rootItem && face.rootItem.meetingPlatform) || "") !== "call") || !!(face.rootItem && face.rootItem.meetingAppsText && String(face.rootItem.meetingAppsText).indexOf(" + ") >= 0)) : face.rootItem.meetingCallOnlyPill !== true)
        Text {
            objectName: gcm.prefix + "Name"
            visible: gcm.showCallName
            anchors.verticalCenter: parent.verticalCenter
            width: Math.min(implicitWidth, gcm.maxNameWidth)
            text: face.callTitle
            textFormat: Text.PlainText
            elide: Text.ElideRight
            maximumLineCount: 1
            color: face.callAccent
            font.family: Style.fontText
            font.pixelSize: Style.px(gcm.compactName ? 9.5 : 10, gcm.numScale)
            font.weight: Font.Medium
        }
        Text {
            objectName: gcm.prefix + "Elapsed"
            visible: !!(face.rootItem && (face.rootItem.meetingElapsedText || "") !== "")
            anchors.verticalCenter: parent.verticalCenter
            text: (face.rootItem && face.rootItem.meetingElapsedText) ? String(face.rootItem.meetingElapsedText) : "00:00"
            textFormat: Text.PlainText
            color: face.callAccent
            font.family: Style.fontNumbers
            font.pixelSize: Style.px(gcm.compactName ? 9.5 : 10, gcm.numScale)
            font.weight: Font.DemiBold
            font.features: ({ "tnum": 1 })
            maximumLineCount: 1
        }
        RhythmMark {
            objectName: gcm.prefix + "Rhythm"
            visible: !gcm.showRoster
            active: parent.visible && visible
            barColor: face.callAccent
            width: gcm.compactName ? 13 : 14
            height: Math.min(20, Math.max(15, rootItem.compactHeight - 12))
            anchors.verticalCenter: parent.verticalCenter
        }
    }
    // Running assistant or external AI agent: brand-accurate animated logo without static cloud or star glyphs; click opens chat.
    readonly property string aiAgent: (!!rootItem.assistant && rootItem.assistant.busy) ? "Ollama" : String(rootItem.externalAiAgent || "")
    readonly property string aiState: (!!rootItem.assistant && rootItem.assistant.busy) ? "thinking" : String(rootItem.externalAiState || "working")
    readonly property var aiAgents: {
        if (rootItem && rootItem.activeAiAgents && rootItem.activeAiAgents.length > 0) return rootItem.activeAiAgents;
        if (!face.aiBusy) return [];
        return [{ agent: face.aiAgent || "Ollama", state: face.aiState || "working", label: face.aiLabel }];
    }
    component AiMark: QQC2.AbstractButton {
        id: aiMark
        objectName: face.mirror ? "mirrorAiMark" : "aiMark"
        enabled: !face.mirror
        implicitWidth: Math.max(20, aiLogoRow.implicitWidth + 2); implicitHeight: 18
        width: implicitWidth; height: implicitHeight
        text: face.aiLabel
        Accessible.name: "Yapay zeka: " + face.aiAgents.map(a => a.agent).join(", ") + " " + face.aiLabel
        background: Item {}
        contentItem: Item {
            implicitWidth: aiLogoRow.implicitWidth
            implicitHeight: 18
            Row {
                id: aiLogoRow
                anchors.centerIn: parent
                spacing: 4
                Repeater {
                    model: face.aiAgents
                    delegate: AiLogoMark {
                        required property var modelData
                        required property int index
                        objectName: index === 0 ? (face.mirror ? "mirrorAiLogoMark" : "aiLogoMark") : ((face.mirror ? "mirrorAiLogoMark_" : "aiLogoMark_") + index)
                        anchors.verticalCenter: parent.verticalCenter
                        markSize: 18
                        agent: String(modelData && modelData.agent || "Ollama")
                        stateName: String(modelData && modelData.state || "working")
                        animated: aiMark.visible && !face.rootItem.reduceMotion && !(face.rootItem && face.rootItem.mediaOverlayVisible === true && face.mirror)
                        accentColor: Style.gold
                    }
                }
            }
        }
        onClicked: face.rootItem.openTab(5)
    }
        IndicatorView { visible: face.mode === "indicator"; rootItem: face.rootItem; anchors.fill: parent; anchors.leftMargin: 14; anchors.rightMargin: 14; anchors.topMargin: 6; anchors.bottomMargin: 6 }
        // Idle: the clock (and date), centred. Resting (after the idle delay): the clock alone, narrower.
        // CompactMetrics.qml, used by main.qml, reserves exactly this row plus 14 px on each side.
        Row {
            id: idleRow
            objectName: face.mirror ? "mirrorIdleRow" : "idleRow"
            visible: face.mode === "idle"
            opacity: visible ? 1 : 0
            anchors.centerIn: parent
            spacing: 6
            // Weather glyph tinted by time of day / rain / snow. Kirigami.Icon's own mask colouring is not applied
            // inside the panel (the pill showed white there, tinted only in the island's mirror), so the icon is
            // Weather icon rendered with full-color artwork
            Item {
                objectName: "pillWeatherIcon"
                visible: !!rootItem.weatherIcon && !face.resting
                anchors.verticalCenter: parent.verticalCenter
                width: 19; height: 19
                WeatherGlyph {
                    anchors.fill: parent
                    iconName: rootItem.weatherIcon
                    dimmedNight: face.nightWeather
                    subtleOpacity: face.weatherPillOpacity
                    animated: !(face.rootItem && face.rootItem.reduceMotion) && !(face.rootItem && face.rootItem.mediaOverlayVisible === true && face.mirror)
                }
            }
            ClockDateGroup {
                id: idleClockGroup
                rootItem: face.rootItem
                clockObjectName: face.mirror ? "mirrorClock" : "pillClock"
                compact: rootItem.gestureMinimized === true
                showDate: !face.resting
                anchors.verticalCenter: parent.verticalCenter
            }
            Row {
                id: gamePillStrip
                objectName: face.mirror ? "mirrorGameStrip" : "gamePillStrip"
                readonly property var gt: face.rootItem && face.rootItem.gameTelemetry ? face.rootItem.gameTelemetry : ({})
                readonly property bool splitHud: face.rootItem && face.rootItem.gameHudSplitActive === true
                readonly property bool hasTelemetry: gt && Number(gt.cpuPercent) >= 0
                readonly property bool discordInGame: !!(face.rootItem && (face.rootItem.meetingRosterInGame === true || face.rootItem.meetingDiscordInGame === true))
                readonly property bool meetingInGame: face.callInGame
                readonly property bool active: face.resting && face.rootItem && face.rootItem.gameContextActive === true && rootItem.gestureMinimized !== true && (splitHud || hasTelemetry || discordInGame || meetingInGame)
                readonly property int cpuPct: hasTelemetry ? Math.round(Number(gt.cpuPercent)) : -1
                readonly property int cpuTemp: gt && Number(gt.cpuTemp) > 0 ? Math.round(Number(gt.cpuTemp)) : -1
                readonly property int gpuPct: gt && Number(gt.gpuPercent) >= 0 ? Math.round(Number(gt.gpuPercent)) : -1
                readonly property int gpuTemp: gt && Number(gt.gpuTemp) > 0 ? Math.round(Number(gt.gpuTemp)) : -1
                readonly property string modeKey: String((gt && gt.platformProfile) || (face.rootItem && face.rootItem.compactPowerProfile) || "")
                readonly property string modeIcon: modeKey === "performance" ? "performance" : (modeKey === "quiet" || modeKey === "power-saver") ? "leaf" : modeKey === "balanced" ? "balanced" : ""
                readonly property real numScale: face.rootItem ? face.rootItem.setting("fontScale", 115) : 115
                visible: active
                anchors.verticalCenter: parent.verticalCenter
                spacing: 6
                IslandIcon {
                    anchors.verticalCenter: parent.verticalCenter
                    width: 12; height: 12
                    iconName: "gamepad"
                    tint: Style.gold
                    opacity: 0.85
                }
                Rectangle {
                    visible: !gamePillStrip.splitHud && gamePillStrip.cpuPct >= 0
                    anchors.verticalCenter: parent.verticalCenter
                    width: 1; height: 10
                    color: "#38383f"
                }
                Text {
                    objectName: face.mirror ? "mirrorGameCpuText" : "gamePillCpuText"
                    visible: !gamePillStrip.splitHud && gamePillStrip.cpuPct >= 0
                    anchors.verticalCenter: parent.verticalCenter
                    text: "CPU " + gamePillStrip.cpuPct + "%" + (gamePillStrip.cpuTemp > 0 ? " " + gamePillStrip.cpuTemp + "°" : "")
                    textFormat: Text.PlainText
                    color: gamePillStrip.cpuTemp >= 88 ? "#ff453a" : gamePillStrip.cpuTemp >= 80 ? "#ff9f0a" : Style.textPrimary
                    font.family: Style.fontNumbers
                    font.pixelSize: Style.px(9.5, gamePillStrip.numScale)
                    font.weight: Font.DemiBold
                    font.features: ({ "tnum": 1 })
                }
                Text {
                    objectName: face.mirror ? "mirrorGameGpuText" : "gamePillGpuText"
                    visible: !gamePillStrip.splitHud && (gamePillStrip.gpuPct >= 0 || gamePillStrip.gpuTemp > 0)
                    anchors.verticalCenter: parent.verticalCenter
                    text: "GPU " + (gamePillStrip.gpuPct >= 0 ? gamePillStrip.gpuPct + "%" : "") + (gamePillStrip.gpuTemp > 0 ? (gamePillStrip.gpuPct >= 0 ? " " : "") + gamePillStrip.gpuTemp + "°" : "")
                    textFormat: Text.PlainText
                    color: gamePillStrip.gpuTemp >= 85 ? "#ff453a" : gamePillStrip.gpuTemp >= 78 ? "#ff9f0a" : Style.textPrimary
                    font.family: Style.fontNumbers
                    font.pixelSize: Style.px(9.5, gamePillStrip.numScale)
                    font.weight: Font.DemiBold
                    font.features: ({ "tnum": 1 })
                }
                IslandIcon {
                    objectName: face.mirror ? "mirrorGameModeIcon" : "gamePillModeIcon"
                    visible: gamePillStrip.modeIcon !== ""
                    anchors.verticalCenter: parent.verticalCenter
                    width: 12; height: 12
                    iconName: gamePillStrip.modeIcon || "balanced"
                    tint: gamePillStrip.modeIcon === "performance" ? "#ff9f0a" : gamePillStrip.modeIcon === "leaf" ? "#30d158" : "#d1d1d6"
                    opacity: 0.85
                }
                Rectangle {
                    visible: gamePillStrip.discordInGame || gamePillStrip.meetingInGame
                    anchors.verticalCenter: parent.verticalCenter
                    width: 1; height: 10
                    color: "#38383f"
                }
                GameCallMeta {
                    objectName: face.mirror ? "mirrorGamePillMeetingMeta" : "gamePillMeetingMeta"
                    visible: gamePillStrip.meetingInGame || gamePillStrip.discordInGame
                    anchors.verticalCenter: parent.verticalCenter
                    prefix: face.mirror ? "mirrorGamePillMeeting" : "gamePillMeeting"
                    rosterObjectName: face.mirror ? "mirrorGameDiscordRoster" : "gamePillDiscordRoster"
                    showRoster: gamePillStrip.discordInGame
                    compactName: false
                    maxNameWidth: 82
                }
                PillMeetingToggles {
                    id: gameMeetingControlZone
                    objectName: face.mirror ? "mirrorGameMeetingControlZone" : "gameMeetingControlZone"
                    visible: gamePillStrip.meetingInGame
                    anchors.verticalCenter: parent.verticalCenter
                    height: Math.max(20, face.height)
                    objectPrefix: face.mirror ? "mirrorGameMeeting" : "gamePillMeeting"
                    buttonWidth: 20
                    activeHoverEnabled: !face.mirror && gamePillStrip.visible && visible
                }
            }
            // Approaching ezan / unprayed reminder + direct Kıldım button.
            Rectangle {
                visible: face.showPrayerPill
                anchors.verticalCenter: parent.verticalCenter
                width: 1; height: 12
                color: "#36ffffff"
            }
            PrayerPillChip {
                id: idlePrayerChip
                objectName: face.mirror ? "mirrorIdlePrayerChip" : "idlePrayerChip"
                visible: face.showPrayerPill
                anchors.verticalCenter: parent.verticalCenter
                objectPrefix: face.mirror ? "mirrorIdlePrayer" : "idlePrayer"
            }
            // Power saver on: a white leaf.
            IslandIcon { visible: face.powerIcon.length > 0 && !face.resting; anchors.verticalCenter: parent.verticalCenter; width: 14; height: 14; iconName: face.powerIcon; tint: face.dimInk }
            AiMark { visible: !face.quiet && face.aiBusy; anchors.verticalCenter: parent.verticalCenter }
            PillDots { enabled: !face.mirror; visible: !face.quiet; rootItem: face.rootItem; anchors.verticalCenter: parent.verticalCenter }
        }
        // Active Meeting: normal closed pill info + branded logo + Toplantı + timer + green waveform + naked hover toggles
        RowLayout {
            id: meetingRow
            objectName: face.mirror ? "mirrorMeetingRow" : "meetingRow"
            visible: face.mode === "meeting"
            anchors.fill: parent
            anchors.leftMargin: 11; anchors.rightMargin: 11
            spacing: 4
            readonly property real numScale: face.rootItem ? face.rootItem.setting("fontScale", 115) : 115
            readonly property color accentColor: face.rootItem && face.rootItem.meetingBrandColor !== undefined ? face.rootItem.meetingBrandColor : "#30d158"
            readonly property bool camOn: !!(face.rootItem && (face.rootItem.meetingCameraActive === true || face.rootItem.cameraActive === true))
            readonly property bool camAvailable: !face.rootItem || face.rootItem.meetingCameraAvailable === undefined || face.rootItem.meetingCameraAvailable === true
            readonly property bool screenOn: !!(face.rootItem && (face.rootItem.meetingScreenShareActive === true || face.rootItem.screenRecording === true))
            readonly property bool micMuted: !!(face.rootItem && face.rootItem.audio && face.rootItem.audio.micMuted === true)
            readonly property bool micLive: !!(face.rootItem && face.rootItem.meetingMicActive === true)
            readonly property bool micOff: micMuted || !micLive
            readonly property int participants: face.rootItem && Number(face.rootItem.meetingParticipantCount) > 0 ? Number(face.rootItem.meetingParticipantCount) : 0
            readonly property bool showDiscordRoster: !!(face.rootItem && (face.rootItem.meetingShowRoster === true || face.rootItem.meetingShowDiscordRoster === true))

            // 1. Normal closed pill info (weather + full clock + date)
            Item {
                objectName: face.mirror ? "mirrorMeetingWeatherIcon" : "pillMeetingWeatherIcon"
                visible: !!rootItem.weatherIcon && face.mode === "meeting"
                Layout.preferredWidth: 17; Layout.preferredHeight: 17
                Layout.alignment: Qt.AlignVCenter
                WeatherGlyph {
                    anchors.fill: parent
                    iconName: rootItem.weatherIcon
                    dimmedNight: face.nightWeather
                    subtleOpacity: face.weatherPillOpacity
                    animated: !(face.rootItem && face.rootItem.reduceMotion) && !(face.rootItem && face.rootItem.mediaOverlayVisible === true && face.mirror)
                }
            }
            ClockDateGroup {
                rootItem: face.rootItem
                clockObjectName: face.mirror ? "mirrorMeetingClock" : "meetingPillClock"
                compact: false
                showClock: !face.rootItem || face.rootItem.setting("showClock", true)
                showDate: !face.rootItem || face.rootItem.setting("showDate", true)
                Layout.alignment: Qt.AlignVCenter
            }
            Rectangle {
                visible: !!rootItem.weatherIcon || !face.rootItem || face.rootItem.setting("showClock", true) || face.rootItem.setting("showDate", true)
                Layout.preferredWidth: 1; Layout.preferredHeight: 13
                Layout.alignment: Qt.AlignVCenter
                color: "#36ffffff"
            }

            // 2. App logo + media-style Medium meeting title + participants + per-app timer + waveform
            MeetingLogo {
                id: meetingPillGlyph
                objectName: face.mirror ? "mirrorMeetingGlyph" : "meetingPillGlyph"
                platform: (face.rootItem && face.rootItem.meetingPlatform !== undefined) ? String(face.rootItem.meetingPlatform || "") : ""
                appName: (face.rootItem && face.rootItem.meetingAppName !== undefined) ? String(face.rootItem.meetingAppName || I18n.t(face.rootItem,"call.meeting")) : I18n.t(face.rootItem,"call.meeting")
                clientApp: (face.rootItem && face.rootItem.meetingClientApp !== undefined) ? String(face.rootItem.meetingClientApp || "") : ""
                detail: (face.rootItem && face.rootItem.meetingLogoDetail !== undefined) ? String(face.rootItem.meetingLogoDetail || "") : ((face.rootItem && face.rootItem.meetingDetailText !== undefined) ? String(face.rootItem.meetingDetailText || "") : "")
                Layout.preferredWidth: 15; Layout.preferredHeight: 15
                Layout.alignment: Qt.AlignVCenter
                Rectangle {
                    objectName: face.mirror ? "mirrorMeetingPillBuzzDot" : "meetingPillBuzzDot"
                    visible: !!(face.rootItem && face.rootItem.buzzActive === true)
                    width: 6; height: 6; radius: 3
                    anchors.right: parent.right; anchors.top: parent.top
                    anchors.rightMargin: -1; anchors.topMargin: -1
                    color: Style.danger
                    border.width: 1.2; border.color: "#101010"
                    SequentialAnimation on opacity {
                        running: !!(face.rootItem && face.rootItem.buzzActive === true && face.rootItem.reduceMotion !== true) && face.mode === "meeting"
                        loops: Animation.Infinite
                        NumberAnimation { to: 0.35; duration: 750; easing.type: Easing.InOutSine }
                        NumberAnimation { to: 1.0; duration: 750; easing.type: Easing.InOutSine }
                    }
                }
            }
            DiscordRoster {
                id: meetingDiscordRoster
                objectName: face.mirror ? "mirrorDiscordPillRoster" : "discordPillRoster"
                visible: meetingRow.showDiscordRoster
                rootItem: face.rootItem
                compact: true
                mirror: face.mirror
                accentColor: meetingRow.accentColor
                Layout.alignment: Qt.AlignVCenter
            }
            Item {
                id: meetingTitleClip
                objectName: face.mirror ? "mirrorMeetingTitleClip" : "meetingTitleClip"
                visible: !meetingRow.showDiscordRoster || (!!face.rootItem && String(face.rootItem.meetingPlatform || "") !== "discord" && String(face.rootItem.meetingPlatform || "") !== "call")
                Layout.fillWidth: true
                Layout.minimumWidth: 40
                Layout.maximumWidth: face.meetingWithMedia ? 148 : 9999
                Layout.preferredHeight: 20
                clip: true
                readonly property string meetingText: (face.rootItem && face.rootItem.meetingPillTitleText !== undefined && face.rootItem.meetingPillTitleText)
                    ? String(face.rootItem.meetingPillTitleText)
                    : ((face.rootItem && face.rootItem.meetingAppName) ? String(face.rootItem.meetingAppName) : I18n.t(face.rootItem,"call.meeting"))
                readonly property bool shouldScroll: face.mode === "meeting" && (!face.rootItem || face.rootItem.reduceMotion !== true) && meetingMarqueePrimary.implicitWidth > width && width > 20
                Text {
                    id: meetingStaticTitle
                    objectName: face.mirror ? "mirrorMeetingAppText" : "meetingPillAppText"
                    visible: !meetingTitleClip.shouldScroll
                    anchors.left: parent.left; anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter
                    text: meetingTitleClip.meetingText
                    textFormat: Text.PlainText
                    color: meetingRow.accentColor
                    font.family: Style.fontText
                    font.pixelSize: Style.px(10.5, meetingRow.numScale)
                    font.weight: Font.Medium
                    elide: Text.ElideRight
                    maximumLineCount: 1
                }
                Row {
                    id: meetingMarqueeRow
                    visible: meetingTitleClip.shouldScroll
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 24
                    x: (face.rootItem && face.rootItem.livePillState) ? face.rootItem.livePillState.titleOffset(meetingMarqueePrimary.implicitWidth, meetingTitleClip.width) : 0
                    Text {
                        id: meetingMarqueePrimary
                        objectName: face.mirror ? "mirrorMeetingMarqueeText" : "meetingPillMarqueeText"
                        text: meetingTitleClip.meetingText
                        textFormat: Text.PlainText
                        color: meetingRow.accentColor
                        font.family: Style.fontText
                        font.pixelSize: Style.px(10.5, meetingRow.numScale)
                        font.weight: Font.Medium
                    }
                    Text {
                        visible: meetingTitleClip.shouldScroll && meetingMarqueePrimary.implicitWidth > meetingTitleClip.width && meetingTitleClip.width > 0
                        text: meetingTitleClip.meetingText
                        textFormat: Text.PlainText
                        color: meetingRow.accentColor
                        font.family: Style.fontText
                        font.pixelSize: Style.px(10.5, meetingRow.numScale)
                        font.weight: Font.Medium
                    }
                }
            }
            Row {
                objectName: face.mirror ? "mirrorMeetingParticipants" : "meetingPillParticipants"
                visible: meetingRow.participants > 0 && !meetingRow.showDiscordRoster
                Layout.alignment: Qt.AlignVCenter
                spacing: 2
                IslandIcon {
                    anchors.verticalCenter: parent.verticalCenter
                    width: 10; height: 10
                    iconName: "users"
                    tint: Style.textSecondary
                }
                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    text: String(meetingRow.participants)
                    textFormat: Text.PlainText
                    color: Style.textSecondary
                    font.family: Style.fontNumbers
                    font.pixelSize: Style.px(10, meetingRow.numScale)
                    font.weight: Font.DemiBold
                    font.features: ({ "tnum": 1 })
                }
            }
            Text {
                id: meetingPillElapsedText
                objectName: face.mirror ? "mirrorMeetingElapsedText" : "meetingPillElapsedText"
                Layout.alignment: Qt.AlignVCenter
                text: (face.rootItem && face.rootItem.meetingElapsedText) ? String(face.rootItem.meetingElapsedText) : "00:00"
                textFormat: Text.PlainText
                color: meetingRow.accentColor
                font.family: Style.fontNumbers
                font.pixelSize: Style.px(10, meetingRow.numScale)
                font.weight: Font.DemiBold
                font.features: ({ "tnum": 1 })
                maximumLineCount: 1
            }
            RhythmMark {
                objectName: face.mirror ? "mirrorMeetingRhythm" : "meetingPillRhythm"
                visible: face.mode === "meeting" && !meetingRow.showDiscordRoster
                active: meetingRow.visible
                barColor: meetingRow.accentColor
                Layout.preferredWidth: 14; Layout.preferredHeight: Math.min(22, Math.max(16, rootItem.compactHeight - 10))
                Layout.alignment: Qt.AlignVCenter
            }
            Rectangle {
                visible: face.meetingWithMedia
                Layout.preferredWidth: 1; Layout.preferredHeight: 12
                Layout.alignment: Qt.AlignVCenter
                color: "#2cffffff"
            }
            Row {
                id: meetingMediaCluster
                objectName: face.mirror ? "mirrorMeetingMediaCluster" : "meetingMediaCluster"
                visible: face.meetingWithMedia
                Layout.alignment: Qt.AlignVCenter
                spacing: 4
                readonly property real numScale: face.rootItem ? face.rootItem.setting("fontScale", 115) : 115
                Item {
                    anchors.verticalCenter: parent.verticalCenter
                    width: 16; height: 16
                    Rectangle {
                        anchors.fill: parent; radius: 4; color: Style.solidHigh
                        visible: meetingMediaThumb.status !== Image.Ready
                    }
                    Image {
                        id: meetingMediaThumb
                        anchors.fill: parent; fillMode: Image.PreserveAspectCrop; asynchronous: true
                        sourceSize: Qt.size(64, 64)
                        source: face.meetingWithMedia && rootItem.setting("showThumbnails", true)
                            ? (rootItem.effectiveArtUrl !== undefined ? rootItem.effectiveArtUrl : (rootItem.currentPlayer ? rootItem.currentPlayer.artUrl : ""))
                            : ""
                        visible: status === Image.Ready
                    }
                    IslandIcon {
                        anchors.centerIn: parent; width: 10; height: 10; iconName: "music"; tint: Style.gold
                        visible: meetingMediaThumb.status !== Image.Ready && face.meetingWithMedia
                    }
                }
                Text {
                    objectName: face.mirror ? "mirrorMeetingMediaTitle" : "meetingMediaTitle"
                    anchors.verticalCenter: parent.verticalCenter
                    width: Math.min(implicitWidth, 104)
                    text: (face.rootItem && face.rootItem.currentPlayer) ? String(face.rootItem.currentPlayer.track || face.rootItem.currentPlayer.identity || I18n.t(face.rootItem,"media.title")) : I18n.t(face.rootItem,"media.title")
                    textFormat: Text.PlainText
                    color: Style.textPrimary
                    font.family: Style.fontText
                    font.pixelSize: Style.px(10, meetingMediaCluster.numScale)
                    font.weight: Font.Medium
                    elide: Text.ElideRight
                    maximumLineCount: 1
                }
                Text {
                    objectName: face.mirror ? "mirrorMeetingMediaTime" : "meetingMediaTime"
                    anchors.verticalCenter: parent.verticalCenter
                    visible: face.mediaTimeDisplayText !== ""
                    text: face.mediaTimeDisplayText
                    textFormat: Text.PlainText
                    color: face.mediaLive ? "#ff453a" : Style.textSecondary
                    font.family: Style.fontNumbers
                    font.pixelSize: Style.px(9.5, meetingMediaCluster.numScale)
                    font.weight: Font.DemiBold
                    font.features: ({ "tnum": 1 })
                    maximumLineCount: 1
                }
            }

            // 3. Isolated Meeting Controls cluster (full pill height hit-zone; never opens Home menu)
            Rectangle {
                Layout.preferredWidth: 1; Layout.preferredHeight: 12
                Layout.alignment: Qt.AlignVCenter
                color: "#2cffffff"
            }
            PillMeetingToggles {
                id: meetingControlZone
                objectName: face.mirror ? "mirrorMeetingControlZone" : "meetingControlZone"
                Layout.alignment: Qt.AlignVCenter
                Layout.fillHeight: true
                Layout.preferredWidth: implicitWidth
                objectPrefix: face.mirror ? "mirrorMeeting" : "meetingPill"
                showScreen: true
                buttonWidth: 22
                activeHoverEnabled: !face.mirror && meetingRow.visible
            }
            Rectangle {
                visible: face.showPrayerPill && face.mode === "meeting"
                Layout.preferredWidth: 1; Layout.preferredHeight: 12
                Layout.alignment: Qt.AlignVCenter
                color: "#2cffffff"
            }
            PrayerPillChip {
                id: meetingPrayerChip
                objectName: face.mirror ? "mirrorMeetingPrayerChip" : "meetingPrayerChip"
                visible: face.showPrayerPill && face.mode === "meeting"
                Layout.alignment: Qt.AlignVCenter
                objectPrefix: face.mirror ? "mirrorMeetingPrayer" : "meetingPrayer"
            }
            Rectangle {
                objectName: face.mirror ? "mirrorMeetingTrailingDivider" : "meetingTrailingDivider"
                visible: face.mode === "meeting" && (face.powerIcon.length > 0 || face.aiBusy || (face.rootItem && face.rootItem.pillDots > 0))
                Layout.preferredWidth: 1; Layout.preferredHeight: 12
                Layout.alignment: Qt.AlignVCenter
                color: "#2cffffff"
            }

            IslandIcon {
                visible: face.powerIcon.length > 0 && face.mode === "meeting"
                Layout.preferredWidth: 14; Layout.preferredHeight: 14
                iconName: face.powerIcon; tint: face.dimInk
            }
            AiMark {
                visible: face.aiBusy && face.mode === "meeting"
                Layout.preferredWidth: implicitWidth
                Layout.preferredHeight: implicitHeight
                Layout.alignment: Qt.AlignVCenter
            }
            PillDots {
                enabled: !face.mirror
                visible: implicitWidth > 0.1
                rootItem: face.rootItem
                Layout.alignment: Qt.AlignVCenter
            }
        }
        // Game + Compact Media mode: clock + gamepad + mini track + live equalizer inside a compact pill.
        RowLayout {
            objectName: face.mirror ? "mirrorGameCompactMediaRow" : "gameCompactMediaRow"
            visible: face.mode === "gameMedia"
            anchors.fill: parent
            anchors.leftMargin: 10; anchors.rightMargin: 10
            spacing: 6
            ClockDateGroup {
                rootItem: face.rootItem
                clockObjectName: face.mirror ? "mirrorGameCompactClock" : "gameCompactClock"
                compact: true
                showDate: false
                Layout.alignment: Qt.AlignVCenter
            }
            IslandIcon {
                Layout.preferredWidth: 12; Layout.preferredHeight: 12
                Layout.alignment: Qt.AlignVCenter
                iconName: "gamepad"
                tint: Style.gold
            }
            Rectangle {
                Layout.preferredWidth: 1; Layout.preferredHeight: 10
                Layout.alignment: Qt.AlignVCenter
                color: "#38383f"
            }
            Item {
                Layout.preferredWidth: 16; Layout.preferredHeight: 16
                Layout.alignment: Qt.AlignVCenter
                Rectangle { anchors.fill: parent; radius: 4; color: Style.solidHigh; visible: gameCompactThumb.status !== Image.Ready }
                Image {
                    id: gameCompactThumb
                    anchors.fill: parent; fillMode: Image.PreserveAspectCrop; asynchronous: true
                    sourceSize: Qt.size(64, 64)
                    source: face.mode === "gameMedia" && rootItem.setting("showThumbnails", true) ? (rootItem.effectiveArtUrl !== undefined ? rootItem.effectiveArtUrl : (rootItem.currentPlayer ? rootItem.currentPlayer.artUrl : "")) : ""
                    visible: status === Image.Ready
                }
                IslandIcon { anchors.centerIn: parent; width: 10; height: 10; iconName: "music"; tint: Style.textSecondary; visible: gameCompactThumb.status !== Image.Ready }
            }
            Text {
                Layout.fillWidth: true
                Layout.alignment: Qt.AlignVCenter
                text: rootItem.currentPlayer ? String(rootItem.currentPlayer.track || rootItem.currentPlayer.identity || I18n.t(rootItem,"media.title")) : I18n.t(rootItem,"media.title")
                textFormat: Text.PlainText
                color: Style.textPrimary
                font.family: Style.fontText
                font.pixelSize: Style.px(10.5, rootItem.setting("fontScale", 115))
                font.weight: Font.Medium
                elide: Text.ElideRight
                maximumLineCount: 1
            }
            Text {
                Layout.alignment: Qt.AlignVCenter
                visible: face.mediaLive || face.mediaMetaFetching || rootItem.mediaPositionKnown === false || rootItem.mediaPositionUs >= 0
                text: face.mediaTimeDisplayText
                textFormat: Text.PlainText
                color: face.mediaLive ? "#ff453a" : Style.textSecondary
                font.family: Style.fontNumbers
                font.pixelSize: Style.px(10, rootItem.setting("fontScale", 115))
                font.weight: Font.DemiBold
                font.features: ({ "tnum": 1 })
            }
            Rectangle {
                visible: face.mode === "gameMedia" && face.callInGame
                Layout.preferredWidth: 1; Layout.preferredHeight: 10
                Layout.alignment: Qt.AlignVCenter
                color: "#38383f"
            }
            GameCallMeta {
                objectName: face.mirror ? "mirrorGameMediaMeetingMeta" : "gameMediaMeetingMeta"
                visible: face.mode === "gameMedia" && face.callInGame
                Layout.alignment: Qt.AlignVCenter
                prefix: face.mirror ? "mirrorGameMediaMeeting" : "gameMediaMeeting"
                rosterObjectName: face.mirror ? "mirrorGameMediaDiscordRoster" : "gameMediaDiscordRoster"
                showRoster: false
                compactName: true
                maxNameWidth: 52
            }
            PillMeetingToggles {
                id: gameMediaMeetingControlZone
                objectName: face.mirror ? "mirrorGameMediaMeetingControlZone" : "gameMediaMeetingControlZone"
                visible: face.mode === "gameMedia" && face.callInGame
                Layout.alignment: Qt.AlignVCenter
                Layout.fillHeight: true
                objectPrefix: face.mirror ? "mirrorGameMediaMeeting" : "gameMediaMeeting"
                buttonWidth: 20
                activeHoverEnabled: !face.mirror && face.mode === "gameMedia" && visible
            }
        }
        // Music (the notification banner itself is the island window).
        RowLayout {
            visible: face.mode === "media"
            anchors.fill: parent
            anchors.leftMargin: 4; anchors.rightMargin: 9
            spacing: 6
            // Cover: nearly the full pill height, rounded like an app icon.
            Item {
                Layout.preferredWidth: Math.max(20, rootItem.compactHeight - 8); Layout.preferredHeight: Layout.preferredWidth
                Rectangle {
                    id: thumbnailMask; anchors.fill: parent; visible: false; layer.enabled: thumbnail.status === Image.Ready && thumbnail.visible
                    radius: Math.max(7, Math.round(parent.width * 0.27)); color: "black"; antialiasing: true
                }
                Rectangle {
                    anchors.fill: parent
                    radius: Math.max(7, Math.round(parent.width * 0.27))
                    color: Style.solidHigh
                    visible: thumbnail.status !== Image.Ready
                }
                Image {
                    id: thumbnail; anchors.fill: parent; fillMode: Image.PreserveAspectCrop; asynchronous: true
                    sourceSize: Qt.size(96, 96)
                    source: face.mode === "media" && rootItem.setting("showThumbnails",true) ? (rootItem.effectiveArtUrl !== undefined ? rootItem.effectiveArtUrl : (rootItem.currentPlayer ? rootItem.currentPlayer.artUrl : "")) : ""
                    visible: status === Image.Ready
                    layer.enabled: status === Image.Ready && visible
                    layer.effect: MultiEffect {
                        maskEnabled: true; maskSource: thumbnailMask
                        maskThresholdMin: 0.5; maskSpreadAtMin: 1.0
                    }
                }
                IslandIcon {
                    anchors.centerIn: parent
                    width: 16; height: 16
                    iconName: "music"
                    tint: Style.gold
                    visible: thumbnail.status !== Image.Ready && face.mode === "media"
                }
            }

            RowLayout {
                Layout.fillWidth: true; spacing: 5
                Item {
                    id: mediaContextInfo
                    objectName: face.mirror ? "mirrorMediaContextInfo" : "pillMediaContextInfo"
                    property real presence: face.mediaHudOnly ? 0 : 1
                    Behavior on presence { enabled: !face.rootItem.reduceMotion; SpringAnimation { spring: 6; damping: 0.9; epsilon: 0.001 } }
                    Layout.preferredWidth: contextInfoRow.implicitWidth * Math.max(0, Math.min(1, presence))
                    Layout.minimumWidth: Layout.preferredWidth
                    Layout.maximumWidth: Layout.preferredWidth
                    Layout.preferredHeight: 24
                    clip: true
                    opacity: Math.max(0, Math.min(1, presence))
                    visible: opacity > 0.005
                    Row {
                        id: contextInfoRow
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 5
                        Item {
                            objectName: face.mirror ? "mirrorMediaWeatherIcon" : "pillMediaWeatherIcon"
                            visible: !!rootItem.weatherIcon && face.mode === "media"
                            width: 19; height: 19; anchors.verticalCenter: parent.verticalCenter
                            WeatherGlyph {
                                anchors.fill: parent
                                iconName: rootItem.weatherIcon
                                dimmedNight: face.nightWeather
                                subtleOpacity: face.weatherPillOpacity
                            }
                        }
                        ClockDateGroup {
                            rootItem: face.rootItem
                            clockObjectName: face.mirror ? "mirrorMediaClock" : "pillMediaClock"
                            compact: false
                            showClock: face.mode !== "notification"
                            showDate: face.mode === "media"
                            anchors.verticalCenter: parent.verticalCenter
                        }
                        Rectangle { visible: face.mode === "media"; width: 1; height: 12; anchors.verticalCenter: parent.verticalCenter; color: Style.strokeHover }
                    }
                }
                Item {
                    id: mediaTitleClip
                    Layout.fillWidth: true; Layout.minimumWidth: 56; Layout.preferredHeight: 20
                    clip: true
                    readonly property string mediaText: face.mode === "media" && rootItem.currentPlayer
                        ? ((rootItem.currentPlayer.track || rootItem.currentPlayer.identity || I18n.t(face.rootItem,"media.title"))
                           + (rootItem.currentPlayer.artist ? " · " + rootItem.currentPlayer.artist : ""))
                        : ""
                    readonly property bool shouldScroll: face.mode === "media" && !face.rootItem.reduceMotion && rootItem.setting("scrollMediaTitle", true) && mediaText.length > 0
                    Text {
                        visible: !mediaTitleClip.shouldScroll
                        anchors.left: parent.left; anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter
                        elide: Text.ElideRight; textFormat: Text.PlainText
                        color: Style.textPrimary; font.family: Style.fontText; font.pixelSize: Style.px(11, rootItem.setting("fontScale",115)); font.weight: Font.Medium
                        text: mediaTitleClip.mediaText
                    }
                    Row {
                        id: marqueeRow
                        visible: mediaTitleClip.shouldScroll
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 24
                        x: face.rootItem.livePillState ? face.rootItem.livePillState.titleOffset(marqueePrimary.implicitWidth, mediaTitleClip.width) : 0

                        Text {
                            id: marqueePrimary
                            textFormat: Text.PlainText
                            color: Style.textPrimary; font.family: Style.fontText; font.pixelSize: Style.px(11, rootItem.setting("fontScale",115)); font.weight: Font.Medium
                            text: mediaTitleClip.mediaText
                        }
                        Text {
                            visible: mediaTitleClip.shouldScroll && marqueePrimary.implicitWidth > mediaTitleClip.width && mediaTitleClip.width > 0
                            textFormat: Text.PlainText
                            color: Style.textPrimary; font.family: Style.fontText; font.pixelSize: Style.px(11, rootItem.setting("fontScale",115)); font.weight: Font.Medium
                            text: mediaTitleClip.mediaText
                        }
                    }
                }
                // Outside the media window: time left in the track (e.g. "-40:12").
                Text {
                    objectName: "pillMediaRemaining"
                    visible: face.mode === "media" && !face.mediaHudOnly && (face.mediaLive || face.mediaMetaFetching || rootItem.mediaPositionKnown === false || rootItem.mediaPositionUs >= 0)
                    text: face.mediaTimeDisplayText
                    textFormat: Text.PlainText
                    color: face.mediaLive ? "#ff453a" : Style.textSecondary
                    font.family: Style.fontNumbers
                    font.pixelSize: Style.px(10, rootItem.setting("fontScale", 115)); font.weight: Font.DemiBold; font.features: ({ "tnum": 1 })
                }
                // Media-Window Focused HUD extras: show remaining time too while watching video!
                Rectangle { visible: face.mode === "media" && face.mediaHudOnly; Layout.preferredWidth: 1; Layout.preferredHeight: 14; color: Style.strokeHover }
                Text {
                    objectName: "pillMediaHudTime"
                    visible: face.mode === "media" && face.mediaHudOnly && (face.mediaLive || face.mediaMetaFetching || rootItem.mediaPositionKnown === false || rootItem.mediaPositionUs >= 0)
                    text: face.mediaTimeDisplayText
                    textFormat: Text.PlainText
                    color: Style.gold
                    font.family: Style.fontNumbers
                    font.pixelSize: Style.px(10, rootItem.setting("fontScale", 115))
                    font.weight: Font.DemiBold
                    font.features: ({ "tnum": 1 })
                }
                Row {
                    objectName: "pillMediaHudVolume"
                    visible: false   // user: the "100%" volume readout is not wanted
                    spacing: 3
                    IslandIcon {
                        anchors.verticalCenter: parent.verticalCenter
                        width: 13; height: 13
                        iconName: rootItem.audio && rootItem.audio.muted ? "audio-volume-muted" : "audio-volume-high"
                        tint: Style.textSecondary
                    }
                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        text: (rootItem.audio ? rootItem.audio.percent : 0) + "%"
                        textFormat: Text.PlainText
                        color: Style.textSecondary
                        font.family: Style.fontNumbers
                        font.pixelSize: Style.px(10, rootItem.setting("fontScale", 115))
                        font.weight: Font.Medium
                        font.features: ({ "tnum": 1 })
                    }
                }
            }
            RhythmMark {
                visible: face.mode === "media"
                active: rootItem.isPlaying
                Layout.preferredWidth: 16; Layout.preferredHeight: Math.min(24, Math.max(18, rootItem.compactHeight - 10))
            }
            Rectangle {
                visible: face.mode === "media" && face.callInGame
                Layout.preferredWidth: 1; Layout.preferredHeight: 12
                Layout.alignment: Qt.AlignVCenter
                color: "#2cffffff"
            }
            GameCallMeta {
                objectName: face.mirror ? "mirrorMediaMeetingMeta" : "mediaMeetingMeta"
                visible: face.mode === "media" && face.callInGame
                Layout.alignment: Qt.AlignVCenter
                prefix: face.mirror ? "mirrorMediaMeeting" : "mediaMeeting"
                rosterObjectName: face.mirror ? "mirrorMediaDiscordRoster" : "mediaDiscordRoster"
                showRoster: false
                compactName: true
                maxNameWidth: 60
            }
            PillMeetingToggles {
                id: mediaMeetingControlZone
                objectName: face.mirror ? "mirrorMediaMeetingControlZone" : "mediaMeetingControlZone"
                visible: face.mode === "media" && face.callInGame
                Layout.alignment: Qt.AlignVCenter
                Layout.fillHeight: true
                objectPrefix: face.mirror ? "mirrorMediaMeeting" : "mediaMeeting"
                buttonWidth: 20
                activeHoverEnabled: !face.mirror && face.mode === "media" && visible
            }
            IslandIcon {
                visible: face.powerIcon.length > 0 && face.mode === "media" && !face.mediaHudOnly
                Layout.preferredWidth: 14; Layout.preferredHeight: 14
                iconName: face.powerIcon; tint: face.dimInk
            }
            Rectangle {
                visible: face.showPrayerPill && face.mode === "media"
                Layout.preferredWidth: 1; Layout.preferredHeight: 12
                Layout.alignment: Qt.AlignVCenter
                color: "#2cffffff"
            }
            PrayerPillChip {
                id: mediaPrayerChip
                objectName: face.mirror ? "mirrorMediaPrayerChip" : "mediaPrayerChip"
                visible: face.showPrayerPill && face.mode === "media"
                Layout.alignment: Qt.AlignVCenter
                objectPrefix: face.mirror ? "mirrorMediaPrayer" : "mediaPrayer"
            }
            AiMark {
                visible: face.aiBusy && face.mode !== "notification"
                Layout.preferredWidth: implicitWidth
                Layout.preferredHeight: implicitHeight
                Layout.alignment: Qt.AlignVCenter
            }
            PillDots { enabled: !face.mirror; visible: face.mode === "media" && implicitWidth > 0.1; rootItem: face.rootItem }
        }
}
