import QtQuick
import QtQuick.Layouts
import QtQuick.Controls as QQC2
import "LowPowerSteps.js" as LowPower
SettingsPage {
    id: behaviorPage
    pageTitle: "Behavior"
    pageDescription: "Interaction, contexts, and protections"
    previewEnabled: false
    rows: [
    {"type":"section","label":"Context-aware profiles"},
    {"type":"bool","key":"contextMediaEnabled","label":"Media profile"},
    {"type":"bool","key":"contextGameEnabled","label":"Game profile"},
    {"type":"bool","key":"contextMeetingEnabled","label":"Meeting profile (Zoom, Meet, Teams, Discord)"},
    {"type":"bool","key":"autoBuzzMeeting","label":"Auto-transcribe meeting notes with Buzz","hint":"Starts Buzz speech-to-text in the background and saves timestamped notes to your chosen folder."},
    {"type":"bool","key":"autoRecordMeeting","label":"Auto-record meeting window (video + audio)","hint":"Saves Zoom, Meet, and Teams meetings as MP4 under Videos/Meeting Recordings; Discord calls remain manual."},
    {"type":"bool","key":"showGameHud","label":"Show standalone top-edge FPS / Fan / GPU·CPU HUD islands in Game Mode"},
    {"type":"bool","key":"showGameServerIp","label":"Show raw game server IP address in Game Mode (off hides IPs for stream safety)"},
    {"type":"bool","key":"showScreenSharePreview","label":"Show shared-screen preview card during meetings"},
    {"type":"bool","key":"showCalendarHoverCard","label":"Show hover detail card on mini calendar island"},
    {"type":"bool","key":"webPreviewEnabled","label":"Preview notification links in built-in mini browser"},
    {"type":"section","label":"System Safelock (RAM / VRAM / CPU / Thermal)"},
    {"type":"bool","key":"resourceGuardEnabled","label":"Enable proactive system protection"},
    {"type":"bool","key":"resourceGuardAutoFreeze","label":"Auto-freeze runaway top process on critical load (SIGSTOP)"},
    {"type":"slider","key":"resourceGuardWarnAvailMb","label":"Early RAM warning threshold (free MB)","minimum":1024,"maximum":8192,"step":256,"unit":" MB"},
    {"type":"slider","key":"resourceGuardCritAvailMb","label":"Critical freeze threshold (free MB)","minimum":512,"maximum":4096,"step":128,"unit":" MB"},
    {"type":"slider","key":"resourceGuardMaxTempC","label":"Thermal protection threshold","minimum":82,"maximum":105,"step":1,"unit":" °C"},
    {"type":"bool","key":"contextStudyEnabled","label":"Enable Study profile"},
    {"type":"bool","key":"contextStudyManual","label":"Force Study mode"},
    {"type":"section","label":"Per-window brightness memory"},
    {"type":"bool","key":"perAppBrightnessEnabled","label":"Remember screen & keyboard brightness per active app","hint":"Restores your preferred brightness automatically as you switch between browsers, editors, and games."},
    {"type":"bool","key":"perAppBrightnessSyncScreen","label":"Sync screen brightness on window switch"},
    {"type":"bool","key":"perAppBrightnessSyncKeyboard","label":"Sync keyboard backlight on window switch"},
    {"type":"section","label":"Prayer Times & StandBy"},
    {"type":"bool","key":"prayerReminderEnabled","label":"Show upcoming prayer countdown on top pill","hint":"Counts down in the pill before prayer time and triggers StandBy view when due."},
    {"type":"slider","key":"prayerApproachMinutes","label":"Countdown window before prayer","minimum":5,"maximum":120,"step":5,"unit":" min"},
    {"type":"bool","key":"prayerStandbyEnabled","label":"Play 30s StandBy mosque clip on prayer call"},
    {"type":"slider","key":"prayerStandbyDurationSec","label":"StandBy clip duration","minimum":15,"maximum":90,"step":5,"unit":" sec"},
    {"type":"bool","key":"prayerStandbyAudio","label":"Start adhan audio unmuted on StandBy"},
    {"type":"bool","key":"prayerPenaltyEnabled","label":"Enable missed-prayer screen pause reminder","hint":"Triggers periodic brief screen reminders for unconfirmed past prayer times."},
    {"type":"section","label":"Ultra Low Power Mode (Battery button)"},
    {"type":"bool","key":"lowPowerBundleEnabled","label":"Battery quick tile triggers 9-step Ultra Low Power mode","hint":"Applies selected power-saving steps in one click and restores prior state when clicked again."},
    {"type":"slider","key":"lowPowerScreenPercent","label":"Target screen brightness in Low Power mode","minimum":10,"maximum":80,"step":5,"unit":"%"},
    {"type":"section","label":"Interaction"},
    {"type":"bool","key":"pairControlCenterWithIsland","label":"Launch standalone Control Center app alongside the island","hint":"Off by default: swipe down twice uses the built-in Control Center with side tabs instead of opening the external app."},
    {"type":"bool","key":"headerGestures","label":"Ada içi sürükleme hareketleri (fare ile)","hint":"Windows Precision Touchpad 3 parmak hareketleriyle çakışmaz."},
    {
        "type": "bool",
        "key": "hoverEnabled",
        "label": "Open on pointer hover"
    },
    {
        "type": "int",
        "key": "hoverDelay",
        "label": "Hover open delay (ms)",
        "minimum": 0,
        "maximum": 1000
    },
    {
        "type": "int",
        "key": "closeDelay",
        "label": "Close delay after hover exit (ms)",
        "minimum": 0,
        "maximum": 2000
    },
    {
        "type": "bool",
        "key": "returnHome",
        "label": "Return to Home view on every open"
    },
    {
        "type": "bool",
        "key": "animationsEnabled",
        "label": "Smooth spring animations"
    },
    {
        "type": "int",
        "key": "marqueeSpeed",
        "label": "Scrolling track title speed (px/s)",
        "minimum": 12,
        "maximum": 80
    }
]
    extraSection: Component {
        ColumnLayout {
            Layout.fillWidth: true
            spacing: 8
            QQC2.Frame {
                Layout.fillWidth: true
                padding: 12
                background: Rectangle { radius: 10; color: "#29292e" }
                contentItem: ColumnLayout {
                    spacing: 6
                    QQC2.Label { text: "Buzz meeting notes folder"; font.bold: true; font.pixelSize: 13 }
                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 8
                        QQC2.TextField {
                            Layout.fillWidth: true
                            placeholderText: "Default if empty: ~/Documents/Meeting Notes"
                            text: behaviorPage.cfg_buzzNotesDir
                            onTextEdited: behaviorPage.cfg_buzzNotesDir = text
                            Accessible.name: "Buzz meeting notes folder"
                        }
                        QQC2.Button {
                            text: "Default"
                            enabled: behaviorPage.cfg_buzzNotesDir !== ""
                            onClicked: behaviorPage.cfg_buzzNotesDir = ""
                        }
                    }
                }
            }
            QQC2.Frame {
                id: appBrightRulesFrame
                Layout.fillWidth: true
                padding: 12
                background: Rectangle { radius: 10; color: "#29292e" }
                readonly property int savedCount: {
                    try {
                        const obj = JSON.parse(String(behaviorPage.cfg_perAppBrightnessRules || "{}"));
                        return obj && obj.apps ? Object.keys(obj.apps).length : 0;
                    } catch (e) { return 0; }
                }
                contentItem: RowLayout {
                    spacing: 8
                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 2
                        QQC2.Label { text: "Saved per-window brightness profiles"; font.bold: true; font.pixelSize: 13 }
                        QQC2.Label {
                            text: appBrightRulesFrame.savedCount > 0
                                ? (appBrightRulesFrame.savedCount + " apps have custom screen/keyboard levels. You can also adjust them from the island sliders.")
                                : "No custom window rules yet. Adjust brightness while focused on an app to remember it automatically."
                            wrapMode: Text.WordWrap
                            font.pixelSize: 11
                            opacity: 0.78
                            Layout.fillWidth: true
                        }
                    }
                    QQC2.Button {
                        text: "Reset rules"
                        enabled: appBrightRulesFrame.savedCount > 0
                        onClicked: {
                            try {
                                const obj = JSON.parse(String(behaviorPage.cfg_perAppBrightnessRules || "{}"));
                                behaviorPage.cfg_perAppBrightnessRules = JSON.stringify({ default: (obj && obj.default) || {}, apps: {} });
                            } catch (e) {
                                behaviorPage.cfg_perAppBrightnessRules = "{}";
                            }
                        }
                    }
                }
            }
            QQC2.Frame {
                id: lowPowerConfigFrame
                Layout.fillWidth: true
                padding: 12
                background: Rectangle { radius: 10; color: "#29292e" }
                readonly property var stepMap: LowPower.parseSteps(String(behaviorPage.cfg_lowPowerSteps || "{}"))
                readonly property int activeStepCount: LowPower.enabledCount(String(behaviorPage.cfg_lowPowerSteps || "{}"))
                contentItem: ColumnLayout {
                    spacing: 6
                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 8
                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: 2
                            QQC2.Label {
                                text: "Ultra Low Power Steps (" + lowPowerConfigFrame.activeStepCount + "/9)"
                                font.bold: true; font.pixelSize: 13
                            }
                            QQC2.Label {
                                text: "Configure which steps toggle when activating Ultra Low Power mode from the battery tile."
                                wrapMode: Text.WordWrap; font.pixelSize: 11; opacity: 0.78; Layout.fillWidth: true
                            }
                        }
                        QQC2.Button {
                            text: "Enable all"
                            enabled: lowPowerConfigFrame.activeStepCount < 9
                            onClicked: behaviorPage.cfg_lowPowerSteps = LowPower.allEnabledJson()
                        }
                    }
                    Repeater {
                        model: LowPower.STEPS
                        delegate: QQC2.CheckBox {
                            required property var modelData
                            required property int index
                            Layout.fillWidth: true
                            checked: lowPowerConfigFrame.stepMap[modelData.id] !== false
                            text: (index + 1) + ". " + modelData.title
                            QQC2.ToolTip.visible: hovered && !!modelData.hint
                            QQC2.ToolTip.text: modelData.hint || ""
                            onToggled: behaviorPage.cfg_lowPowerSteps = LowPower.setStepJson(String(behaviorPage.cfg_lowPowerSteps || "{}"), modelData.id, checked)
                        }
                    }
                }
            }
            QQC2.Frame {
                id: prayerLocationFrame
                Layout.fillWidth: true
                padding: 12
                background: Rectangle { radius: 10; color: "#29292e" }
                contentItem: ColumnLayout {
                    spacing: 8
                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 8
                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: 2
                            QQC2.Label { text: "Prayer times location (Diyanet / Aladhan)"; font.bold: true; font.pixelSize: 13 }
                            QQC2.Label {
                                text: "Defaults to Istanbul (41.0082, 28.9784). Enter any city name and latitude/longitude coordinates."
                                wrapMode: Text.WordWrap; font.pixelSize: 11; opacity: 0.78; Layout.fillWidth: true
                            }
                        }
                        QQC2.Button {
                            text: "Istanbul"
                            enabled: behaviorPage.cfg_prayerCity !== "İstanbul" || behaviorPage.cfg_prayerLatitude !== "41.0082" || behaviorPage.cfg_prayerLongitude !== "28.9784"
                            onClicked: {
                                behaviorPage.cfg_prayerCity = "İstanbul";
                                behaviorPage.cfg_prayerLatitude = "41.0082";
                                behaviorPage.cfg_prayerLongitude = "28.9784";
                            }
                        }
                    }
                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 8
                        QQC2.TextField {
                            Layout.fillWidth: true
                            placeholderText: "City (e.g. London / Istanbul)"
                            text: behaviorPage.cfg_prayerCity
                            onTextEdited: behaviorPage.cfg_prayerCity = text
                            Accessible.name: "Prayer city"
                        }
                        QQC2.TextField {
                            Layout.preferredWidth: 110
                            placeholderText: "Latitude"
                            text: behaviorPage.cfg_prayerLatitude
                            onTextEdited: behaviorPage.cfg_prayerLatitude = text
                            Accessible.name: "Prayer latitude"
                        }
                        QQC2.TextField {
                            Layout.preferredWidth: 110
                            placeholderText: "Longitude"
                            text: behaviorPage.cfg_prayerLongitude
                            onTextEdited: behaviorPage.cfg_prayerLongitude = text
                            Accessible.name: "Prayer longitude"
                        }
                    }
                }
            }
        }
    }
}
