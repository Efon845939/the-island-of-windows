// SPDX-License-Identifier: GPL-3.0-or-later
// Qt adaptation of Vorssaint's quiet NotchControlSurface buttons.
import QtQuick
import QtQuick.Controls as QQC2
import "IslandStyle.js" as Style

QQC2.AbstractButton {
    id: button
    property real textScale: 115
    property bool reducedMotion: false
    implicitWidth: label.implicitWidth + 24
    implicitHeight: 30
    hoverEnabled: true
    scale: down ? 0.965 : hovered ? 1.022 : 1
    Behavior on scale { enabled: !button.reducedMotion; SpringAnimation { spring: 5; damping: 0.75; epsilon: 0.001 } }
    background: Rectangle {
        radius: Style.capsule(height)
        // Press is brighter than hover so feedback stays visible with reduced motion.
        // Flat capsule in a solid colour; a border only as the focus ring.
        color: button.down ? Style.fillPress : button.hovered || button.visualFocus ? Style.fillHover : Style.fill
        border.width: button.visualFocus ? Style.focusWidth : 0
        border.color: Style.gold
    }
    contentItem: Text {
        id: label
        text: button.text; color: button.enabled ? Style.textPrimary : Style.textDisabled
        font.family: Style.fontText; font.pixelSize: Style.px(Style.sizeCaption, button.textScale); font.weight: Font.Medium
        verticalAlignment: Text.AlignVCenter; horizontalAlignment: Text.AlignHCenter
    }
}
