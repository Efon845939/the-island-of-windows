import QtQuick
import QtQuick.Layouts
import QtQuick.Controls as QQC2
SettingsPage {
    id: contentPage
    pageTitle: "Content"
    pageDescription: "Home view and visible widgets"
    previewEnabled: false
    rows: [
    {"type":"bool","key":"showUpcomingIsland","label":"Upcoming event side island next to main pill"},
    {"type":"bool","key":"showSystemMeter","label":"CPU / RAM telemetry card on Home"},
    {"type":"bool","key":"showPrivacyDots","label":"Camera (green) and microphone (amber) privacy dots"},
    {"type":"bool","key":"moduleTools","label":"Quick Tools shortcut"},
    {
        "type": "bool",
        "key": "showClock",
        "label": "Clock"
    },
    {
        "type": "bool",
        "key": "showDate",
        "label": "Date"
    },
    {
        "type": "bool",
        "key": "showUnread",
        "label": "Unread notification count"
    },
    {
        "type": "bool",
        "key": "showVolumeControl",
        "label": "Volume slider on Home"
    },
    {
        "type": "bool",
        "key": "showBrightnessControl",
        "label": "Screen brightness slider on Home"
    },
    {
        "type": "bool",
        "key": "showKeyboardBrightnessControl",
        "label": "Keyboard backlight slider on Home"
    },
    {
        "type": "bool",
        "key": "showQuickControls",
        "label": "Compact shortcuts"
    },
    {
        "type": "bool",
        "key": "showMedia",
        "label": "Media controls while playing"
    },
    {
        "type": "bool",
        "key": "showThumbnails",
        "label": "Show album artwork"
    },
    {
        "type": "bool",
        "key": "scrollMediaTitle",
        "label": "Scroll long track titles"
    },
    {
        "type": "bool",
        "key": "moduleMixer",
        "label": "Sound Mixer shortcut"
    },
    {
        "type": "bool",
        "key": "moduleWeather",
        "label": "Weather shortcut"
    },
    {
        "type": "bool",
        "key": "moduleCalendar",
        "label": "Calendar shortcut"
    },
    {
        "type": "bool",
        "key": "moduleAssistant",
        "label": "Ollama / AI shortcut"
    },
    {
        "type": "section",
        "label": "Weather Location"
    },
    {
        "type": "bool",
        "key": "weatherAutoLocation",
        "label": "Detect location automatically for live weather",
        "hint": "Uses HTTPS geolocation + system timezone fallback when enabled; disable below to pin a specific city."
    }
]
    extraSection: Component {
        QQC2.Frame {
            Layout.fillWidth: true
            padding: 12
            background: Rectangle { radius: 10; color: "#29292e" }
            contentItem: ColumnLayout {
                spacing: 6
                QQC2.Label { text: "Custom Weather City (when auto-detect is off)"; font.bold: true; font.pixelSize: 13 }
                RowLayout {
                    Layout.fillWidth: true; spacing: 8
                    QQC2.TextField {
                        Layout.fillWidth: true
                        enabled: !contentPage.cfg_weatherAutoLocation
                        placeholderText: "e.g. London, Ankara, Tokyo, New York"
                        text: contentPage.cfg_weatherCustomCity
                        onTextEdited: contentPage.cfg_weatherCustomCity = text
                        Accessible.name: "Custom weather city"
                    }
                    QQC2.Button {
                        text: "Clear"
                        enabled: contentPage.cfg_weatherCustomCity !== ""
                        onClicked: contentPage.cfg_weatherCustomCity = ""
                    }
                }
            }
        }
    }
}
