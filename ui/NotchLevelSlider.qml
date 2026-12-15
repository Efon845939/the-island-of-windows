// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint; Qt adaptation of NotchLevelSlider.swift.
import QtQuick
import QtQuick.Controls as QQC2
import "IslandStyle.js" as Style

QQC2.Slider {
    id: control
    property color fillColor: Style.trackFill
    property real thickness: 12
    property bool scrollable: true
    // Keep the handle visible at rest (stepped sliders, where its position is the value).
    property bool handleAlways: false
    property real wheelStep: 0
    implicitHeight: 24
    padding: 0
    background: Rectangle {
        x: control.leftPadding
        y: (control.height - height) / 2
        width: control.availableWidth
        height: control.thickness
        radius: height / 2
        color: "#36ffffff"
        opacity: control.enabled ? 1 : Style.disabledOpacity
        Rectangle {
            height: parent.height
            width: Math.max(control.position > 0 ? height : 0, parent.width * control.position)
            radius: height / 2
            color: control.fillColor
        }
    }
    handle: Rectangle {
        x: control.leftPadding + control.visualPosition * (control.availableWidth - width)
        y: (control.height - height) / 2
        width: 16; height: 16; radius: 8
        color: control.fillColor
        border.width: 1; border.color: control.visualFocus ? Style.gold : Style.stroke
        opacity: control.handleAlways || control.hovered || control.pressed || control.visualFocus ? 1 : (control.position <= 0.01 ? 0.75 : 0)
    }
    WheelHandler {
        enabled: control.enabled && control.scrollable
        onWheel: event => {
            if (!event.angleDelta.y) return;
            const prevStep = control.stepSize;
            control.stepSize = control.wheelStep > 0 ? control.wheelStep : Math.max(0.0001, (control.to - control.from) * 0.02);
            if (event.angleDelta.y > 0) control.increase();
            else control.decrease();
            control.stepSize = prevStep;
            control.moved();
            event.accepted = true;
        }
    }
}
