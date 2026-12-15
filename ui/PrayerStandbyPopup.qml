// SPDX-License-Identifier: GPL-3.0-or-later
// Apple StandBy inspired 30s mosque video overlay shown at adhan time (and previewable on demand).
import QtQuick
import QtQuick.Layouts
import QtQuick.Controls as QQC2
import QtQuick.Effects
import QtQuick.Window
import QtMultimedia
import org.kde.plasma.core as PlasmaCore
import "IslandStyle.js" as Style

PlasmaCore.Dialog {
    id: dialog
    objectName: "prayerStandbyDialog"
    required property var rootItem
    required property var backend

    readonly property bool shown: !!(backend && backend.standbyOpen === true)
    property bool muted: backend ? !backend.standbyAudio : false
    onShownChanged: {
        if (shown && backend) {
            muted = !backend.standbyAudio;
            if (rootItem && rootItem.reduceMotion) {
                stage.stopEnter(true);
            } else {
                stage.startEnter();
            }
        } else if (!shown) {
            stage.stopEnter(false);
        }
    }

    readonly property rect boundsRect: {
        if (rootItem && rootItem.contextState && rootItem.contextState.outputValid && rootItem.contextState.outputRect.width > 0) {
            return rootItem.contextState.outputRect;
        }
        return Qt.rect(Screen.virtualX, Screen.virtualY, Screen.width, Screen.height);
    }
    readonly property real uiScale: rootItem && rootItem.islandScale ? rootItem.islandScale : 1
    readonly property real cardWidth: Math.round(640 * uiScale)
    readonly property real cardHeight: Math.round(360 * uiScale)

    visible: shown
    title: "Ezan Vakti StandBy"
    backgroundHints: PlasmaCore.Dialog.NoBackground
    location: PlasmaCore.Types.Floating
    type: PlasmaCore.Dialog.CriticalNotification
    flags: Qt.Tool | Qt.FramelessWindowHint | Qt.WindowStaysOnTopHint
    hideOnWindowDeactivate: false

    x: Math.round(boundsRect.x + (boundsRect.width - cardWidth) / 2)
    y: Math.round(boundsRect.y + Math.max(48, Math.min(boundsRect.height * 0.13, 128)))

    mainItem: Item {
        id: stage
        objectName: "prayerStandbyStage"
        width: dialog.cardWidth
        height: dialog.cardHeight

        property real enterProgress: 1
        function startEnter() { enterProgress = 0; enterAnim.restart(); }
        function stopEnter(snapFull) { enterAnim.stop(); if (snapFull) enterProgress = 1; }
        NumberAnimation {
            id: enterAnim
            target: stage
            property: "enterProgress"
            from: 0; to: 1
            duration: 240
            easing.type: Easing.OutCubic
        }
        readonly property real numScale: dialog.rootItem ? dialog.rootItem.setting("fontScale", 115) : 115
        readonly property real cardRadius: Math.round(28 * dialog.uiScale)
        readonly property color accentGold: "#f2c66d"
        readonly property color champagneTop: "#f9da93"
        readonly property color champagneBottom: "#dfa846"
        readonly property string prayerLabel: dialog.backend ? String(dialog.backend.standbyPrayerLabel || "Akşam") : "Akşam"
        readonly property string prayerTime: dialog.backend ? String(dialog.backend.standbyPrayerTime || "") : ""
        readonly property int remSec: dialog.backend ? Number(dialog.backend.standbyRemainingSec || 0) : 0
        readonly property int totalSec: Math.max(10, dialog.backend ? Number(dialog.backend.standbyDurationSec || 30) : 30)
        readonly property real progressFrac: Math.max(0, Math.min(1, remSec / totalSec))
        readonly property int overdueH: dialog.backend ? Number(dialog.backend.overdueHours || 0) : 0
        readonly property string overduePrayer: dialog.backend ? String(dialog.backend.overdueLabel || "") : ""
        readonly property bool isPreview: dialog.backend ? (dialog.backend.standbyIsPreview === true) : false

        Item {
            id: cardRoot
            anchors.fill: parent
            opacity: 0.1 + 0.9 * stage.enterProgress
            scale: 0.965 + 0.035 * stage.enterProgress
            transformOrigin: Item.Center

            // Anti-aliased rounded mask directly on Rectangle (matches MediaView/PillFace/RoundedImage pattern).
            Rectangle {
                id: cardMask
                anchors.fill: parent
                radius: stage.cardRadius
                color: "black"
                antialiasing: true
                layer.enabled: true
                visible: false
            }

            // Serene night sky base backdrop (always visible cleanly on both GPU RHI and Software fallback).
            Rectangle {
                anchors.fill: parent
                radius: stage.cardRadius
                gradient: Gradient {
                    GradientStop { position: 0.0; color: "#172235" }
                    GradientStop { position: 0.52; color: "#0b111c" }
                    GradientStop { position: 1.0; color: "#05070c" }
                }
            }

            // Hardware-masked live mosque video layer (never leaks square video corners beyond cardRadius).
            Item {
                id: mediaSurface
                objectName: "prayerStandbyMediaSurface"
                anchors.fill: parent
                layer.enabled: true
                layer.effect: MultiEffect {
                    maskEnabled: true
                    maskSource: cardMask
                    maskThresholdMin: 0.5
                    maskSpreadAtMin: 1.0
                }

                Loader {
                    id: playerLoader
                    objectName: "prayerVideoLoader"
                    anchors.fill: parent
                    active: dialog.shown
                    sourceComponent: Component {
                        Item {
                            anchors.fill: parent
                            VideoOutput {
                                id: videoOut
                                objectName: "prayerVideoOutput"
                                anchors.fill: parent
                                fillMode: VideoOutput.PreserveAspectCrop
                            }
                            MediaPlayer {
                                id: mediaPlayer
                                objectName: "prayerMediaPlayer"
                                source: Qt.resolvedUrl("assets/mosque-standby.mp4")
                                videoOutput: videoOut
                                loops: MediaPlayer.Infinite
                                audioOutput: AudioOutput {
                                    muted: dialog.muted
                                    volume: 0.65
                                }
                                Component.onCompleted: play()
                            }
                        }
                    }
                }
            }

            // Soft upper mist for frosted top HUD pills while keeping minarets & dome bright in center.
            Rectangle {
                anchors.fill: parent
                radius: stage.cardRadius
                gradient: Gradient {
                    GradientStop { position: 0.0; color: "#7805070d" }
                    GradientStop { position: 0.24; color: "#2005070d" }
                    GradientStop { position: 0.38; color: "#00000000" }
                }
            }

            // Velvet obsidian bottom scrim + warm horizon glow for crisp Apple StandBy clock contrast.
            Rectangle {
                anchors.fill: parent
                radius: stage.cardRadius
                gradient: Gradient {
                    GradientStop { position: 0.36; color: "#0005070c" }
                    GradientStop { position: 0.58; color: "#5c070a10" }
                    GradientStop { position: 0.78; color: "#c405070b" }
                    GradientStop { position: 1.0; color: "#f204060a" }
                }
            }

            // Sleek inset StandBy countdown hairline capsule cleanly tucked inside bottom margins.
            Rectangle {
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.bottom: parent.bottom
                anchors.leftMargin: stage.cardRadius
                anchors.rightMargin: stage.cardRadius
                anchors.bottomMargin: 8
                height: 2.5
                radius: 1.25
                color: "#20ffffff"
                Rectangle {
                    anchors.left: parent.left
                    anchors.top: parent.top
                    anchors.bottom: parent.bottom
                    radius: parent.radius
                    width: Math.max(0, Math.round(parent.width * stage.progressFrac))
                    color: stage.accentGold
                    opacity: 0.9
                    Behavior on width {
                        enabled: !dialog.rootItem || !dialog.rootItem.reduceMotion
                        NumberAnimation { duration: 920; easing.type: Easing.Linear }
                    }
                }
            }

            ColumnLayout {
                anchors.fill: parent
                anchors.margins: Math.round(20 * dialog.uiScale)
                anchors.bottomMargin: Math.round(22 * dialog.uiScale)
                spacing: 8

                    // Top frosted glass HUD strip: every pill declares Layout.preferredWidth to prevent overlap.
                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 8

                        Rectangle {
                            objectName: "prayerStandbyTopBadge"
                            implicitWidth: topBadgeRow.implicitWidth + 20
                            implicitHeight: 28
                            Layout.preferredWidth: implicitWidth
                            Layout.preferredHeight: implicitHeight
                            radius: 14
                            color: "#a80a0d15"
                            border.width: 1
                            border.color: "#52f2c66d"
                            Row {
                                id: topBadgeRow
                                anchors.centerIn: parent
                                spacing: 6
                                IslandIcon {
                                    anchors.verticalCenter: parent.verticalCenter
                                    width: 13; height: 13
                                    iconName: "mosque"
                                    tint: stage.accentGold
                                }
                                Text {
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: (stage.isPreview ? "Önizleme · " : "")
                                        + stage.prayerLabel + " Ezanı"
                                        + (stage.prayerTime ? " · " + stage.prayerTime : "")
                                    textFormat: Text.PlainText
                                    color: stage.champagneTop
                                    font.family: Style.fontText
                                    font.pixelSize: Style.px(11, stage.numScale)
                                    font.weight: Font.DemiBold
                                }
                            }
                        }

                        Rectangle {
                            objectName: "prayerStandbyOverdueBadge"
                            visible: stage.overdueH >= 1
                            implicitWidth: overdueBadgeRow.implicitWidth + 18
                            implicitHeight: 28
                            Layout.preferredWidth: implicitWidth
                            Layout.preferredHeight: implicitHeight
                            radius: 14
                            color: "#8a340d13"
                            border.width: 1
                            border.color: "#78ff6b63"
                            Row {
                                id: overdueBadgeRow
                                anchors.centerIn: parent
                                spacing: 6
                                Rectangle {
                                    anchors.verticalCenter: parent.verticalCenter
                                    width: 6; height: 6; radius: 3
                                    color: "#ff6b63"
                                }
                                Text {
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: (stage.overduePrayer && stage.overduePrayer !== stage.prayerLabel ? stage.overduePrayer + " · " : "")
                                        + stage.overdueH + " saat gecikti"
                                    textFormat: Text.PlainText
                                    color: "#ffe1dd"
                                    font.family: Style.fontText
                                    font.pixelSize: Style.px(10.5, stage.numScale)
                                    font.weight: Font.DemiBold
                                }
                            }
                        }

                        Item { Layout.fillWidth: true }

                        Rectangle {
                            implicitWidth: remRow.implicitWidth + 18
                            implicitHeight: 28
                            Layout.preferredWidth: implicitWidth
                            Layout.preferredHeight: implicitHeight
                            radius: 14
                            color: "#a80a0d15"
                            border.width: 1
                            border.color: "#2cffffff"
                            Row {
                                id: remRow
                                anchors.centerIn: parent
                                spacing: 6
                                Rectangle {
                                    anchors.verticalCenter: parent.verticalCenter
                                    width: 6; height: 6; radius: 3
                                    color: stage.accentGold
                                    opacity: (stage.remSec % 2 === 0) ? 1.0 : 0.45
                                    Behavior on opacity { NumberAnimation { duration: 240 } }
                                }
                                Text {
                                    id: remTxt
                                    objectName: "prayerStandbyCountdown"
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: stage.remSec + " sn"
                                    textFormat: Text.PlainText
                                    color: "#dfe5f0"
                                    font.family: Style.fontNumbers
                                    font.pixelSize: Style.px(10.5, stage.numScale)
                                    font.weight: Font.DemiBold
                                    font.features: ({ "tnum": 1 })
                                }
                            }
                        }

                        QQC2.AbstractButton {
                            objectName: "prayerStandbyMuteBtn"
                            implicitWidth: 28; implicitHeight: 28
                            Layout.preferredWidth: 28; Layout.preferredHeight: 28
                            padding: 0; hoverEnabled: true
                            Accessible.name: dialog.muted ? "Sesi aç" : "Sesi kapat"
                            onClicked: dialog.muted = !dialog.muted
                            background: Rectangle {
                                radius: 14
                                color: parent.down ? "#c01a1e2a" : parent.hovered ? "#b8141824" : "#a80a0d15"
                                border.width: 1
                                border.color: dialog.muted ? "#2cffffff" : "#55f2c66d"
                            }
                            contentItem: Item {
                                IslandIcon {
                                    anchors.centerIn: parent
                                    width: 14; height: 14
                                    iconName: dialog.muted ? "mute" : "volume"
                                    tint: dialog.muted ? Style.textSecondary : stage.accentGold
                                }
                            }
                        }

                        QQC2.AbstractButton {
                            objectName: "prayerStandbyCloseBtn"
                            implicitWidth: 28; implicitHeight: 28
                            Layout.preferredWidth: 28; Layout.preferredHeight: 28
                            padding: 0; hoverEnabled: true
                            Accessible.name: "StandBy penceresini kapat"
                            onClicked: if (dialog.backend) dialog.backend.closeStandby()
                            background: Rectangle {
                                radius: 14
                                color: parent.down ? "#c01a1e2a" : parent.hovered ? "#b8141824" : "#a80a0d15"
                                border.width: 1; border.color: "#2cffffff"
                            }
                            contentItem: Item {
                                IslandIcon {
                                    anchors.centerIn: parent
                                    width: 13; height: 13
                                    iconName: "close"
                                    tint: Style.textPrimary
                                }
                            }
                        }
                    }

                    Item { Layout.fillHeight: true }

                    // Bottom Apple StandBy hero clock + clear typographic hierarchy + action dock.
                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 14

                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: 2

                            RowLayout {
                                Layout.fillWidth: true
                                spacing: 7
                                Rectangle {
                                    Layout.alignment: Qt.AlignVCenter
                                    width: 6; height: 6; radius: 3
                                    color: stage.accentGold
                                }
                                Text {
                                    objectName: "prayerStandbyHeadline"
                                    Layout.fillWidth: true
                                    text: stage.isPreview
                                        ? (stage.prayerLabel + " Vakti · StandBy Önizleme")
                                        : (stage.prayerLabel + " Vakti Girdi")
                                    textFormat: Text.PlainText
                                    color: stage.champagneTop
                                    font.family: Style.fontText
                                    font.pixelSize: Style.px(12.5, stage.numScale)
                                    font.weight: Font.DemiBold
                                    elide: Text.ElideRight
                                }
                            }

                            Item {
                                Layout.fillWidth: true
                                implicitHeight: clockTxt.implicitHeight + 2
                                Layout.preferredHeight: implicitHeight
                                Text {
                                    x: 0; y: 2
                                    text: clockTxt.text
                                    textFormat: Text.PlainText
                                    color: "#77000000"
                                    font: clockTxt.font
                                }
                                Text {
                                    id: clockTxt
                                    objectName: "prayerStandbyClock"
                                    text: dialog.rootItem ? String(dialog.rootItem.shortTimeString || "12:00") : "12:00"
                                    textFormat: Text.PlainText
                                    color: "#fcfdff"
                                    font.family: Style.fontNumbers
                                    font.pixelSize: Style.px(44, stage.numScale)
                                    font.weight: Font.DemiBold
                                    font.letterSpacing: -1.5
                                    font.features: ({ "tnum": 1 })
                                }
                            }

                            Text {
                                Layout.fillWidth: true
                                text: "Namazını kılmayı unutma  ·  "
                                    + (dialog.rootItem && dialog.rootItem.dateString ? String(dialog.rootItem.dateString) + " · " : "")
                                    + (dialog.backend ? String(dialog.backend.city || "İstanbul") : "İstanbul")
                                textFormat: Text.PlainText
                                color: "#ccd5e3"
                                font.family: Style.fontText
                                font.pixelSize: Style.px(11, stage.numScale)
                                font.weight: Font.Medium
                                elide: Text.ElideRight
                            }
                        }

                        RowLayout {
                            Layout.alignment: Qt.AlignBottom
                            Layout.bottomMargin: 2
                            spacing: 8

                            QQC2.AbstractButton {
                                objectName: "prayerStandbyDismissBtn"
                                implicitHeight: 38
                                implicitWidth: dismissTxt.implicitWidth + 28
                                Layout.preferredWidth: implicitWidth
                                Layout.preferredHeight: implicitHeight
                                padding: 0; hoverEnabled: true
                                Accessible.name: "Şimdi gizle"
                                onClicked: if (dialog.backend) dialog.backend.closeStandby()
                                background: Rectangle {
                                    radius: 19
                                    color: parent.down ? "#b81a1e2a" : parent.hovered ? "#ad151924" : "#9c0d111a"
                                    border.width: 1; border.color: "#38ffffff"
                                }
                                contentItem: Item {
                                    Text {
                                        id: dismissTxt
                                        anchors.centerIn: parent
                                        text: "Gizle"
                                        textFormat: Text.PlainText
                                        color: Style.textPrimary
                                        font.family: Style.fontText
                                        font.pixelSize: Style.px(12, stage.numScale)
                                        font.weight: Font.Medium
                                    }
                                }
                            }

                            QQC2.AbstractButton {
                                id: doneBtn
                                objectName: "prayerStandbyDoneBtn"
                                implicitHeight: 38
                                implicitWidth: doneRow.implicitWidth + 30
                                Layout.preferredWidth: implicitWidth
                                Layout.preferredHeight: implicitHeight
                                padding: 0; hoverEnabled: true
                                Accessible.name: "Namazı kıldım"
                                onClicked: if (dialog.backend) dialog.backend.markDone()
                                background: Rectangle {
                                    radius: 19
                                    gradient: Gradient {
                                        GradientStop { position: 0.0; color: doneBtn.down ? "#dca848" : doneBtn.hovered ? "#fce4a6" : stage.champagneTop }
                                        GradientStop { position: 1.0; color: doneBtn.down ? "#c59035" : doneBtn.hovered ? "#ecc065" : stage.champagneBottom }
                                    }
                                    border.width: 1
                                    border.color: "#55ffffff"
                                }
                                contentItem: Item {
                                    Row {
                                        id: doneRow
                                        anchors.centerIn: parent
                                        spacing: 6
                                        IslandIcon {
                                            anchors.verticalCenter: parent.verticalCenter
                                            width: 14; height: 14
                                            iconName: "check"
                                            tint: "#141008"
                                        }
                                        Text {
                                            anchors.verticalCenter: parent.verticalCenter
                                            text: "Kıldım"
                                            textFormat: Text.PlainText
                                            color: "#141008"
                                            font.family: Style.fontText
                                            font.pixelSize: Style.px(12.5, stage.numScale)
                                            font.weight: Font.Bold
                                        }
                                    }
                                }
                            }
                        }
                    }
                }

            // Crisp vector inner glass specular rim + outer warm gold bezel outside the masked media layer.
            Rectangle {
                anchors.fill: parent
                anchors.margins: 1
                radius: Math.max(4, stage.cardRadius - 1)
                color: "transparent"
                border.width: 1
                border.color: "#24ffffff"
            }
            Rectangle {
                anchors.fill: parent
                radius: stage.cardRadius
                color: "transparent"
                border.width: 1.25
                border.color: "#52f2c66d"
            }
        }
    }
}
