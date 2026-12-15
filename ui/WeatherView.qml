import QtQuick
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import "IslandStyle.js" as Style
import "I18n.js" as I18n
ColumnLayout {
    id: weatherRoot
    required property var rootItem
    property int selectedIndex: 0
    readonly property var forecastArr: Array.isArray(rootItem.forecastList) ? rootItem.forecastList : []
    readonly property bool hasForecast: forecastArr.length > 0
    readonly property int activeIndex: hasForecast ? Math.max(0, Math.min(selectedIndex, forecastArr.length - 1)) : -1
    readonly property var activeDay: activeIndex >= 0 ? forecastArr[activeIndex] : null
    readonly property bool showingOtherDay: !!(activeDay && activeIndex > 0)

    readonly property string heroTemp: (activeDay && activeDay.temp) ? String(activeDay.temp) : String(rootItem.weatherTemp || "--°")
    readonly property string heroDesc: (activeDay && activeDay.desc) ? String(activeDay.desc) : String(rootItem.weatherDesc || "")
    readonly property string heroIcon: (activeDay && activeDay.icon) ? String(activeDay.icon) : String(rootItem.weatherIcon || "weather-clouds")
    readonly property string heroApparent: (activeDay && activeDay.apparent) ? String(activeDay.apparent) : String(rootItem.weatherApparent || "--°")
    readonly property string heroMinMax: (activeDay && activeDay.minMax) ? String(activeDay.minMax) : String(rootItem.weatherMinMax || "--° / --°")
    readonly property string heroHumidity: (activeDay && activeDay.humidity) ? String(activeDay.humidity) : String(rootItem.weatherHumidity || "--%")
    readonly property string heroWind: (activeDay && activeDay.wind) ? String(activeDay.wind) : String(rootItem.weatherWind || "-- km/h")
    readonly property int heroPrecip: (activeDay && activeDay.precipProb !== undefined)
        ? Number(activeDay.precipProb)
        : (rootItem.weatherPrecipProb !== undefined ? Number(rootItem.weatherPrecipProb) : -1)

    readonly property real naturalHeight: Math.ceil(implicitHeight)
    spacing: 12

    RowLayout {
        Layout.fillWidth: true
        ColumnLayout {
            spacing: 2
            RowLayout {
                Layout.fillWidth: true
                spacing: 8
                Text {
                    objectName: "weatherHeroCity"
                    Layout.fillWidth: true
                    elide: Text.ElideRight
                    maximumLineCount: 1
                    text: rootItem.weatherCity
                    color: Style.textPrimary
                    font.family: Style.fontText
                    font.pixelSize: Math.round(15 * rootItem.setting("fontScale", 115) / 100)
                    font.weight: Font.DemiBold
                }
                Rectangle {
                    visible: weatherRoot.showingOtherDay
                    radius: 8
                    color: "#22ffffff"
                    border.width: 0.75
                    border.color: "#40ffffff"
                    Layout.preferredHeight: dayPillText.implicitHeight + 6
                    Layout.preferredWidth: dayPillText.implicitWidth + 14
                    Text {
                        id: dayPillText
                        anchors.centerIn: parent
                        text: weatherRoot.activeDay ? String(weatherRoot.activeDay.fullDay || weatherRoot.activeDay.day || "") : ""
                        color: Style.textPrimary
                        font.family: Style.fontText
                        font.pixelSize: Math.round(10.5 * rootItem.setting("fontScale", 115) / 100)
                        font.weight: Font.Medium
                    }
                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: weatherRoot.selectedIndex = 0
                    }
                }
            }
            Text {
                objectName: "weatherHeroTemp"
                text: weatherRoot.heroTemp
                color: "white"
                font.family: Style.fontNumbers
                font.pixelSize: Math.round(62 * rootItem.setting("fontScale", 115) / 100)
                font.weight: Font.Light
                font.features: ({ "tnum": 1 })
            }
            Text {
                objectName: "weatherHeroDesc"
                Layout.fillWidth: true
                elide: Text.ElideRight
                maximumLineCount: 1
                text: weatherRoot.heroDesc
                color: Style.textBody
                font.family: Style.fontText
                font.pixelSize: Math.round(13 * rootItem.setting("fontScale", 115) / 100)
            }
        }
        Item { Layout.fillWidth: true }
        WeatherGlyph {
            iconName: weatherRoot.heroIcon
            strokeWidth: 1.3
            animated: !rootItem.reduceMotion
            Layout.preferredWidth: 72
            Layout.preferredHeight: 72
        }
        ColumnLayout {
            Layout.leftMargin: 18
            spacing: 7
            Text { objectName: "weatherHeroFeels"; text: I18n.t(rootItem, "weather.feels", weatherRoot.heroApparent); color: Style.textSecondary; font.family: Style.fontText; font.pixelSize: Math.round(12 * rootItem.setting("fontScale", 115) / 100) }
            Text { objectName: "weatherHeroMinMax"; text: I18n.t(rootItem, "weather.low_high", weatherRoot.heroMinMax); color: Style.textSecondary; font.family: Style.fontText; font.pixelSize: Math.round(12 * rootItem.setting("fontScale", 115) / 100) }
            Text { objectName: "weatherHeroHumidity"; text: I18n.t(rootItem, "weather.humidity", weatherRoot.heroHumidity); color: Style.textSecondary; font.family: Style.fontText; font.pixelSize: Math.round(12 * rootItem.setting("fontScale", 115) / 100) }
            Text { objectName: "weatherHeroWind"; text: I18n.t(rootItem, "weather.wind", weatherRoot.heroWind); color: Style.textSecondary; font.family: Style.fontText; font.pixelSize: Math.round(12 * rootItem.setting("fontScale", 115) / 100) }
            Text {
                objectName: "weatherHeroPrecip"
                visible: weatherRoot.heroPrecip >= 0
                text: I18n.t(rootItem, "weather.precip", weatherRoot.heroPrecip)
                color: Style.textSecondary
                font.family: Style.fontText
                font.pixelSize: Math.round(12 * rootItem.setting("fontScale", 115) / 100)
            }
        }
    }
    Rectangle { Layout.fillWidth: true; Layout.preferredHeight: 1; color: Style.stroke }
    RowLayout {
        Layout.fillWidth: true
        spacing: 8
        Repeater {
            model: weatherRoot.forecastArr
            delegate: Rectangle {
                required property var modelData
                required property int index
                readonly property bool selected: index === weatherRoot.activeIndex
                objectName: "weatherDayCard_" + index
                Layout.fillWidth: true
                Layout.preferredHeight: Math.round(76 * rootItem.setting("fontScale", 115) / 100)
                radius: 12
                color: selected ? "#22ffffff" : (dayMouse.containsMouse ? "#14ffffff" : "#08ffffff")
                border.width: selected ? 1 : 0.75
                border.color: selected ? "#59ffffff" : (dayMouse.containsMouse ? "#30ffffff" : "#14ffffff")
                antialiasing: true

                Behavior on color { enabled: !rootItem.reduceMotion; ColorAnimation { duration: 120 } }

                ColumnLayout {
                    anchors.centerIn: parent
                    spacing: 4
                    Text {
                        Layout.alignment: Qt.AlignHCenter
                        text: modelData.day
                        color: selected ? Style.textPrimary : Style.textSecondary
                        font.family: Style.fontText
                        font.pixelSize: Math.round(11 * rootItem.setting("fontScale", 115) / 100)
                        font.weight: selected ? Font.DemiBold : Font.Normal
                    }
                    WeatherGlyph {
                        Layout.alignment: Qt.AlignHCenter
                        iconName: modelData.icon
                        animated: !rootItem.reduceMotion
                        Layout.preferredWidth: 22
                        Layout.preferredHeight: 22
                    }
                    Text {
                        Layout.alignment: Qt.AlignHCenter
                        text: modelData.temp
                        color: Style.textPrimary
                        font.family: Style.fontNumbers
                        font.pixelSize: Style.px(13, rootItem.setting("fontScale", 115))
                        font.weight: selected ? Font.DemiBold : Font.Medium
                        font.features: ({ "tnum": 1 })
                    }
                }

                MouseArea {
                    id: dayMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: weatherRoot.selectedIndex = (weatherRoot.selectedIndex === index && index > 0 ? 0 : index)
                }
            }
        }
    }
    RowLayout {
        Layout.fillWidth: true
        Layout.leftMargin: 4
        Layout.rightMargin: 4
        Text {
            objectName: "weatherSourceLabel"
            Layout.fillWidth: true
            elide: Text.ElideRight
            maximumLineCount: 1
            text: I18n.t(rootItem, "weather.source_live")
                + ((rootItem.weatherAutoLocation === false) ? "" : (" · " + I18n.t(rootItem, "weather.auto_loc")))
            color: Style.textTertiary
            font.family: Style.fontText
            font.pixelSize: Math.round(10 * rootItem.setting("fontScale", 115) / 100)
            MouseArea {
                anchors.fill: parent
                cursorShape: Qt.PointingHandCursor
                onClicked: {
                    if (typeof rootItem.fetchWeather === "function") rootItem.fetchWeather(true);
                }
            }
        }
    }
}
