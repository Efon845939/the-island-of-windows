// SPDX-License-Identifier: GPL-3.0-or-later
// Dedicated prayer schedule and quick actions subview inside ToolsView ("Hızlı işlemler").
import QtQuick
import QtQuick.Layouts
import QtQuick.Controls as QQC2
import "IslandStyle.js" as Style

ColumnLayout {
    id: pview
    objectName: "prayerToolsView"
    required property var rootItem

    readonly property var backend: rootItem ? rootItem.prayer : null
    readonly property color warmGold: "#f0c36d"
    readonly property color doneGreen: "#72e88f"
    readonly property color overdueCoral: "#ffd0cc"
    readonly property real fontScale: rootItem ? rootItem.setting("fontScale", 115) : 115
    readonly property bool pending: !!(backend && backend.pendingActive === true)
    readonly property int overdueH: backend ? Number(backend.overdueHours || 0) : 0

    spacing: 6
    Component.onCompleted: {
        if (pview.backend && (!pview.backend.loaded || !pview.backend.schedule || !pview.backend.schedule.length) && typeof pview.backend.refresh === "function") {
            pview.backend.refresh();
        }
    }

    Rectangle {
        Layout.fillWidth: true
        implicitHeight: heroCol.implicitHeight + 14
        radius: Style.radiusCard
        color: Style.fill
        border.width: 1
        border.color: pview.overdueH >= 1 ? "#55ff453a" : pview.pending ? "#55f0c36d" : Style.strokeHover

        ColumnLayout {
            id: heroCol
            anchors.fill: parent
            anchors.margins: 7
            spacing: 6

            RowLayout {
                Layout.fillWidth: true
                spacing: 8
                Rectangle {
                    Layout.alignment: Qt.AlignVCenter
                    width: 28; height: 28; radius: 8
                    color: pview.overdueH >= 1 ? "#2eff453a" : pview.pending ? "#2af0c36d" : Style.solidHigh
                    IslandIcon {
                        anchors.centerIn: parent
                        width: 16; height: 16
                        iconName: "mosque"
                        tint: pview.overdueH >= 1 ? "#ff6b63" : pview.warmGold
                    }
                }
                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 1
                    Text {
                        objectName: "prayerViewTitle"
                        Layout.fillWidth: true
                        text: pview.backend ? String(pview.backend.cardTitleText || "Ezan vakitleri") : "Ezan vakitleri"
                        textFormat: Text.PlainText
                        color: pview.overdueH >= 1 ? pview.overdueCoral : pview.pending ? pview.warmGold : Style.textPrimary
                        font.family: Style.fontText
                        font.pixelSize: Style.px(Style.sizeLabel, pview.fontScale)
                        font.weight: Font.DemiBold
                        elide: Text.ElideRight
                        maximumLineCount: 1
                    }
                    Text {
                        objectName: "prayerViewSubtitle"
                        Layout.fillWidth: true
                        text: pview.backend ? String(pview.backend.cardSubtitleText || "") : ""
                        textFormat: Text.PlainText
                        color: Style.textSecondary
                        font.family: Style.fontText
                        font.pixelSize: Style.px(Style.sizeMicro, pview.fontScale)
                        elide: Text.ElideRight
                        maximumLineCount: 1
                    }
                }
                IslandButton {
                    objectName: "prayerViewRefreshBtn"
                    text: "Vakitleri yenile"
                    iconName: "reset"
                    implicitWidth: 26; implicitHeight: 26; iconSize: 14
                    reducedMotion: pview.rootItem ? pview.rootItem.reduceMotion : false
                    onClicked: if (pview.backend && typeof pview.backend.refresh === "function") pview.backend.refresh()
                }
            }

            RowLayout {
                Layout.fillWidth: true
                spacing: 6
                QQC2.AbstractButton {
                    objectName: "prayerViewStandbyBtn"
                    Layout.fillWidth: true
                    implicitHeight: 28
                    padding: 0; hoverEnabled: true
                    Accessible.name: "Cami StandBy videosunu oynat"
                    onClicked: if (pview.rootItem && typeof pview.rootItem.previewPrayerStandby === "function") pview.rootItem.previewPrayerStandby()
                    background: Rectangle {
                        radius: Style.capsule(height)
                        color: parent.down ? Style.fillPress : parent.hovered ? Style.fillHover : Style.solidHigh
                    }
                    contentItem: Item {
                        Row {
                            anchors.centerIn: parent; spacing: 5
                            IslandIcon { anchors.verticalCenter: parent.verticalCenter; width: 12; height: 12; iconName: "mosque"; tint: pview.warmGold }
                            Text {
                                anchors.verticalCenter: parent.verticalCenter
                                text: "StandBy 30sn"
                                textFormat: Text.PlainText
                                color: Style.textPrimary
                                font.family: Style.fontText
                                font.pixelSize: Style.px(Style.sizeMicro, pview.fontScale)
                                font.weight: Font.Medium
                            }
                        }
                    }
                }
                QQC2.AbstractButton {
                    objectName: "prayerViewPenaltyTestBtn"
                    Layout.fillWidth: true
                    implicitHeight: 28
                    padding: 0; hoverEnabled: true
                    Accessible.name: "Ekran kapatma cezası testi"
                    onClicked: if (pview.rootItem && typeof pview.rootItem.testPrayerPenalty === "function") pview.rootItem.testPrayerPenalty()
                    background: Rectangle {
                        radius: Style.capsule(height)
                        color: parent.down ? Style.fillPress : parent.hovered ? Style.fillHover : Style.solidHigh
                    }
                    contentItem: Item {
                        Text {
                            anchors.centerIn: parent
                            text: "Ceza Test"
                            textFormat: Text.PlainText
                            color: (pview.backend && pview.backend.penaltyActive) ? "#ff8a80" : Style.textSecondary
                            font.family: Style.fontText
                            font.pixelSize: Style.px(Style.sizeMicro, pview.fontScale)
                            font.weight: Font.Medium
                        }
                    }
                }
                QQC2.AbstractButton {
                    objectName: "prayerViewDoneBtn"
                    visible: pview.pending
                    Layout.fillWidth: true
                    implicitHeight: 28
                    padding: 0; hoverEnabled: true
                    Accessible.name: "Aktif namazı kıldım"
                    onClicked: if (pview.rootItem && typeof pview.rootItem.markPrayerDone === "function") pview.rootItem.markPrayerDone()
                    background: Rectangle {
                        radius: Style.capsule(height)
                        color: parent.down ? "#d8a84b" : parent.hovered ? "#f5cf7f" : pview.warmGold
                    }
                    contentItem: Item {
                        Row {
                            anchors.centerIn: parent; spacing: 4
                            IslandIcon { anchors.verticalCenter: parent.verticalCenter; width: 12; height: 12; iconName: "check"; tint: "#0c0d10" }
                            Text {
                                anchors.verticalCenter: parent.verticalCenter
                                text: "Kıldım"
                                textFormat: Text.PlainText
                                color: "#0c0d10"
                                font.family: Style.fontText
                                font.pixelSize: Style.px(Style.sizeMicro, pview.fontScale)
                                font.weight: Font.Bold
                            }
                        }
                    }
                }
            }
        }
    }

    ListView {
        id: scheduleList
        objectName: "prayerScheduleList"
        Layout.fillWidth: true
        Layout.fillHeight: true
        clip: true
        spacing: 5
        model: pview.backend ? (pview.backend.schedule || []) : []
        Text {
            anchors.centerIn: parent
            visible: scheduleList.count === 0
            text: "Ezan vakitleri yükleniyor… Sağ üstten yenileyebilirsiniz."
            textFormat: Text.PlainText
            color: Style.textSecondary
            font.family: Style.fontText
            font.pixelSize: Style.px(Style.sizeCaption, pview.fontScale)
        }
        delegate: Rectangle {
            id: slotRow
            required property var modelData
            readonly property bool isReq: modelData.required === true
            readonly property bool isDone: modelData.done === true
            readonly property bool isAct: modelData.active === true
            readonly property bool isNxt: modelData.next === true
            readonly property bool isMissedPast: isReq && !isDone && !isAct && modelData.passed === true && Number(modelData.endMs || 0) > (pview.backend ? Number(pview.backend.trackingSinceMs || 0) : 0)

            width: scheduleList.width
            height: 38
            radius: Style.radiusField
            color: isDone ? "#1c30d158" : isAct ? "#20f0c36d" : isMissedPast ? "#22ff453a" : Style.fill
            border.width: (isAct || isNxt || isDone || isMissedPast) ? 1 : 0
            border.color: isDone ? "#4430d158" : isMissedPast ? "#44ff453a" : isAct ? pview.warmGold : "#44f0c36d"

            RowLayout {
                anchors.fill: parent
                anchors.leftMargin: 12; anchors.rightMargin: 10
                spacing: 10

                Rectangle {
                    Layout.alignment: Qt.AlignVCenter
                    width: 8; height: 8; radius: 4
                    color: slotRow.isDone ? pview.doneGreen
                        : slotRow.isMissedPast ? "#ff6b63"
                        : (slotRow.isAct || slotRow.isNxt) ? pview.warmGold
                        : Style.textTertiary
                }
                Text {
                    Layout.alignment: Qt.AlignVCenter
                    text: String(modelData.label || "")
                    textFormat: Text.PlainText
                    color: slotRow.isDone ? pview.doneGreen : slotRow.isMissedPast ? pview.overdueCoral : (slotRow.isAct || slotRow.isNxt) ? pview.warmGold : Style.textPrimary
                    font.family: Style.fontText
                    font.pixelSize: Style.px(Style.sizeLabel, pview.fontScale)
                    font.weight: (slotRow.isAct || slotRow.isNxt) ? Font.DemiBold : Font.Medium
                }
                Text {
                    Layout.fillWidth: true
                    Layout.alignment: Qt.AlignVCenter
                    text: !slotRow.isReq ? "Güneş doğuşu"
                        : slotRow.isDone ? "Kılındı"
                        : slotRow.isAct ? "Vakit girdi"
                        : slotRow.isMissedPast ? "Kılınmadı"
                        : slotRow.isNxt ? "Sıradaki vakit"
                        : modelData.passed ? "Geçti" : "Bekliyor"
                    textFormat: Text.PlainText
                    color: Style.textSecondary
                    font.family: Style.fontText
                    font.pixelSize: Style.px(Style.sizeMicro, pview.fontScale)
                    elide: Text.ElideRight
                }
                Text {
                    Layout.alignment: Qt.AlignVCenter
                    text: String(modelData.time || "")
                    textFormat: Text.PlainText
                    color: slotRow.isDone ? pview.doneGreen : (slotRow.isAct || slotRow.isNxt) ? Style.textPrimary : Style.textSecondary
                    font.family: Style.fontNumbers
                    font.pixelSize: Style.px(Style.sizeLabel, pview.fontScale)
                    font.weight: Font.DemiBold
                    font.features: ({ "tnum": 1 })
                }
                QQC2.AbstractButton {
                    objectName: "prayerSlotToggle_" + String(modelData.id || "")
                    visible: slotRow.isReq
                    Layout.alignment: Qt.AlignVCenter
                    implicitHeight: 24; implicitWidth: slotBtnLbl.implicitWidth + 16
                    padding: 0; hoverEnabled: true
                    Accessible.name: String(modelData.label || "") + (slotRow.isDone ? " işaretini kaldır" : " kıldım")
                    onClicked: if (pview.rootItem && typeof pview.rootItem.togglePrayerKey === "function") pview.rootItem.togglePrayerKey(String(modelData.key || ""))
                    background: Rectangle {
                        radius: Style.capsule(height)
                        color: slotRow.isDone
                            ? (parent.down ? "#3630d158" : parent.hovered ? "#4430d158" : "#2830d158")
                            : (parent.down ? Style.fillPress : parent.hovered ? Style.fillHover : Style.solidHigh)
                    }
                    contentItem: Item {
                        Text {
                            id: slotBtnLbl
                            anchors.centerIn: parent
                            text: slotRow.isDone ? "✓ Kılındı" : "Kıldım"
                            textFormat: Text.PlainText
                            color: slotRow.isDone ? pview.doneGreen : Style.textPrimary
                            font.family: Style.fontText
                            font.pixelSize: Style.px(Style.sizeMicro, pview.fontScale)
                            font.weight: Font.Medium
                        }
                    }
                }
            }
        }
    }
}
