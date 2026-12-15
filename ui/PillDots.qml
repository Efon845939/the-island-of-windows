// SPDX-License-Identifier: GPL-3.0-or-later
import QtQuick
import QtQuick.Controls as QQC2
import "IslandStyle.js" as Style
import "I18n.js" as I18n

Row {
    id: dots
    required property var rootItem
    readonly property color cameraColor: "#30d158"
    readonly property color microphoneColor: "#ff9f0a"
    readonly property real cell: 12
    readonly property color recordingColor: "#ff453a"
    readonly property real dotSize: 6
    readonly property int count: (rootItem.unreadDot === true ? 1 : 0) + (rootItem.cameraDot === true ? 1 : 0) + (rootItem.microphoneDot === true ? 1 : 0) + (rootItem.recordingDot === true ? 1 : 0)
    // Keep the final cell painted until its exit animation finishes.
    visible: implicitWidth > 0.1
    spacing: 0
    component MarkerCell: Item {
        id: marker
        property bool active: false
        width: active ? dots.cell : 0
        height: 24
        opacity: active ? 1 : 0
        visible: width > 0.1 || opacity > 0.01
        enabled: active
        clip: true
        Behavior on width { enabled: !dots.rootItem.reduceMotion; SpringAnimation { spring: 14; damping: 0.85; epsilon: 0.05 } }
        Behavior on opacity { enabled: !dots.rootItem.reduceMotion; NumberAnimation { duration: 200 } }
    }
    // Notification dot stays rightmost so the outer edge indicator never jumps between recording/camera/mic dots.
    // Screen recording: a pulsing red dot. With a Spectacle recording, clicking it stops the recording.
    MarkerCell {
        active: dots.rootItem.recordingDot === true
        QQC2.AbstractButton {
            id: recordButton
            anchors.fill: parent
            padding: 0
            enabled: dots.rootItem.screenStoppable === true
            text: dots.rootItem.screenStoppable === true ? "Stop screen recording" : "Recording screen"
            Accessible.name: text
            background: Rectangle {
                radius: height / 2; color: "transparent"
                border.width: recordButton.visualFocus ? Style.focusWidth : 0
                border.color: Style.gold
            }
            contentItem: Item {
                Rectangle {
                    objectName: "recordingDot"
                    anchors.centerIn: parent
                    width: recordButton.hovered ? 8 : dots.dotSize; height: width; radius: width / 2
                    color: dots.recordingColor
                    Behavior on width { enabled: !dots.rootItem.reduceMotion; NumberAnimation { duration: 120 } }
                    SequentialAnimation on opacity {
                        running: dots.rootItem.recordingDot === true && !dots.rootItem.reduceMotion
                        loops: Animation.Infinite
                        NumberAnimation { to: 0.35; duration: 700; easing.type: Easing.InOutSine }
                        NumberAnimation { to: 1.0; duration: 700; easing.type: Easing.InOutSine }
                    }
                }
            }
            onClicked: if (typeof dots.rootItem.stopRecording === "function") dots.rootItem.stopRecording()
        }
    }
    MarkerCell {
        active: dots.rootItem.cameraDot === true
        Accessible.role: Accessible.StaticText
        Accessible.name: "Camera active"
        Rectangle { objectName: "cameraDot"; anchors.centerIn: parent; width: dots.dotSize; height: dots.dotSize; radius: dots.dotSize / 2; color: dots.cameraColor }
    }
    MarkerCell {
        active: dots.rootItem.microphoneDot === true
        Accessible.role: Accessible.StaticText
        Accessible.name: "Microphone active"
        Rectangle { objectName: "microphoneDot"; anchors.centerIn: parent; width: dots.dotSize; height: dots.dotSize; radius: dots.dotSize / 2; color: dots.microphoneColor }
    }
    MarkerCell {
        id: unreadCell
        active: dots.rootItem.unreadDot === true
        QQC2.AbstractButton {
            id: unread
            anchors.fill: parent
            padding: 0
            text: I18n.t(dots.rootItem, "notif.unread")
            Accessible.name: text
            background: Rectangle {
                radius: height / 2; color: "transparent"
                border.width: unread.visualFocus ? Style.focusWidth : 0
                border.color: Style.gold
            }
            contentItem: Item {
                Rectangle { objectName: "unreadDot"; anchors.centerIn: parent; width: dots.dotSize; height: dots.dotSize; radius: dots.dotSize / 2; color: Style.textPrimary }
            }
            onClicked: dots.rootItem.openTab(1)
        }
    }
}
