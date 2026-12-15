import QtQuick
import QtQuick.Layouts
import QtQuick.Controls as QQC2
import QtQuick.Dialogs
import org.kde.kirigami as Kirigami
import "native" as Native
SettingsPage {
    id: activityPage
    pageTitle: "Activity"
    pageDescription: "OSDs, notifications, and WhatsApp bridge"
    previewEnabled: false
    Native.LinuxTools { id: activityTools; helper: Qt.resolvedUrl("../code/linux_tools.py") }
    rows: [
    {"type":"bool","key":"accessoryAlerts","label":"Warn when battery drops below 20%"},
    {
        "type": "bool",
        "key": "showIndicators",
        "label": "Show system OSDs (volume, fan, brightness, Caps Lock) inside the island",
        "hint": "When disabled, compact KDE pop-ups appear near the pill; you can switch anytime."
    },
    {
        "type": "bool",
        "key": "compactOsd",
        "label": "Use compact glass capsule for native KDE OSDs",
        "hint": "Shows minimalist capless glass capsules when island OSD override is disabled."
    },
    {
        "type": "bool",
        "key": "indicatorVolume",
        "label": "Volume OSD"
    },
    {
        "type": "bool",
        "key": "indicatorBrightness",
        "label": "Screen brightness OSD"
    },
    {
        "type": "bool",
        "key": "indicatorKeyboard",
        "label": "Keyboard backlight OSD"
    },
    {
        "type": "bool",
        "key": "indicatorFan",
        "label": "Fan / power profile OSD"
    },
    {
        "type": "bool",
        "key": "indicatorAura",
        "label": "Keyboard RGB mode OSD"
    },
    {
        "type": "bool",
        "key": "indicatorCaps",
        "label": "Caps Lock / Num Lock OSD"
    },
    {
        "type": "bool",
        "key": "indicatorMicrophone",
        "label": "Microphone OSD"
    },
    {
        "type": "int",
        "key": "indicatorDuration",
        "label": "OSD display duration (ms)",
        "minimum": 500,
        "maximum": 5000
    },
    {
        "type": "bool",
        "key": "showNotificationAlerts",
        "label": "Show incoming notifications inside the island"
    },
    {
        "type": "int",
        "key": "notificationDuration",
        "label": "Notification timeout (ms)",
        "minimum": 1000,
        "maximum": 12000
    },
    {"type":"bool","key":"whatsappHoverPreview","label":"Show WhatsApp preview on hover","hint":"Reveals message text only when expanded on hover; compact alert stays private."},
    {
        "type": "bool",
        "key": "showNotificationPictures",
        "label": "Show notification pictures"
    },
    {
        "type": "bool",
        "key": "groupNotifications",
        "label": "Group notifications by application"
    },
    {
        "type": "bool",
        "key": "groupSenders",
        "label": "Separate stacks by sender"
    },
    {"type":"section","label":"WhatsApp & Custom Chime"},
    {"type":"bool","key":"waBridgeEnabled","label":"WhatsApp rich alerts & quoted-reply bridge","hint":"Captures group threads, polls, events, and contacts so inline replies quote the exact message."},
    {"type":"bool","key":"muteWaDefaultSound","label":"Mute WhatsApp Web default chime","hint":"Keeps voice notes and incoming call rings audible while muting the default message ding."},
    {"type":"choice","key":"waCustomSoundMode","label":"WhatsApp custom notification chime","choices":["Off","Deep Drop","Warm Echo","Crisp Tap","Custom audio file"]}
]
    extraSection: Component {
        QQC2.Frame {
            Layout.fillWidth: true
            padding: 12
            background: Rectangle { radius: 10; color: "#29292e" }
            FileDialog {
                id: soundFileDialog
                title: "Choose WhatsApp notification sound"
                nameFilters: ["Audio files (*.wav *.ogg *.oga *.mp3 *.flac *.m4a)", "All files (*)"]
                onAccepted: {
                    const p = String(selectedFile || "").replace(/^file:\/\//, "");
                    if (p) {
                        activityPage.cfg_waCustomSoundPath = p;
                        activityPage.cfg_waCustomSoundMode = 4;
                    }
                }
            }
            contentItem: ColumnLayout {
                spacing: 8
                QQC2.Label { text: "Custom sound file & preview"; font.bold: true; font.pixelSize: 13 }
                RowLayout {
                    Layout.fillWidth: true
                    spacing: 8
                    QQC2.TextField {
                        Layout.fillWidth: true
                        placeholderText: "Optional: /path/to/sound.wav (.wav, .ogg, .mp3)"
                        text: activityPage.cfg_waCustomSoundPath
                        onTextEdited: {
                            activityPage.cfg_waCustomSoundPath = text;
                            if (text.trim() !== "") activityPage.cfg_waCustomSoundMode = 4;
                        }
                        Accessible.name: "WhatsApp custom notification sound file path"
                    }
                    QQC2.Button {
                        text: "Choose file…"
                        onClicked: soundFileDialog.open()
                    }
                    QQC2.Button {
                        text: "Clear"
                        enabled: activityPage.cfg_waCustomSoundPath !== ""
                        onClicked: {
                            activityPage.cfg_waCustomSoundPath = "";
                            if (activityPage.cfg_waCustomSoundMode === 4) activityPage.cfg_waCustomSoundMode = 1;
                        }
                    }
                    QQC2.Button {
                        text: "Test sound"
                        enabled: activityPage.cfg_waCustomSoundMode > 0
                        onClicked: activityTools.query("wa_sound", JSON.stringify({
                            mode: activityPage.cfg_waCustomSoundMode,
                            customPath: activityPage.cfg_waCustomSoundPath,
                            force: true
                        }))
                    }
                }
            }
        }
    }
}
