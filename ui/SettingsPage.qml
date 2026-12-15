import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import "I18n.js" as I18n
QQC2.ScrollView {
    id: settingsPage
    property string pageTitle: ""
    property string pageDescription: ""
    // Row types: "section" (heading), "slider" (minimum, maximum, step, unit), "int", "bool", "choice". "hint" is optional.
    property var rows: []
    property bool previewEnabled: false
    // Optional page-specific blocks shown before and after the generic rows.
    property Component headerSection: null
    property Component extraSection: null
    // Plasma's config dialog (AppletConfiguration.open) passes "title" and cfg_<key> plus cfg_<key>Default for
    // every key of config/main.xml to whichever page it opens. All of them are declared here, once, so no page
    // warns "does not have a property"; pages must not redeclare them (Qt 6.11 warns on overriding members).
    // Same order and defaults as main.xml. On Apply Plasma writes every cfg_ key the page has.
    property string title: ""
    property bool cfg_glassEnabled: true
    property bool cfg_animationsEnabled: true
    property string cfg_userName: ""
    property int cfg_sizeMode: 1
    property int cfg_customExpandedWidth: 540
    property int cfg_islandScale: 100
    property int cfg_compactHeight: 34
    property int cfg_idleWidth: 130
    property int cfg_mediaWidth: 320
    property int cfg_cornerRadius: 40
    property int cfg_glassStrength: 100
    property bool cfg_outlineEnabled: true
    property int cfg_islandOffsetX: 0
    property int cfg_passiveTopInset: 8
    property bool cfg_showClock: true
    property bool cfg_showDate: true
    property bool cfg_showUnread: true
    property bool cfg_showVolumeControl: true
    property bool cfg_showBrightnessControl: true
    property bool cfg_showKeyboardBrightnessControl: true
    property bool cfg_showQuickControls: true
    property bool cfg_showMedia: true
    property bool cfg_showThumbnails: true
    property bool cfg_scrollMediaTitle: true
    property bool cfg_moduleMixer: true
    property bool cfg_moduleWeather: true
    property bool cfg_showUpcomingIsland: true
    property var cfg_showUpcomingIslandDefault
    property bool cfg_moduleCalendar: true
    property bool cfg_moduleNotifications: true
    property bool cfg_moduleAssistant: true
    property bool cfg_showIndicators: false
    property bool cfg_compactOsd: true
    property var cfg_compactOsdDefault
    property bool cfg_indicatorVolume: true
    property bool cfg_indicatorBrightness: true
    property bool cfg_indicatorKeyboard: true
    property bool cfg_indicatorFan: true
    property bool cfg_indicatorAura: true
    property bool cfg_indicatorCaps: true
    property bool cfg_indicatorMicrophone: true
    property int cfg_indicatorDuration: 1800
    property bool cfg_showNotificationAlerts: true
    property int cfg_notificationDuration: 5000
    property bool cfg_whatsappHoverPreview: true
    property bool cfg_showNotificationPictures: true
    property bool cfg_groupNotifications: true
    property bool cfg_groupSenders: true
    property bool cfg_hoverEnabled: true
    property int cfg_hoverDelay: 90
    property int cfg_closeDelay: 220
    property bool cfg_returnHome: true
    property int cfg_marqueeSpeed: 32
    property int cfg_fontScale: 115
    property bool cfg_moduleTools: true
    property bool cfg_moduleGame: true
    property bool cfg_moduleLauncher: true
    property string cfg_shortcutOrder: "2,3,4,5,6,10"
    property bool cfg_showSystemMeter: true
    property bool cfg_compactRest: true
    property int cfg_compactRestDelay: 8
    property bool cfg_showPrivacyDots: true
    property bool cfg_accessoryAlerts: true
    property bool cfg_headerGestures: true
    property int cfg_openHeightExtra: 0
    property int cfg_glassCoverage: 100
    property string cfg_assistantFolders: ""
    property string cfg_assistantModel: "qwen3.5:9b"
    property string cfg_assistantServer: "ollama"
    property string cfg_assistantServerModels: ""
    property string cfg_assistantJanKey: ""
    property string cfg_assistantOpenClawToken: ""
    property bool cfg_assistantAutonomous: false
    property bool cfg_assistantThinking: false
    property bool cfg_assistantWeb: false
    property int cfg_assistantBrowserWidth: 680
    property int cfg_assistantBrowserHeight: 600
    property double cfg_assistantBrowserZoom: 1.0
    property string cfg_windowContext: ""
    property bool cfg_contextMediaEnabled: true
    property bool cfg_contextGameEnabled: true
    property bool cfg_contextMeetingEnabled: true
    property bool cfg_autoBuzzMeeting: true
    property bool cfg_autoRecordMeeting: true
    property string cfg_buzzNotesDir: ""
    property bool cfg_showGameHud: true
    property bool cfg_contextStudyEnabled: true
    property bool cfg_contextStudyManual: false
    property var cfg_windowContextDefault; property var cfg_contextMediaEnabledDefault; property var cfg_contextGameEnabledDefault
    property var cfg_contextMeetingEnabledDefault; property var cfg_autoBuzzMeetingDefault; property var cfg_autoRecordMeetingDefault; property var cfg_buzzNotesDirDefault; property var cfg_showGameHudDefault; property var cfg_contextStudyEnabledDefault; property var cfg_contextStudyManualDefault
    property string cfg_launcherRequest: ""
    property string cfg_emojiRequest: ""
    property string cfg_emojiRecent: "[]"
    property string cfg_fanMode: "auto"
    property string cfg_gestureRequest: ""
    property bool cfg_touchpadGesturesEnabled: true
    property bool cfg_backgroundImageEnabled: true
    property string cfg_backgroundImage: ""
    property int cfg_backgroundOpacity: 12
    property int cfg_backgroundSize: 72
    property int cfg_backgroundPosition: 0
    property string cfg_gameHudLayouts: "{}"
    property bool cfg_waBridgeEnabled: true
    property bool cfg_muteWaDefaultSound: true
    property int cfg_waCustomSoundMode: 1
    property string cfg_waCustomSoundPath: ""
    property bool cfg_perAppBrightnessEnabled: true
    property bool cfg_perAppBrightnessSyncScreen: true
    property bool cfg_perAppBrightnessSyncKeyboard: true
    property string cfg_perAppBrightnessRules: "{}"
    property bool cfg_lowPowerBundleEnabled: true
    property bool cfg_lowPowerActive: false
    property int cfg_lowPowerScreenPercent: 30
    property string cfg_lowPowerSteps: "{}"
    property string cfg_lowPowerSnapshot: ""
    property bool cfg_prayerReminderEnabled: true
    property string cfg_prayerCity: "İstanbul"
    property string cfg_prayerLatitude: "41.0082"
    property string cfg_prayerLongitude: "28.9784"
    property int cfg_prayerApproachMinutes: 20
    property bool cfg_prayerStandbyEnabled: true
    property int cfg_prayerStandbyDurationSec: 30
    property bool cfg_prayerStandbyAudio: true
    property bool cfg_prayerPenaltyEnabled: true
    property bool cfg_pairControlCenterWithIsland: false
    property bool cfg_showScreenSharePreview: true
    property bool cfg_showCalendarHoverCard: true
    property bool cfg_webPreviewEnabled: true
    property bool cfg_resourceGuardEnabled: true
    property bool cfg_resourceGuardAutoFreeze: true
    property int cfg_resourceGuardWarnAvailMb: 2500
    property int cfg_resourceGuardCritAvailMb: 1024
    property int cfg_resourceGuardMaxTempC: 98
    property int cfg_uiLanguage: 1
    property bool cfg_showGameServerIp: false
    property bool cfg_weatherAutoLocation: true
    property string cfg_weatherCustomCity: ""
    property string cfg_ccGroupOrder: "home,connectivity,display,media,sound,weather,calendar,ai,tools,game"
    property string cfg_ccHiddenGroups: ""
    property string cfg_ccHiddenTiles: ""
    property string cfg_ccTileUsage: "{}"
    property string cfg_ccWidgets: ""
    property string cfg_ccHeaderSlots: "wifi,bluetooth,battery,notifications"
    property var cfg_glassEnabledDefault; property var cfg_animationsEnabledDefault; property var cfg_userNameDefault; property var cfg_sizeModeDefault
    property var cfg_customExpandedWidthDefault; property var cfg_islandScaleDefault; property var cfg_compactHeightDefault; property var cfg_idleWidthDefault
    property var cfg_mediaWidthDefault; property var cfg_cornerRadiusDefault; property var cfg_glassStrengthDefault; property var cfg_outlineEnabledDefault
    property var cfg_islandOffsetXDefault; property var cfg_passiveTopInsetDefault; property var cfg_showClockDefault; property var cfg_showDateDefault
    property var cfg_showUnreadDefault; property var cfg_showVolumeControlDefault; property var cfg_showBrightnessControlDefault; property var cfg_showQuickControlsDefault
    property var cfg_showMediaDefault; property var cfg_showThumbnailsDefault; property var cfg_scrollMediaTitleDefault; property var cfg_moduleMixerDefault
    property var cfg_moduleWeatherDefault; property var cfg_moduleCalendarDefault; property var cfg_moduleNotificationsDefault; property var cfg_moduleAssistantDefault
    property var cfg_showIndicatorsDefault; property var cfg_indicatorVolumeDefault; property var cfg_indicatorBrightnessDefault; property var cfg_indicatorKeyboardDefault
    property var cfg_indicatorFanDefault; property var cfg_indicatorAuraDefault; property var cfg_indicatorCapsDefault; property var cfg_indicatorMicrophoneDefault
    property var cfg_indicatorDurationDefault; property var cfg_showNotificationAlertsDefault; property var cfg_notificationDurationDefault; property var cfg_showNotificationPicturesDefault
    property var cfg_whatsappHoverPreviewDefault; property var cfg_groupNotificationsDefault; property var cfg_groupSendersDefault; property var cfg_hoverEnabledDefault; property var cfg_hoverDelayDefault
    property var cfg_closeDelayDefault; property var cfg_returnHomeDefault; property var cfg_marqueeSpeedDefault; property var cfg_fontScaleDefault
    property var cfg_moduleToolsDefault; property var cfg_moduleGameDefault; property var cfg_moduleLauncherDefault; property var cfg_shortcutOrderDefault; property var cfg_showSystemMeterDefault
    property var cfg_compactRestDefault; property var cfg_compactRestDelayDefault; property var cfg_showPrivacyDotsDefault
    property var cfg_accessoryAlertsDefault; property var cfg_headerGesturesDefault; property var cfg_openHeightExtraDefault; property var cfg_glassCoverageDefault
    property var cfg_assistantFoldersDefault; property var cfg_assistantModelDefault; property var cfg_assistantServerDefault; property var cfg_assistantServerModelsDefault
    property var cfg_assistantJanKeyDefault; property var cfg_assistantOpenClawTokenDefault; property var cfg_assistantAutonomousDefault; property var cfg_assistantThinkingDefault; property var cfg_assistantWebDefault; property var cfg_assistantBrowserWidthDefault; property var cfg_assistantBrowserHeightDefault; property var cfg_assistantBrowserZoomDefault
    property var cfg_backgroundImageEnabledDefault; property var cfg_backgroundImageDefault; property var cfg_backgroundOpacityDefault; property var cfg_backgroundSizeDefault
    property var cfg_backgroundPositionDefault; property var cfg_launcherRequestDefault; property var cfg_emojiRequestDefault; property var cfg_emojiRecentDefault; property var cfg_gestureRequestDefault; property var cfg_touchpadGesturesEnabledDefault; property var cfg_fanModeDefault; property var cfg_gameHudLayoutsDefault
    property var cfg_waBridgeEnabledDefault; property var cfg_muteWaDefaultSoundDefault; property var cfg_waCustomSoundModeDefault; property var cfg_waCustomSoundPathDefault
    property var cfg_showKeyboardBrightnessControlDefault; property var cfg_perAppBrightnessEnabledDefault; property var cfg_perAppBrightnessSyncScreenDefault
    property var cfg_perAppBrightnessSyncKeyboardDefault; property var cfg_perAppBrightnessRulesDefault
    property var cfg_lowPowerBundleEnabledDefault; property var cfg_lowPowerActiveDefault; property var cfg_lowPowerScreenPercentDefault
    property var cfg_lowPowerStepsDefault; property var cfg_lowPowerSnapshotDefault
    property var cfg_prayerReminderEnabledDefault; property var cfg_prayerCityDefault; property var cfg_prayerLatitudeDefault; property var cfg_prayerLongitudeDefault
    property var cfg_prayerApproachMinutesDefault; property var cfg_prayerStandbyEnabledDefault; property var cfg_prayerStandbyDurationSecDefault
    property var cfg_prayerStandbyAudioDefault; property var cfg_prayerPenaltyEnabledDefault; property var cfg_pairControlCenterWithIslandDefault
    property var cfg_showScreenSharePreviewDefault; property var cfg_showCalendarHoverCardDefault; property var cfg_webPreviewEnabledDefault
    property var cfg_resourceGuardEnabledDefault; property var cfg_resourceGuardAutoFreezeDefault
    property var cfg_resourceGuardWarnAvailMbDefault; property var cfg_resourceGuardCritAvailMbDefault; property var cfg_resourceGuardMaxTempCDefault
    property var cfg_uiLanguageDefault; property var cfg_showGameServerIpDefault
    property var cfg_weatherAutoLocationDefault; property var cfg_weatherCustomCityDefault
    property var cfg_ccGroupOrderDefault; property var cfg_ccHiddenGroupsDefault; property var cfg_ccHiddenTilesDefault; property var cfg_ccTileUsageDefault; property var cfg_ccWidgetsDefault; property var cfg_ccHeaderSlotsDefault
    property string cfg_winOpenHotkey: "Ctrl+Alt+Space"
    property string cfg_winEmojiHotkey: "Ctrl+Alt+."
    property bool cfg_autoStart: false
    property bool _winHydrating: false
    implicitWidth: 650; implicitHeight: 610
    contentWidth: availableWidth
    clip: true
    palette.window: "#202024"
    palette.windowText: "#f5f5f7"
    palette.base: "#2c2c32"
    palette.text: "#f5f5f7"
    palette.button: "#303036"
    palette.buttonText: "#f5f5f7"
    palette.highlight: "#f4f4f4"
    palette.highlightedText: "#0a0a0a"
    // The opened width has three stored forms; everything here works with the width they produce.
    function openWidth() {
        const mode = settingsPage.cfg_sizeMode;
        return mode === 0 ? 480 : mode === 2 ? Math.max(480, Math.min(720, Number(settingsPage.cfg_customExpandedWidth))) : 540;
    }
    function value(key) { return key === "customExpandedWidth" ? openWidth() : settingsPage["cfg_"+key]; }
    function setValue(key, value) {
        settingsPage["cfg_"+key]=value;
        if (key === "customExpandedWidth") settingsPage.cfg_sizeMode = 2;
        if (!_winHydrating && typeof winConfigStore !== "undefined" && winConfigStore) {
            winConfigStore.set(key, value);
            if (key === "customExpandedWidth") winConfigStore.set("sizeMode", 2);
        }
    }
    Component.onCompleted: {
        if (typeof winCfg !== "undefined" && winCfg) {
            _winHydrating = true;
            const keys = Object.keys(winCfg);
            for (let i = 0; i < keys.length; i++) {
                const k = keys[i];
                if (("cfg_" + k) in settingsPage) {
                    settingsPage["cfg_" + k] = winCfg[k];
                }
            }
            _winHydrating = false;
        }
    }
    ColumnLayout {
        width: settingsPage.availableWidth
        spacing: 10
        Kirigami.Heading { text: settingsPage.pageTitle; color: settingsPage.palette.windowText; level: 1 }
        QQC2.Label { text: settingsPage.pageDescription; opacity: 0.65; Layout.fillWidth: true; wrapMode: Text.WordWrap }
        // Live preview at half size: the closed pill and the opened panel, on the same scale.
        Rectangle {
            id: preview
            visible: settingsPage.previewEnabled
            Layout.fillWidth: true; Layout.preferredHeight: 210
            radius: 12; color: "#3a3a3a"; clip: true
            readonly property real unit: 0.5 * (settingsPage.previewEnabled ? Number(settingsPage.value("islandScale")) / 100 : 1)
            readonly property real panelWidth: settingsPage.previewEnabled ? settingsPage.openWidth() * unit : 0
            readonly property real cornerRadius: settingsPage.previewEnabled ? Number(settingsPage.value("cornerRadius")) * unit : 0
            readonly property real topGap: settingsPage.previewEnabled ? Number(settingsPage.value("passiveTopInset")) * 0.5 : 0
            Rectangle {
                x: 16; y: (parent.height - height) / 2
                width: settingsPage.previewEnabled ? Math.min(parent.width / 2 - 24, Number(settingsPage.value("idleWidth")) * 0.5) : 0
                height: settingsPage.previewEnabled ? Number(settingsPage.value("compactHeight")) * 0.5 : 0
                radius: height / 2; color: "#0a0a0a"
                Text { anchors.centerIn: parent; text: "Pill"; color: "#f5f5f5"; font.pixelSize: 11 }
            }
            Rectangle {
                anchors.right: parent.right; anchors.rightMargin: 16; y: preview.topGap
                width: preview.panelWidth; height: (292 + Number(settingsPage.value("openHeightExtra"))) * preview.unit
                radius: preview.cornerRadius
                gradient: Gradient {
                    GradientStop { position: 0; color: "#000000" }
                    GradientStop { position: Math.min(0.999, 1 - Number(settingsPage.value("glassCoverage")) / 100); color: "#000000" }
                    GradientStop { position: 1; color: Number(settingsPage.value("glassCoverage")) > 0 ? "#70000000" : "#000000" }
                }
                Text { anchors.centerIn: parent; text: "Open · " + settingsPage.openWidth() + " px"; color: "#f5f5f5"; font.pixelSize: 11 }
            }
        }
        Loader {
            Layout.fillWidth: true
            active: settingsPage.headerSection !== null
            visible: active
            sourceComponent: settingsPage.headerSection
        }
        Repeater {
            model: settingsPage.rows
            delegate: QQC2.Frame {
                id: settingRow
                required property var modelData
                readonly property string kind: modelData.type
                readonly property bool isSection: kind === "section"
                Layout.fillWidth: true
                Layout.topMargin: isSection ? 8 : 0
                padding: isSection ? 0 : 12
                background: Rectangle {
                    radius: 10
                    color: settingRow.isSection ? "transparent" : "#29292e"
                }
                contentItem: ColumnLayout {
                    spacing: 6
                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 18
                        QQC2.Label {
                            Layout.fillWidth: true
                            text: settingRow.modelData.label
                            wrapMode: Text.WordWrap
                            font.bold: settingRow.isSection
                            font.pixelSize: settingRow.isSection ? 15 : 13
                        }
                        QQC2.Label {
                            visible: settingRow.kind === "slider"
                            text: visible ? Number(settingsPage.value(settingRow.modelData.key)) + (settingRow.modelData.unit || "") : ""
                            opacity: 0.8
                            font.features: ({ "tnum": 1 })
                        }
                        QQC2.Switch {
                            visible: settingRow.kind === "bool"
                            checked: visible ? !!settingsPage.value(settingRow.modelData.key) : false
                            onToggled: settingsPage.setValue(settingRow.modelData.key,checked)
                            Accessible.name: settingRow.modelData.label
                        }
                        QQC2.SpinBox {
                            visible: settingRow.kind === "int"
                            editable: true
                            from: settingRow.modelData.minimum || 0; to: settingRow.modelData.maximum || 100
                            value: visible ? Number(settingsPage.value(settingRow.modelData.key)) : 0
                            onValueModified: settingsPage.setValue(settingRow.modelData.key,value)
                            Accessible.name: settingRow.modelData.label
                        }
                        QQC2.ComboBox {
                            visible: settingRow.kind === "choice"
                            model: settingRow.modelData.choices || []
                            currentIndex: Math.max(0, Math.min(Math.max(0, count - 1), Number(settingsPage.value(settingRow.modelData.key))))
                            onActivated: (idx) => settingsPage.setValue(settingRow.modelData.key, idx)
                            Accessible.name: settingRow.modelData.label
                        }
                    }
                    QQC2.Slider {
                        visible: settingRow.kind === "slider"
                        Layout.fillWidth: true
                        from: settingRow.modelData.minimum || 0; to: settingRow.modelData.maximum || 100
                        stepSize: settingRow.modelData.step || 1
                        snapMode: QQC2.Slider.SnapAlways
                        value: visible ? Number(settingsPage.value(settingRow.modelData.key)) : 0
                        onMoved: settingsPage.setValue(settingRow.modelData.key,Math.round(value))
                        Accessible.name: settingRow.modelData.label
                    }
                    QQC2.Label {
                        visible: !!settingRow.modelData.hint
                        Layout.fillWidth: true
                        text: settingRow.modelData.hint || ""
                        opacity: 0.6; wrapMode: Text.WordWrap; font.pixelSize: 12
                    }
                }
            }
        }
        Loader {
            Layout.fillWidth: true
            active: settingsPage.extraSection !== null
            visible: active
            sourceComponent: settingsPage.extraSection
        }
        QQC2.Label {
            Layout.fillWidth: true; Layout.bottomMargin: 16
            text: I18n.t(settingsPage, "set.footer")
            opacity: 0.6; wrapMode: Text.WordWrap
        }
    }
}
