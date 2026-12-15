import QtQuick
import "IslandStyle.js" as Style

Item {
    id: group
    required property var rootItem
    required property string clockObjectName
    property bool compact: false
    property bool showClock: true
    property bool showDate: false
    property real spacing: 6
    property string dateColor: "#bdbdc4"
    readonly property real textScale: rootItem ? rootItem.setting("fontScale", 115) : 115
    readonly property bool clockVisible: showClock && (rootItem ? rootItem.setting("showClock", true) : true)
    readonly property bool dateVisible: showDate && (!rootItem || rootItem.setting("showDate", true))

    visible: clockVisible || dateVisible
    implicitWidth: (clockLbl.visible ? (clockLbl.implicitWidth + (secondLbl.visible ? secondLbl.implicitWidth : 0)) : 0)
        + (clockLbl.visible && dateLbl.visible ? spacing : 0)
        + (dateLbl.visible ? dateLbl.implicitWidth : 0)
    implicitHeight: Math.max(clockLbl.visible ? clockLbl.implicitHeight : 0, dateLbl.visible ? dateLbl.implicitHeight : 0)

    Text {
        id: clockLbl
        objectName: group.clockObjectName
        visible: group.clockVisible
        anchors.left: parent.left
        anchors.verticalCenter: parent.verticalCenter
        textFormat: Text.PlainText
        text: group.rootItem ? group.rootItem.shortTimeString : ""
        color: Style.textPrimary
        font.family: Style.fontNumbers
        font.pixelSize: Style.px(group.compact ? 10 : 11, group.textScale)
        font.weight: Font.DemiBold
        font.features: ({ "tnum": 1 })
    }
    Text {
        id: secondLbl
        visible: group.clockVisible && !group.compact
        anchors.left: clockLbl.right
        anchors.baseline: clockLbl.baseline
        textFormat: Text.PlainText
        text: ":" + (group.rootItem ? group.rootItem.secondString : "")
        color: Style.textSecondary
        font.family: Style.fontNumbers
        font.pixelSize: Style.px(9, group.textScale)
        font.weight: Font.DemiBold
        font.features: ({ "tnum": 1 })
    }
    Text {
        id: dateLbl
        objectName: group.clockObjectName + "Date"
        visible: group.dateVisible
        anchors.left: clockLbl.visible ? (secondLbl.visible ? secondLbl.right : clockLbl.right) : parent.left
        anchors.leftMargin: clockLbl.visible ? group.spacing : 0
        anchors.baseline: clockLbl.baseline
        textFormat: Text.PlainText
        text: group.rootItem && group.rootItem.shortDateString ? String(group.rootItem.shortDateString) : ""
        color: group.dateColor
        font.family: Style.fontText
        font.pixelSize: Style.px(10, group.textScale)
        font.weight: Font.Normal
    }
}
