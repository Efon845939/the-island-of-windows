// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint; Qt adaptation of NotchAppFader.
import QtQuick
import QtQuick.Layouts
import QtQuick.Controls as QQC2
import org.kde.kirigami as Kirigami
import org.kde.plasma.private.volume as PA
import "IslandStyle.js" as Style

ColumnLayout {
    id: column
    property var device: null
    property var appEntry: null
    property var audioBackend: null
    property string label: ""
    property string iconName: "audio-volume-high"
    property int maximumPercent: 100
    property bool routingAvailable: false
    property string outputDescription: ""
    property string routeButtonText: "Çıkış ⌄"
    property bool isCustomRouted: false
    property bool isActiveStream: true

    signal routeRequested(var stream, string applicationName, var entry)

    readonly property bool hasTarget: !!device || !!appEntry
    readonly property bool isMuted: device ? (device.muted === true) : (appEntry ? appEntry.muted === true : false)
    readonly property int percent: device
        ? Math.round(device.volume / PA.PulseAudio.NormalVolume * 100)
        : (appEntry ? Math.max(0, Math.round(Number(appEntry.volumePercent !== undefined ? appEntry.volumePercent : 100))) : 0)
    // Microphone column: own glyphs for the header and the mute button.
    readonly property bool isMic: iconName === "audio-input-microphone"
    spacing: 4

    function applyVolumePercent(val) {
        const clamped = Math.max(0, Math.min(column.maximumPercent, Math.round(Number(val) || 0)));
        if (column.device) {
            column.device.volume = Math.round(clamped / 100 * PA.PulseAudio.NormalVolume);
        } else if (column.appEntry && column.audioBackend && typeof column.audioBackend.setAppVolume === "function") {
            column.audioBackend.setAppVolume(column.appEntry, clamped);
        }
    }

    function applyToggleMute() {
        if (column.device) {
            column.device.muted = !column.device.muted;
        } else if (column.appEntry && column.audioBackend && typeof column.audioBackend.toggleAppMute === "function") {
            column.audioBackend.toggleAppMute(column.appEntry);
        }
    }

    Item {
        Layout.alignment: Qt.AlignHCenter
        Layout.preferredWidth: 24; Layout.preferredHeight: 24
        readonly property bool isStdAudioIcon: column.iconName === "audio-volume-high" || column.iconName === "volume" || column.isMic
        readonly property bool isFileIcon: !isStdAudioIcon && String(column.iconName || "").indexOf("file:") === 0
        IslandIcon { anchors.fill: parent; iconName: column.isMic ? "mic" : "volume"; visible: parent.isStdAudioIcon }
        Image {
            anchors.fill: parent
            source: parent.isFileIcon ? column.iconName : ""
            fillMode: Image.PreserveAspectFit
            smooth: true
            asynchronous: true
            visible: parent.isFileIcon
        }
        Kirigami.Icon {
            anchors.fill: parent
            source: column.iconName || "application-x-executable"
            visible: !parent.isStdAudioIcon && !parent.isFileIcon
        }
        Rectangle {
            visible: column.routingAvailable && column.isActiveStream
            width: 7; height: 7; radius: 3.5
            anchors.right: parent.right; anchors.bottom: parent.bottom
            anchors.rightMargin: -2; anchors.bottomMargin: -1
            color: "#30d158"
            border.width: 1.5; border.color: "#14161c"
        }
    }
    Text {
        Layout.fillWidth: true
        horizontalAlignment: Text.AlignHCenter
        text: column.label
        textFormat: Text.PlainText
        elide: Text.ElideRight
        maximumLineCount: 1
        color: column.routingAvailable && column.isActiveStream ? Style.textPrimary : Style.textSecondary
        font.family: Style.fontText
        font.pixelSize: 10
        font.weight: Font.Medium
    }
    QQC2.Slider {
        id: slider
        Layout.alignment: Qt.AlignHCenter
        Layout.preferredWidth: 40; Layout.fillHeight: true
        Layout.minimumHeight: 32; Layout.maximumHeight: 160
        padding: 0
        orientation: Qt.Vertical
        from: 0; to: Math.max(column.maximumPercent, column.percent); stepSize: 1
        value: column.percent
        enabled: column.hasTarget && (!column.device || column.device.volumeWritable !== false)
        Accessible.name: column.label + " ses düzeyi"
        onMoved: column.applyVolumePercent(value)
        background: Rectangle {
            x: (slider.width - width) / 2; y: slider.topPadding
            width: 28; height: slider.availableHeight
            radius: 14; color: Style.track
            Rectangle {
                anchors.bottom: parent.bottom; width: parent.width
                height: Math.max(0, parent.height * slider.position)
                radius: 14
                color: column.isMuted ? Style.textDisabled : column.percent > 100 ? Style.warn : Style.trackFill
                Rectangle {
                    visible: parent.height > 14 && slider.position < 0.97
                    width: parent.width; height: Math.min(14, parent.height / 2)
                    color: parent.color
                }
            }
            Rectangle {
                visible: column.maximumPercent > 100
                x: 0; width: parent.width; height: 0.5
                y: parent.height * (1 - 100 / slider.to)
                color: Style.strokeHover
            }
        }
        handle: Item {}
    }
    Item {
        Layout.fillWidth: true; Layout.preferredHeight: 16
        Text {
            anchors.centerIn: parent
            visible: !editor.visible
            text: column.percent + "%"
            font.family: Style.fontNumbers
            font.pixelSize: 10; font.weight: Font.Medium; font.features: ({ "tnum": 1 })
            color: column.percent > 100 ? Style.warn : Style.textSecondary
            TapHandler { onTapped: { editor.text = String(column.percent); editor.visible = true; editor.forceActiveFocus(); editor.selectAll(); } }
        }
        QQC2.TextField {
            id: editor
            anchors.centerIn: parent
            width: 44; height: 22
            visible: false
            inputMethodHints: Qt.ImhDigitsOnly
            validator: IntValidator { bottom: 0; top: column.maximumPercent }
            onAccepted: {
                if (column.hasTarget && acceptableInput) column.applyVolumePercent(Number(text));
                visible = false;
            }
            Keys.onEscapePressed: visible = false
            onActiveFocusChanged: if (!activeFocus) visible = false
        }
    }
    RowLayout {
        Layout.alignment: Qt.AlignHCenter
        Layout.preferredHeight: 24
        spacing: 6
        IslandButton {
            visible: column.maximumPercent > 100
            implicitWidth: 22; implicitHeight: 22; iconSize: 13
            text: "Yüzde 100’e sıfırla"; iconName: "reset"
            enabled: column.hasTarget && column.percent !== 100
            onClicked: column.applyVolumePercent(100)
        }
        IslandButton {
            implicitWidth: 22; implicitHeight: 22; iconSize: 13
            text: column.label + (column.isMuted ? " sesini aç" : " sessize al")
            iconName: column.isMic ? (column.isMuted ? "microphone-sensitivity-muted" : "audio-input-microphone")
                : column.isMuted ? "audio-volume-muted" : "audio-volume-high"
            enabled: column.hasTarget
            onClicked: column.applyToggleMute()
        }
    }
    QQC2.AbstractButton {
        id: routeBtn
        visible: column.routingAvailable
        Layout.alignment: Qt.AlignHCenter
        implicitHeight: 28
        implicitWidth: Math.min(Math.max(58, routeBtnText.implicitWidth + 16), Math.max(66, column.width - 4))
        padding: 0
        hoverEnabled: true
        enabled: column.hasTarget
        scale: down ? 0.96 : hovered ? 1.02 : 1
        QQC2.ToolTip.visible: hovered && !!column.outputDescription
        QQC2.ToolTip.text: column.outputDescription
        Accessible.name: column.label + " ses çıkışını değiştir"
        Accessible.description: column.outputDescription
        onClicked: column.routeRequested(column.device, column.label, column.appEntry)
        background: Rectangle {
            radius: Style.capsule(height)
            color: column.isCustomRouted
                ? (routeBtn.down ? "#44f0c36d" : routeBtn.hovered ? "#38f0c36d" : "#26f0c36d")
                : (routeBtn.down ? Style.fillPress : routeBtn.hovered ? Style.fillHover : Style.fill)
            border.width: column.isCustomRouted ? 1 : (routeBtn.visualFocus ? Style.focusWidth : 0)
            border.color: column.isCustomRouted ? "#66f0c36d" : Style.gold
        }
        contentItem: Text {
            id: routeBtnText
            text: column.routeButtonText || "Çıkış ⌄"
            textFormat: Text.PlainText
            color: !routeBtn.enabled ? Style.textDisabled : column.isCustomRouted ? "#f5cf7f" : Style.textPrimary
            font.family: Style.fontText
            font.pixelSize: 11
            font.weight: column.isCustomRouted ? Font.DemiBold : Font.Medium
            verticalAlignment: Text.AlignVCenter
            horizontalAlignment: Text.AlignHCenter
            elide: Text.ElideMiddle
            leftPadding: 8; rightPadding: 8
        }
    }
    Item { visible: !column.routingAvailable; Layout.preferredHeight: 28 }
    Item { Layout.fillHeight: true }
}
