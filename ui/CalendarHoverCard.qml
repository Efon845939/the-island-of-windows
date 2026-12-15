// SPDX-License-Identifier: GPL-3.0-or-later
// Expanded Calendar Island revealed when hovering the Calendar Satellite pill.
// Uses pure Column/Row/Grid primitives (no QtQuick.Layouts feedback loops inside PlasmaCore.Dialog).
import QtQuick
import QtQuick.Controls as QQC2
import org.kde.plasma.core as PlasmaCore
import "IslandStyle.js" as Style
import "LinkText.js" as LinkText
import "I18n.js" as I18n

QtObject {
    id: controller
    required property var rootItem
    required property var satellite
    required property var agenda

    property bool open: false
    property date viewMonth: new Date(new Date().getFullYear(), new Date().getMonth(), 1)
    property date selectedDate: new Date()
    property bool customDaySelected: false

    readonly property int cardWidth: 484
    readonly property int fScale: rootItem && typeof rootItem.setting === "function" ? rootItem.setting("fontScale", 115) : 115
    readonly property var months: rootItem ? I18n.months(rootItem) : ["Jan","Feb","Mar","Apr","May","Jun","Jul","Aug","Sep","Oct","Nov","Dec"]
    readonly property var weekdays: rootItem ? I18n.weekdays(rootItem) : ["Mon","Tue","Wed","Thu","Fri","Sat","Sun"]
    readonly property var allEvents: (rootItem && rootItem.calendarData && Array.isArray(rootItem.calendarData.events)) ? rootItem.calendarData.events : []
    readonly property var eventDaySet: {
        const map = {};
        for (let i = 0; i < allEvents.length; i++) {
            const ev = allEvents[i];
            if (!ev) continue;
            const s = new Date(Number(ev.start));
            const e = new Date(Number(ev.end || ev.start) - 1);
            const startDay = new Date(s.getFullYear(), s.getMonth(), s.getDate());
            const endDay = new Date(e.getFullYear(), e.getMonth(), e.getDate());
            let guard = 0;
            for (let d = new Date(startDay); d <= endDay && guard < 31; d.setDate(d.getDate() + 1), guard++) {
                map[Qt.formatDate(d, "yyyy-MM-dd")] = true;
            }
        }
        return map;
    }
    readonly property bool pointerInside: !!(satellite && satellite.capsuleHovered === true) || cardHover.hovered
    readonly property bool allowed: !!(satellite && satellite.permitted === true && satellite.surfaceBlocked !== true
        && rootItem && rootItem.setting("showCalendarHoverCard", true)
        && rootItem.islandVisible !== true && rootItem.gestureStage === 0)

    function dateKey(d) { return Qt.formatDate(d, "yyyy-MM-dd"); }
    function dayAt(index) { return new Date(viewMonth.getFullYear(), viewMonth.getMonth(), 1 - ((viewMonth.getDay() + 6) % 7) + index); }
    function dayEvents(d) {
        const s = new Date(d.getFullYear(), d.getMonth(), d.getDate()).getTime();
        const e = s + 86400000;
        return allEvents.filter(ev => new Date(ev.start).getTime() < e && new Date(ev.end).getTime() > s);
    }

    function openMainEvent() {
        open = false;
        if (satellite && typeof satellite.showEvent === "function") satellite.showEvent();
    }

    function syncHover() {
        if (!allowed) {
            hoverOpenTimer.stop();
            hoverCloseTimer.stop();
            open = false;
            return;
        }
        if (pointerInside) {
            hoverCloseTimer.stop();
            if (!open && !hoverOpenTimer.running) hoverOpenTimer.restart();
        } else {
            hoverOpenTimer.stop();
            if (open && !hoverCloseTimer.running) hoverCloseTimer.restart();
        }
    }

    onAllowedChanged: syncHover()
    onPointerInsideChanged: syncHover()
    onOpenChanged: {
        if (open) {
            const now = new Date();
            selectedDate = now;
            viewMonth = new Date(now.getFullYear(), now.getMonth(), 1);
            customDaySelected = false;
        }
    }

    property var _hoverOpenTimer: Timer {
        id: hoverOpenTimer
        interval: 160
        repeat: false
        onTriggered: {
            if (controller.allowed && controller.pointerInside) {
                if (controller.agenda && controller.agenda.enabled === true) controller.agenda.nowMs = Date.now();
                controller.open = true;
            }
        }
    }

    property var _hoverCloseTimer: Timer {
        id: hoverCloseTimer
        interval: 230
        repeat: false
        onTriggered: {
            if (!controller.pointerInside) controller.open = false;
        }
    }

    property var _hoverWindow: PlasmaCore.Dialog {
        id: hoverCard
        objectName: "calendarSatelliteHoverCard"
        property real shown: (controller.open && controller.allowed) ? 1 : 0
        Behavior on shown { enabled: !(controller.rootItem && controller.rootItem.reduceMotion); NumberAnimation { duration: 170; easing.type: Easing.OutCubic } }
        visible: shown > 0.01 && controller.allowed
        title: "Dynamic Calendar Island"
        backgroundHints: PlasmaCore.Dialog.NoBackground
        location: PlasmaCore.Types.Floating
        type: PlasmaCore.Dialog.CriticalNotification
        flags: Qt.Tool | Qt.FramelessWindowHint | Qt.WindowDoesNotAcceptFocus
        outputOnly: false
        hideOnWindowDeactivate: false

        readonly property rect dispRect: controller.satellite ? controller.satellite.effDisplay : Qt.rect(0, 0, 1920, 1080)
        readonly property real minX: dispRect.x + 12
        readonly property real maxX: Math.max(minX, dispRect.x + dispRect.width - controller.cardWidth - 12)
        readonly property real desiredX: controller.satellite
            ? (controller.satellite.placeRight
                ? controller.satellite.targetX
                : (controller.satellite.targetX + controller.satellite.capsuleWidth - controller.cardWidth))
            : 12
        x: Math.round(Math.max(minX, Math.min(maxX, desiredX)))
        y: controller.satellite ? Math.round(controller.satellite.targetY + controller.satellite.capsuleHeight + 8) : 52

        mainItem: Item {
            readonly property real bodyHeight: Math.max(248, Math.round(Math.max(leftPane.implicitHeight, rightPane.implicitHeight) + 32))
            implicitWidth: controller.cardWidth
            implicitHeight: bodyHeight
            width: controller.cardWidth
            height: bodyHeight

            Rectangle {
                id: hoverCardSurface
                objectName: "calendarSatelliteHoverSurface"
                width: controller.cardWidth
                height: parent.bodyHeight
                radius: 26
                color: Style.surfaceSolid
                border.width: 0
                opacity: hoverCard.shown
                scale: 0.94 + 0.06 * hoverCard.shown
                transformOrigin: (controller.satellite && controller.satellite.placeRight) ? Item.TopLeft : Item.TopRight

                HoverHandler { id: cardHover }

                // Left pane: Month Grid
                Column {
                    id: leftPane
                    x: 18; y: 16
                    width: 214
                    spacing: 8

                    Item {
                        width: parent.width; height: 24
                        QQC2.AbstractButton {
                            id: prevM
                            anchors.left: parent.left; anchors.verticalCenter: parent.verticalCenter
                            width: 22; height: 22; padding: 0; hoverEnabled: true
                            onClicked: controller.viewMonth = new Date(controller.viewMonth.getFullYear(), controller.viewMonth.getMonth() - 1, 1)
                            background: Rectangle { radius: 11; color: prevM.hovered ? Style.fillHover : Style.fill }
                            contentItem: Item { IslandIcon { anchors.centerIn: parent; width: 12; height: 12; iconName: "back"; tint: Style.ink } }
                        }
                        Text {
                            anchors.left: prevM.right; anchors.leftMargin: 4
                            anchors.right: todayJumpBtn.visible ? todayJumpBtn.left : nextM.left; anchors.rightMargin: 4
                            anchors.verticalCenter: parent.verticalCenter
                            horizontalAlignment: Text.AlignHCenter; elide: Text.ElideRight
                            text: controller.months[controller.viewMonth.getMonth()] + " " + controller.viewMonth.getFullYear()
                            textFormat: Text.PlainText
                            color: Style.textPrimary; font.family: Style.fontDisplay
                            font.pixelSize: Style.px(13, controller.fScale); font.weight: Font.DemiBold
                        }
                        QQC2.AbstractButton {
                            id: todayJumpBtn
                            visible: controller.customDaySelected || controller.dateKey(controller.viewMonth) !== controller.dateKey(new Date(new Date().getFullYear(), new Date().getMonth(), 1))
                            anchors.right: nextM.left; anchors.rightMargin: 4; anchors.verticalCenter: parent.verticalCenter
                            width: todayJumpTxt.implicitWidth + 10; height: 20; padding: 0; hoverEnabled: true
                            onClicked: {
                                const now = new Date();
                                controller.viewMonth = new Date(now.getFullYear(), now.getMonth(), 1);
                                controller.selectedDate = now;
                                controller.customDaySelected = false;
                            }
                            background: Rectangle { radius: 10; color: todayJumpBtn.hovered ? Style.fillHover : Style.fill }
                            contentItem: Item {
                                Text { id: todayJumpTxt; anchors.centerIn: parent; text: controller.rootItem ? I18n.t(controller.rootItem, "cal.today") : "Today"; textFormat: Text.PlainText; color: Style.textPrimary; font.family: Style.fontText; font.pixelSize: Style.px(9.5, controller.fScale) }
                            }
                        }
                        QQC2.AbstractButton {
                            id: nextM
                            anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter
                            width: 22; height: 22; padding: 0; hoverEnabled: true
                            onClicked: controller.viewMonth = new Date(controller.viewMonth.getFullYear(), controller.viewMonth.getMonth() + 1, 1)
                            background: Rectangle { radius: 11; color: nextM.hovered ? Style.fillHover : Style.fill }
                            contentItem: Item { IslandIcon { anchors.centerIn: parent; width: 12; height: 12; iconName: "back"; rotation: 180; tint: Style.ink } }
                        }
                    }

                    Row {
                        width: parent.width; spacing: 2
                        readonly property real cellW: Math.floor((width - 12) / 7)
                        Repeater {
                            model: controller.weekdays
                            delegate: Text {
                                required property string modelData
                                width: parent.cellW; height: 14
                                horizontalAlignment: Text.AlignHCenter
                                text: modelData; textFormat: Text.PlainText
                                color: Style.textTertiary; font.family: Style.fontText
                                font.pixelSize: Style.px(9, controller.fScale); font.weight: Font.Medium
                            }
                        }
                    }

                    Grid {
                        width: parent.width
                        columns: 7
                        columnSpacing: 2; rowSpacing: 2
                        readonly property real cellW: Math.floor((width - 12) / 7)
                        readonly property string todayKey: Qt.formatDate(new Date(), "yyyy-MM-dd")
                        readonly property string selectedKey: controller.customDaySelected ? Qt.formatDate(controller.selectedDate, "yyyy-MM-dd") : ""
                        Repeater {
                            model: 42
                            delegate: QQC2.AbstractButton {
                                id: dayCell
                                required property int index
                                readonly property date dateVal: controller.dayAt(index)
                                readonly property string dKey: controller.dateKey(dateVal)
                                readonly property bool inMonth: dateVal.getMonth() === controller.viewMonth.getMonth()
                                readonly property bool isToday: dKey === parent.todayKey
                                readonly property bool isChosen: controller.customDaySelected && dKey === parent.selectedKey
                                readonly property bool hasEv: controller.eventDaySet[dKey] === true

                                width: parent.cellW; height: 27
                                padding: 0; hoverEnabled: true
                                onClicked: {
                                    controller.selectedDate = dayCell.dateVal;
                                    controller.customDaySelected = true;
                                }
                                background: Rectangle {
                                    radius: 9
                                    color: dayCell.isChosen ? Style.goldFillHover
                                        : dayCell.isToday ? Style.fillHover
                                        : dayCell.hovered ? Style.fill : "transparent"
                                }
                                contentItem: Item {
                                    Text {
                                        anchors.horizontalCenter: parent.horizontalCenter
                                        anchors.verticalCenter: parent.verticalCenter
                                        anchors.verticalCenterOffset: dayCell.hasEv ? -2 : 0
                                        text: dayCell.dateVal.getDate(); textFormat: Text.PlainText
                                        color: dayCell.isToday ? Style.gold : (dayCell.inMonth ? Style.textPrimary : Style.textDisabled)
                                        font.family: Style.fontNumbers
                                        font.pixelSize: Style.px(10.5, controller.fScale)
                                        font.weight: (dayCell.isToday || dayCell.isChosen) ? Font.DemiBold : Font.Normal
                                        font.features: ({ "tnum": 1 })
                                    }
                                    Rectangle {
                                        visible: dayCell.hasEv
                                        anchors.horizontalCenter: parent.horizontalCenter
                                        anchors.bottom: parent.bottom; anchors.bottomMargin: 1.5
                                        width: 3.5; height: 3.5; radius: 1.75
                                        color: dayCell.isToday ? Style.danger : Style.gold
                                    }
                                }
                            }
                        }
                    }
                }

                // Vertical hairline divider
                Rectangle {
                    x: 245; y: 18
                    width: 1
                    height: hoverCardSurface.height - 36
                    color: "#16ffffff"
                }

                // Right pane: Status & Events
                Column {
                    id: rightPane
                    x: 260; y: 16
                    width: controller.cardWidth - 278
                    spacing: 8

                    Item {
                        width: parent.width; height: 18
                        Rectangle {
                            id: statusDot
                            anchors.left: parent.left; anchors.verticalCenter: parent.verticalCenter
                            width: 7; height: 7; radius: 3.5
                            color: (controller.agenda && controller.agenda.ongoing) ? Style.green : Style.gold
                        }
                        Text {
                            anchors.left: statusDot.right; anchors.leftMargin: 6
                            anchors.right: cdPill.visible ? cdPill.left : parent.right; anchors.rightMargin: 6
                            anchors.verticalCenter: parent.verticalCenter
                            elide: Text.ElideRight; textFormat: Text.PlainText
                            text: controller.customDaySelected
                                ? (controller.selectedDate.getDate() + " " + controller.months[controller.selectedDate.getMonth()] + " · " + controller.weekdays[(controller.selectedDate.getDay() + 6) % 7])
                                : ((controller.agenda && controller.agenda.ongoing)
                                    ? (controller.rootItem ? I18n.t(controller.rootItem, "cal.happening_now") : "Happening Now")
                                    : ((controller.agenda && controller.agenda.todayTotalCount > 1)
                                        ? ((controller.rootItem ? I18n.t(controller.rootItem, "cal.upcoming") : "Upcoming") + " · " + controller.agenda.todayTotalCount)
                                        : (controller.rootItem ? I18n.t(controller.rootItem, "cal.upcoming_event") : "Upcoming Event")))
                            color: (controller.agenda && controller.agenda.ongoing && !controller.customDaySelected) ? Style.green : Style.gold
                            font.family: Style.fontText; font.pixelSize: Style.px(10.5, controller.fScale); font.weight: Font.DemiBold
                        }
                        Rectangle {
                            id: cdPill
                            visible: !controller.customDaySelected && !!(controller.agenda && controller.agenda.countdown !== "")
                            anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter
                            width: cdPillTxt.implicitWidth + 12; height: 18; radius: 9
                            color: Style.fill
                            Text {
                                id: cdPillTxt; anchors.centerIn: parent
                                text: controller.agenda ? controller.agenda.countdown : ""; textFormat: Text.PlainText
                                color: Style.textPrimary; font.family: Style.fontNumbers
                                font.pixelSize: Style.px(9.5, controller.fScale); font.features: ({ "tnum": 1 })
                            }
                        }
                    }

                    // Featured event tile
                    Rectangle {
                        visible: !controller.customDaySelected && !!(controller.agenda && controller.agenda.title !== "")
                        width: parent.width
                        height: visible ? (featuredCol.implicitHeight + 16) : 0
                        radius: 12; color: Style.fill

                        Column {
                            id: featuredCol
                            anchors.left: parent.left; anchors.right: parent.right; anchors.top: parent.top; anchors.margins: 8
                            spacing: 4

                            Item {
                                width: parent.width; height: Math.max(featuredTitle.implicitHeight, 14)
                                Rectangle { id: fBar; anchors.left: parent.left; anchors.top: parent.top; anchors.topMargin: 2; width: 3; height: 12; radius: 1.5; color: (controller.agenda && controller.agenda.accentColor) ? controller.agenda.accentColor : Style.gold }
                                Text {
                                    id: featuredTitle; objectName: "calendarHoverFullTitle"
                                    anchors.left: fBar.right; anchors.leftMargin: 7; anchors.right: parent.right
                                    text: controller.agenda ? controller.agenda.title : ""; textFormat: Text.PlainText
                                    color: Style.textPrimary; font.family: Style.fontText
                                    font.pixelSize: Style.px(12, controller.fScale); font.weight: Font.DemiBold
                                    wrapMode: Text.Wrap; maximumLineCount: 2; elide: Text.ElideRight
                                }
                            }
                            Text {
                                objectName: "calendarHoverTimeRange"
                                visible: !!(controller.agenda && controller.agenda.timeRange !== "")
                                width: parent.width; elide: Text.ElideRight; textFormat: Text.PlainText
                                text: controller.agenda ? controller.agenda.timeRange : ""
                                color: Style.textSecondary; font.family: Style.fontNumbers; font.pixelSize: Style.px(10, controller.fScale); font.features: ({ "tnum": 1 })
                            }
                            Rectangle {
                                visible: !!(controller.agenda && controller.agenda.ongoing && controller.agenda.progress > 0)
                                width: parent.width; height: 3; radius: 1.5; color: "#22ffffff"
                                Rectangle { height: parent.height; radius: 1.5; color: Style.green; width: Math.max(0, Math.min(parent.width, parent.width * (controller.agenda ? controller.agenda.progress : 0))) }
                            }
                            Text {
                                objectName: "calendarHoverLocation"
                                visible: !!(controller.agenda && controller.agenda.locationText !== "")
                                width: parent.width; elide: Text.ElideRight; textFormat: Text.PlainText
                                text: controller.agenda ? controller.agenda.locationText : ""
                                color: Style.textSecondary; font.family: Style.fontText; font.pixelSize: Style.px(10, controller.fScale)
                            }
                            Text {
                                objectName: "calendarHoverDescription"
                                visible: !!(controller.agenda && controller.agenda.descriptionText !== "")
                                width: parent.width; wrapMode: Text.Wrap; maximumLineCount: 2; elide: Text.ElideRight; textFormat: Text.PlainText
                                text: controller.agenda ? controller.agenda.descriptionText : ""
                                color: Style.textTertiary; font.family: Style.fontText; font.pixelSize: Style.px(9.5, controller.fScale)
                            }
                            QQC2.AbstractButton {
                                objectName: "calendarHoverJoinBtn"
                                visible: !!(controller.agenda && controller.agenda.meetingUrl !== "")
                                width: parent.width; height: 24; padding: 0; hoverEnabled: true
                                onClicked: { if (controller.agenda && controller.agenda.meetingUrl) LinkText.openSafeUrl(controller.agenda.meetingUrl); }
                                background: Rectangle { radius: 8; color: parent.hovered ? Style.goldFillHover : Style.goldFill }
                                contentItem: Item {
                                    Text { anchors.centerIn: parent; text: controller.rootItem ? I18n.t(controller.rootItem, "cal.join_meeting") : "Join Meeting"; textFormat: Text.PlainText; color: Style.gold; font.family: Style.fontText; font.pixelSize: Style.px(10.5, controller.fScale); font.weight: Font.Medium }
                                }
                            }
                        }
                        MouseArea { anchors.fill: parent; z: -1; cursorShape: Qt.PointingHandCursor; onClicked: controller.openMainEvent() }
                    }

                    // Selected day or upcoming queue
                    Column {
                        objectName: "calendarHoverUpcomingCol"
                        readonly property var shownRows: controller.customDaySelected
                            ? controller.dayEvents(controller.selectedDate).slice(0, 4)
                            : ((controller.agenda && controller.agenda.upcomingList) ? controller.agenda.upcomingList.slice(0, 3) : [])
                        width: parent.width
                        spacing: 4

                        Text {
                            visible: controller.customDaySelected && parent.shownRows.length === 0
                            width: parent.width
                            text: controller.rootItem ? I18n.t(controller.rootItem, "cal.no_events") : "No events on this day"
                            textFormat: Text.PlainText; color: Style.textTertiary
                            font.family: Style.fontText; font.pixelSize: Style.px(10.5, controller.fScale)
                        }

                        Repeater {
                            model: parent.shownRows
                            delegate: QQC2.AbstractButton {
                                required property var modelData
                                width: rightPane.width; height: 26; padding: 0; hoverEnabled: true
                                onClicked: {
                                    controller.open = false;
                                    if (controller.rootItem && typeof controller.rootItem.openCalendarEvent === "function") controller.rootItem.openCalendarEvent(modelData);
                                    else controller.openMainEvent();
                                }
                                background: Rectangle { radius: 8; color: parent.hovered ? Style.fillHover : Style.fill }
                                contentItem: Item {
                                    Text {
                                        id: upTimeLbl
                                        anchors.left: parent.left; anchors.leftMargin: 8; anchors.verticalCenter: parent.verticalCenter
                                        text: modelData.timeBadge || (modelData.allDay ? (controller.rootItem ? I18n.t(controller.rootItem, "cal.all_day") : "All day") : Qt.formatTime(new Date(modelData.start), "HH:mm"))
                                        textFormat: Text.PlainText; color: Style.gold; font.family: Style.fontNumbers
                                        font.pixelSize: Style.px(9.5, controller.fScale); font.features: ({ "tnum": 1 })
                                    }
                                    Text {
                                        anchors.left: upTimeLbl.right; anchors.leftMargin: 6; anchors.right: parent.right; anchors.rightMargin: 8; anchors.verticalCenter: parent.verticalCenter
                                        elide: Text.ElideRight; text: modelData.title || ""; textFormat: Text.PlainText
                                        color: Style.textPrimary; font.family: Style.fontText; font.pixelSize: Style.px(10.5, controller.fScale)
                                    }
                                }
                            }
                        }
                    }

                    QQC2.AbstractButton {
                        objectName: "calHoverOpenFullBtn"
                        width: parent.width; height: 26; padding: 0; hoverEnabled: true
                        onClicked: controller.openMainEvent()
                        background: Rectangle { radius: 13; color: parent.hovered ? Style.fillHover : Style.fill }
                        contentItem: Item {
                            Text {
                                anchors.centerIn: parent
                                text: controller.rootItem ? I18n.t(controller.rootItem, "cal.open_full") : "Open full Calendar"
                                textFormat: Text.PlainText; color: Style.textSecondary
                                font.family: Style.fontText; font.pixelSize: Style.px(10, controller.fScale); font.weight: Font.Medium
                            }
                        }
                    }
                }
            }
        }
    }
}
