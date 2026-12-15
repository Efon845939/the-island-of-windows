import QtQuick
import QtQuick.Layouts
import QtQuick.Controls as QQC2
import "I18n.js" as I18n

Item {
    id: card
    required property var rootItem
    implicitWidth: 440
    implicitHeight: 420
    Layout.minimumWidth: 360
    Layout.preferredWidth: 440
    Layout.minimumHeight: 420
    Layout.preferredHeight: 420
    focus: true
    Keys.onEscapePressed: rootItem.expanded = false

    GlassSurface { anchors.fill: parent; radius: 30 }
    ColumnLayout {
        anchors.fill: parent; anchors.margins: 20; spacing: 16
        RowLayout {
            Layout.fillWidth: true
            ColumnLayout {
                spacing: 3
                Text { text: "ISLAND"; color: "#a3a3a3"; font.pixelSize: Math.round(10 * rootItem.setting("fontScale",115) / 100); font.letterSpacing: 2.5 }
                Text { text: rootItem.shortTimeString; color: "#f5f5f5"; font.pixelSize: Math.round(24 * rootItem.setting("fontScale",115) / 100); font.weight: Font.DemiBold }
            }
            Item { Layout.fillWidth: true }
            IslandButton {
                text: I18n.t(rootItem, "common.close"); iconName: "window-close"; reducedMotion: rootItem.reduceMotion
                onClicked: rootItem.expanded = false
            }
        }
        RowLayout {
            Layout.fillWidth: true; spacing: 6
            Repeater {
                model: [ {name: I18n.t(rootItem, "nav.media"), icon: "audio-x-generic"}, {name: I18n.t(rootItem, "nav.notifications"), icon: "notifications"}, {name: I18n.t(rootItem, "nav.sound"), icon: "audio-volume-high"}, {name: I18n.t(rootItem, "nav.weather"), icon: "weather-clear-symbolic"}, {name: I18n.t(rootItem, "nav.calendar"), icon: "view-calendar"}, {name: I18n.t(rootItem, "nav.ai"), icon: "system-run-symbolic"} ]
                delegate: IslandButton {
                    required property var modelData
                    required property int index
                    Layout.fillWidth: true
                    text: modelData.name
                    iconName: modelData.icon
                    prominent: rootItem.activeTab === index
                    reducedMotion: rootItem.reduceMotion
                    onClicked: rootItem.activeTab = index
                }
            }
        }
        Item {
            Layout.fillWidth: true; Layout.fillHeight: true
            clip: true
            Loader {
                id: page
                anchors.fill: parent
                sourceComponent: [media, notices, sound, weather, calendar, ai][rootItem.activeTab]
                opacity: 1
                onLoaded: {
                    if (!rootItem.reduceMotion) appear.restart();
                }
                NumberAnimation { id: appear; target: page; property: "opacity"; from: 0; to: 1; duration: 120 }
            }
        }
    }
    Component { id: media; MediaView { rootItem: card.rootItem } }
    Component { id: notices; NotificationsView { rootItem: card.rootItem } }
    Component { id: sound; SoundView { rootItem: card.rootItem } }
    Component { id: weather; WeatherView { rootItem: card.rootItem } }
    Component { id: calendar; CalendarView { rootItem: card.rootItem } }
    Component { id: ai; OllamaView { rootItem: card.rootItem } }
}
