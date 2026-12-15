// SPDX-License-Identifier: GPL-3.0-or-later
import QtQuick
import QtQuick.Layouts
import QtQuick.Controls as QQC2
import "IslandStyle.js" as Style
import "I18n.js" as I18n

ColumnLayout {
    id: ctrl
    required property var rootItem
    property color brandColor: rootItem && rootItem.meetingBrandColor !== undefined ? rootItem.meetingBrandColor : "#30d158"
    property int buttonHeight: 30
    property string micObjectName: "meetingMicToggleBtn"
    property string camObjectName: "meetingCamToggleBtn"
    property string noticeObjectName: "homeMeetingCameraNotice"

    readonly property real textScale: rootItem ? rootItem.setting("fontScale", 115) : 115
    readonly property bool micAvailable: !!(rootItem && rootItem.audio && rootItem.audio.micAvailable === true)
    readonly property bool micMuted: !!(rootItem && rootItem.audio && rootItem.audio.micMuted === true)
    readonly property bool micLive: !!(rootItem && rootItem.meetingMicActive === true)
    readonly property bool micOff: micMuted || !micLive
    readonly property bool camOn: !!(rootItem && (rootItem.meetingCameraActive === true || rootItem.cameraActive === true))
    readonly property bool camAvailable: !rootItem || rootItem.meetingCameraAvailable === undefined ? true : rootItem.meetingCameraAvailable === true

    spacing: 6

    RowLayout {
        Layout.fillWidth: true
        spacing: 6
        QQC2.AbstractButton {
            id: meetMicBtn
            objectName: ctrl.micObjectName
            Layout.fillWidth: true
            Layout.preferredWidth: 0
            Layout.preferredHeight: ctrl.buttonHeight
            padding: 0
            enabled: ctrl.micAvailable
            hoverEnabled: true
            Accessible.name: ctrl.micMuted ? I18n.t(ctrl.rootItem, "call.mic_off") : I18n.t(ctrl.rootItem, "call.mic_on")
            onClicked: if (ctrl.rootItem && ctrl.rootItem.audio && ctrl.rootItem.audio.toggleMicMute) ctrl.rootItem.audio.toggleMicMute()
            background: Rectangle {
                radius: Style.capsule(height)
                color: meetMicBtn.down ? Style.fillPress
                    : !ctrl.micOff ? Qt.rgba(ctrl.brandColor.r, ctrl.brandColor.g, ctrl.brandColor.b, meetMicBtn.hovered ? 0.28 : 0.20)
                    : (meetMicBtn.hovered ? Style.fillHover : Style.fill)
            }
            contentItem: Item {
                Row {
                    anchors.centerIn: parent
                    spacing: 5
                    IslandIcon {
                        anchors.verticalCenter: parent.verticalCenter
                        width: 13; height: 13
                        iconName: ctrl.micOff ? "mic-off" : "mic"
                        tint: ctrl.micOff ? Style.danger : ctrl.brandColor
                    }
                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        text: !ctrl.micAvailable ? I18n.t(ctrl.rootItem, "call.mic_none") : (ctrl.micMuted ? I18n.t(ctrl.rootItem, "call.mic_off") : I18n.t(ctrl.rootItem, "call.mic_on"))
                        textFormat: Text.PlainText
                        color: Style.textPrimary
                        font.family: Style.fontText
                        font.pixelSize: Style.px(Style.sizeMicro, ctrl.textScale)
                        font.weight: Font.Medium
                    }
                }
            }
        }
        QQC2.AbstractButton {
            id: meetCamBtn
            objectName: ctrl.camObjectName
            Layout.fillWidth: true
            Layout.preferredWidth: 0
            Layout.preferredHeight: ctrl.buttonHeight
            padding: 0
            hoverEnabled: true
            opacity: ctrl.camAvailable ? 1.0 : 0.72
            Accessible.name: !ctrl.camAvailable ? I18n.t(ctrl.rootItem, "call.cam_none") : (ctrl.camOn ? I18n.t(ctrl.rootItem, "call.cam_on") : I18n.t(ctrl.rootItem, "call.cam_off"))
            onClicked: if (ctrl.rootItem && typeof ctrl.rootItem.toggleMeetingCamera === "function") ctrl.rootItem.toggleMeetingCamera()
            background: Rectangle {
                radius: Style.capsule(height)
                color: meetCamBtn.down ? Style.fillPress
                    : ctrl.camOn ? Qt.rgba(ctrl.brandColor.r, ctrl.brandColor.g, ctrl.brandColor.b, meetCamBtn.hovered ? 0.28 : 0.20)
                    : (meetCamBtn.hovered ? Style.fillHover : Style.fill)
            }
            contentItem: Item {
                Row {
                    anchors.centerIn: parent
                    spacing: 5
                    IslandIcon {
                        anchors.verticalCenter: parent.verticalCenter
                        width: 13; height: 13
                        iconName: ctrl.camOn ? "video" : "video-off"
                        tint: ctrl.camOn ? ctrl.brandColor : Style.textSecondary
                    }
                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        text: ctrl.camOn ? I18n.t(ctrl.rootItem, "call.cam_on") : (!ctrl.camAvailable ? I18n.t(ctrl.rootItem, "call.cam_none") : I18n.t(ctrl.rootItem, "call.cam_off"))
                        textFormat: Text.PlainText
                        color: ctrl.camOn ? Style.textPrimary : Style.textBody
                        font.family: Style.fontText
                        font.pixelSize: Style.px(Style.sizeMicro, ctrl.textScale)
                        font.weight: Font.Medium
                    }
                }
            }
        }
    }

    Text {
        objectName: ctrl.noticeObjectName
        visible: !!(ctrl.rootItem && ctrl.rootItem.meetingCameraNotice && ctrl.rootItem.meetingCameraNotice !== "")
        Layout.fillWidth: true
        text: ctrl.rootItem ? String(ctrl.rootItem.meetingCameraNotice || "") : ""
        textFormat: Text.PlainText
        color: Style.textSecondary
        font.family: Style.fontText
        font.pixelSize: Style.px(Style.sizeMicro, ctrl.textScale)
        wrapMode: Text.WordWrap
    }
}
