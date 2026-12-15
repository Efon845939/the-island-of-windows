// SPDX-License-Identifier: GPL-3.0-or-later
// Small flat on/off switch for the pop-up menus.
import QtQuick
import QtQuick.Controls as QQC2
import "IslandStyle.js" as Style

QQC2.AbstractButton {
    id: control
    property bool on: false
    property bool reducedMotion: false
    implicitWidth: 38
    implicitHeight: 22
    padding: 0
    hoverEnabled: true
    Accessible.role: Accessible.CheckBox
    Accessible.checkable: true
    Accessible.checked: on
    background: Rectangle {
        radius: height / 2
        color: control.on ? Style.gold : control.hovered ? Style.fillPress : Style.fillHover
        opacity: control.enabled ? 1 : Style.disabledOpacity
        border.width: control.visualFocus ? Style.focusWidth : 0
        border.color: Style.textPrimary
        Behavior on color { enabled: !control.reducedMotion; ColorAnimation { duration: 160 } }
    }
    contentItem: Item {
        Rectangle {
            width: 16; height: 16; radius: 8
            y: 3
            x: control.on ? parent.width - width - 3 : 3
            color: control.on ? Style.inkOnAccent : Style.textPrimary
            Behavior on x { enabled: !control.reducedMotion; NumberAnimation { duration: 160; easing.type: Easing.OutCubic } }
        }
    }
}
