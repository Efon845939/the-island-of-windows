import QtQuick
import QtQuick.Layouts
import "IslandStyle.js" as Style

Item {
    id: view
    required property var rootItem

    readonly property string resolvedIcon: Style.resolveOsdIcon(rootItem.indicatorIcon, rootItem.indicatorLabel, false)
    readonly property bool iconOnly: view.rootItem.indicatorValue < 0 && Style.isProfileOsdIcon(resolvedIcon)

    // Centered icon-only for power/fan profiles, icon + label for other discrete status indicators.
    Row {
        visible: view.rootItem.indicatorValue < 0
        anchors.centerIn: parent
        spacing: view.iconOnly ? 0 : 8
        IslandIcon {
            anchors.verticalCenter: parent.verticalCenter
            width: view.iconOnly ? 20 : 16; height: view.iconOnly ? 20 : 16
            iconName: view.resolvedIcon
            tint: Style.textPrimary
        }
        Text {
            visible: !view.iconOnly
            anchors.verticalCenter: parent.verticalCenter
            width: Math.min(implicitWidth, Math.max(60, view.width - 28))
            text: String(view.rootItem.indicatorLabel || "")
            color: Style.textPrimary
            font.family: Style.fontText
            font.weight: Font.Medium
            font.pixelSize: Style.px(Style.sizeLabel, view.rootItem.setting("fontScale", 115))
            textFormat: Text.PlainText
            elide: Text.ElideRight
            maximumLineCount: 1
        }
    }

    // Progress bar layout for continuous indicators (Volume, Brightness)
    RowLayout {
        visible: view.rootItem.indicatorValue >= 0
        anchors.fill: parent
        spacing: 10
        IslandIcon {
            Layout.preferredWidth: 18; Layout.preferredHeight: 18
            Layout.alignment: Qt.AlignVCenter
            iconName: view.resolvedIcon
            tint: Style.textPrimary
        }
        ColumnLayout {
            Layout.fillWidth: true
            Layout.alignment: Qt.AlignVCenter
            spacing: 4
            Text {
                Layout.fillWidth: true
                text: String(view.rootItem.indicatorLabel || "")
                color: Style.textPrimary
                font.family: Style.fontText
                font.weight: Font.Medium
                font.pixelSize: 10
                textFormat: Text.PlainText
                elide: Text.ElideRight
                maximumLineCount: 1
            }
            Rectangle {
                Layout.fillWidth: true; Layout.preferredHeight: 4; radius: 2; color: Style.trackSoft
                Rectangle {
                    width: parent.width * Math.min(1, Math.max(0, view.rootItem.indicatorValue / Math.max(1, view.rootItem.indicatorMaximum)))
                    height: parent.height; radius: parent.radius; color: Style.gold
                }
            }
        }
        Text {
            Layout.alignment: Qt.AlignVCenter
            text: "%" + view.rootItem.indicatorValue
            color: Style.textPrimary
            font.family: Style.fontNumbers
            font.pixelSize: Style.px(Style.sizeLabel, view.rootItem.setting("fontScale", 115))
            font.weight: Font.Medium
            font.features: ({ "tnum": 1 })
        }
    }
}
