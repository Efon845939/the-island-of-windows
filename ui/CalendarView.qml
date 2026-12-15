import QtQuick
import QtQuick.Layouts
import QtQuick.Controls as QQC2
import "IslandStyle.js" as Style
import "I18n.js" as I18n
import "LinkText.js" as LinkText
import "native" as Native
RowLayout {
    id: calendar
    required property var rootItem
    property date month: new Date(new Date().getFullYear(), new Date().getMonth(), 1)
    property date selected: new Date()
    property bool upcoming: true
    readonly property var months: I18n.months(rootItem)
    readonly property var weekdays: I18n.weekdays(rootItem)
    function dateLabel(date) { return date.getDate()+" "+months[date.getMonth()]; }
    function eventDateLabel(date) { return dateLabel(date)+" · "+weekdays[(date.getDay()+6)%7]; }
    readonly property var calMeta: rootItem.calendarData || ({})
    readonly property var events: calMeta.events || []
    readonly property var syncData: calendarTools.data || ({})
    readonly property bool isAuth: syncData.authenticated === true || calMeta.syncState === "ok"
    property bool waitingOAuth: false
    property int oauthPollCount: 0
    onIsAuthChanged: if (isAuth) { waitingOAuth = false; oauthPollCount = 0; }
    readonly property string syncModeLabel: {
        const st = String(syncData.syncState || calMeta.syncState || "");
        const mode = String(calMeta.mode || "snapshot");
        if (calendarTools.busy) return I18n.t(rootItem, "cal.syncing");
        if (waitingOAuth && !isAuth) return I18n.t(rootItem, "cal.waiting_oauth");
        if (st === "ok" || mode === "oauth-sync") return "OAuth auto-sync";
        if (st === "offline_cached") return I18n.t(rootItem, "cal.offline");
        if (st === "auth_required") return I18n.t(rootItem, "cal.auth_req");
        return "Local ICS";
    }
    Native.LinuxTools { id: calendarTools; helper: Qt.resolvedUrl("../code/linux_tools.py") }
    Timer {
        id: oauthPollTimer
        interval: 2500; repeat: true
        running: calendar.waitingOAuth && !calendar.isAuth
        onTriggered: {
            calendar.oauthPollCount += 1;
            if (calendar.oauthPollCount > 72) {
                calendar.waitingOAuth = false;
                calendar.oauthPollCount = 0;
                return;
            }
            if (!calendarTools.busy) calendarTools.refresh("calendar");
            if (rootItem.notificationArchive && rootItem.notificationArchive.refreshCalendar)
                rootItem.notificationArchive.refreshCalendar();
        }
    }
    Connections {
        target: calendarTools
        function onChanged() {
            if (!calendarTools.busy && rootItem.notificationArchive && rootItem.notificationArchive.refreshCalendar) {
                rootItem.notificationArchive.refreshCalendar();
            }
        }
    }
    Connections {
        target: calendar.rootItem
        ignoreUnknownSignals:true
        function onCalendarSelectionRequestChanged(){calendar.focusRequestedEvent();}
        function onIslandVisibleChanged() {
            if (calendar.rootItem.islandVisible && !calendarTools.busy) calendarTools.refresh("calendar");
        }
    }
    function focusRequestedEvent() {
        const value=Number(rootItem.calendarFocusStart || 0);
        if(!isFinite(value) || value<=0)return;
        calendar.selected=new Date(value);
        calendar.month=new Date(calendar.selected.getFullYear(),calendar.selected.getMonth(),1);
        calendar.upcoming=false;
        Qt.callLater(function(){
            const index=calendar.shown.findIndex(function(event){return String(event.id || "")===String(rootItem.calendarSelectedEventId || "");});
            if(index>=0)eventList.positionViewAtIndex(index,ListView.Center);
        });
    }
    Component.onCompleted:{calendarTools.refresh("calendar");calendar.focusRequestedEvent();}
    function key(date) { return Qt.formatDate(date, "yyyy-MM-dd"); }
    function dayEvents(date) {
        const start = new Date(date.getFullYear(),date.getMonth(),date.getDate()).getTime();
        const end = start + 86400000;
        return events.filter(e => new Date(e.start).getTime() < end && new Date(e.end).getTime() > start);
    }
    function dayAt(index) { return new Date(month.getFullYear(),month.getMonth(),1-((month.getDay()+6)%7)+index); }
    readonly property var shown: upcoming ? events.filter(e=>new Date(e.end).getTime()>Date.now()).slice(0,40) : dayEvents(selected)
    spacing: 16
    // Month grid width is bounded: 57 % of the island's content width (expandedWidth minus the scene's
    // 28 px side margins), so 242 px at 480 and 276 px at 540. It does not read calendar.width, which
    // would loop through the RowLayout's implicit width. The events column takes the rest.
    readonly property real paneWidth: Math.round(Math.max(220, (rootItem.expandedWidth - 56) * 0.57))
    ColumnLayout {
        id: monthPane
        Layout.minimumWidth: calendar.paneWidth; Layout.maximumWidth: calendar.paneWidth; Layout.preferredWidth: calendar.paneWidth; Layout.fillHeight: true; spacing: 8
        RowLayout {
            Layout.fillWidth: true
            Text { Layout.fillWidth: true; text: calendar.months[calendar.month.getMonth()]+" "+calendar.month.getFullYear(); color: Style.textPrimary; font.family: Style.fontText; font.pixelSize: Style.px(Style.sizeTitle, rootItem.setting("fontScale",115)); font.weight: Font.DemiBold; elide: Text.ElideRight }
            IslandButton { text: I18n.t(rootItem, "media.prev"); iconName: "go-previous"; implicitWidth: 24; implicitHeight: 24; onClicked: calendar.month = new Date(calendar.month.getFullYear(),calendar.month.getMonth()-1,1); reducedMotion: rootItem.reduceMotion }
            NotchPillButton { textScale: rootItem.setting("fontScale",115); text: I18n.t(rootItem, "cal.today"); onClicked: { calendar.selected=new Date(); calendar.month=new Date(new Date().getFullYear(),new Date().getMonth(),1); calendar.upcoming=false; } }
            IslandButton { text: I18n.t(rootItem, "media.next"); iconName: "go-next"; implicitWidth: 24; implicitHeight: 24; onClicked: calendar.month = new Date(calendar.month.getFullYear(),calendar.month.getMonth()+1,1); reducedMotion: rootItem.reduceMotion }
        }
        Row {
            Layout.fillWidth: true; Layout.preferredHeight: 22
            Repeater {
                model: calendar.weekdays
                Text {
                    required property string modelData
                    width: monthPane.width/7; height: 22
                    horizontalAlignment: Text.AlignHCenter; verticalAlignment: Text.AlignVCenter
                    text: modelData; color: Style.textTertiary; font.family: Style.fontText; font.pixelSize: Style.px(Style.sizeMicro, rootItem.setting("fontScale",115)); font.weight: Font.DemiBold
                }
            }
        }
        Grid {
            id: monthGrid
            objectName: "monthGrid"
            Layout.fillWidth: true; Layout.preferredHeight: 216
            columns: 7; rowSpacing: 2; columnSpacing: 0
            Repeater {
                model: 42
                delegate: QQC2.AbstractButton {
                    id: day
                    required property int index
                    readonly property date date: calendar.dayAt(index)
                    readonly property bool chosen: calendar.key(date)===calendar.key(calendar.selected)
                    readonly property bool today: calendar.key(date)===calendar.key(new Date())
                    width: monthPane.width/7; height: 34
                    padding: 3
                    onClicked: {calendar.selected=date;calendar.upcoming=false;}
                    Accessible.name: calendar.dateLabel(date)
                    background: Rectangle {
                        anchors.centerIn: parent; width: Math.min(31, day.width - 2); height: width; radius: width / 2
                        color: day.chosen ? Style.gold : day.hovered ? Style.fillHover : "transparent"
                        border.width: day.today && !day.chosen ? 1 : 0; border.color: Style.goldStroke
                    }
                    contentItem: Item {
                        readonly property bool hasEvents: calendar.dayEvents(day.date).length > 0
                        Text {
                            anchors.centerIn: parent
                            anchors.verticalCenterOffset: parent.hasEvents ? -2 : 0
                            text: day.date.getDate(); color: day.chosen ? Style.inkOnAccent : day.date.getMonth()===calendar.month.getMonth() ? Style.textPrimary : Style.textDisabled
                            font.family: Style.fontNumbers
                            font.features: ({ "tnum": 1 })
                            font.pixelSize: Math.round(12 * rootItem.setting("fontScale",115) / 100); font.weight: day.today ? Font.DemiBold : Font.Normal
                        }
                        Rectangle { anchors.horizontalCenter: parent.horizontalCenter; anchors.bottom: parent.bottom; anchors.bottomMargin: 2; width: 4; height: 4; radius: 2; visible: parent.hasEvents; color: day.chosen ? Style.inkOnAccent : Style.gold }
                    }
                }
            }
        }
        Item { Layout.fillHeight: true }
        RowLayout {
            Layout.fillWidth: true; spacing: 6
            Text {
                objectName: "calendarSyncStatus"
                Layout.fillWidth: true
                text: calendar.isAuth
                    ? I18n.t(rootItem, "cal.synced", (calendar.calMeta.updatedAt ? Qt.formatTime(new Date(calendar.calMeta.updatedAt), "HH:mm") : "OAuth"))
                    : (calendar.waitingOAuth ? I18n.t(rootItem, "cal.waiting_oauth") : I18n.t(rootItem, "cal.signed_out"))
                color: Style.textTertiary
                font.family: Style.fontText
                font.pixelSize: Style.px(9, rootItem.setting("fontScale",115))
                maximumLineCount: 1
                elide: Text.ElideRight
            }
            NotchPillButton {
                objectName: "calendarSyncButton"
                implicitHeight: 22
                horizontalPadding: 8
                textScale: Math.round(rootItem.setting("fontScale",115) * 0.85)
                enabled: !calendarTools.busy
                text: calendarTools.busy ? "…" : (calendar.isAuth ? I18n.t(rootItem, "cal.sync") : (calendar.waitingOAuth ? "…" : I18n.t(rootItem, "cal.connect")))
                onClicked: {
                    if (calendar.isAuth) {
                        calendarTools.act("calendar", "sync", "");
                    } else {
                        calendar.waitingOAuth = true;
                        calendar.oauthPollCount = 0;
                        calendarTools.act("calendar", "login", "");
                    }
                }
            }
        }
    }
    ColumnLayout {
        id: eventsPane
        Layout.fillWidth: true; Layout.fillHeight: true; spacing: 12
        RowLayout {
            Layout.fillWidth: true
            Text { Layout.fillWidth: true; text: calendar.upcoming ? I18n.t(rootItem, "cal.upcoming") : calendar.dateLabel(calendar.selected); color: Style.textPrimary; font.family: Style.fontText; font.pixelSize: Style.px(Style.sizeTitle, rootItem.setting("fontScale",115)); font.weight: Font.DemiBold; elide: Text.ElideRight }
            NotchPillButton { textScale: rootItem.setting("fontScale",115); visible: !calendar.upcoming; text: I18n.t(rootItem, "cal.upcoming"); onClicked: calendar.upcoming=true }
        }
        ListView {
            id:eventList
            Layout.fillWidth: true; Layout.fillHeight: true; clip: true; spacing: 8
            model: calendar.shown
            QQC2.ScrollBar.vertical: QQC2.ScrollBar { policy: QQC2.ScrollBar.AlwaysOff }
            delegate: QQC2.AbstractButton {
                id: event
                required property var modelData
                width: ListView.view.width; implicitHeight: info.implicitHeight+22
                onClicked: if (LinkText.isValidWebUrl(modelData.url)) Qt.openUrlExternally(modelData.url)
                background: Rectangle { radius: Style.radiusField; color: event.down ? Style.fillPress : event.hovered || String(event.modelData.id || "")===String(rootItem.calendarSelectedEventId || "__none__") ? Style.fillHover : Style.fill; border.color: event.hovered ? Style.strokeHover : Style.stroke }
                contentItem: ColumnLayout {
                    id: info; spacing: 5
                    Text { Layout.fillWidth: true; Layout.leftMargin: 10; Layout.rightMargin: 10; text: calendar.eventDateLabel(new Date(event.modelData.start)) + (event.modelData.allDay ? (" · " + I18n.t(rootItem, "cal.all_day")) : " · " + Qt.formatTime(new Date(event.modelData.start),"HH:mm")); color: Style.gold; font.family: Style.fontText; font.pixelSize: Style.px(Style.sizeMicro, rootItem.setting("fontScale",115)); font.weight: Font.Medium; wrapMode: Text.WordWrap }
                    Text { Layout.fillWidth: true; Layout.leftMargin: 10; Layout.rightMargin: 10; text: event.modelData.title; textFormat: Text.PlainText; color: Style.textPrimary; font.family: Style.fontText; font.pixelSize: Style.px(Style.sizeLabel, rootItem.setting("fontScale",115)); wrapMode: Text.Wrap }
                }
            }
        }
        Text { visible: !calendar.shown.length; Layout.fillWidth: true; text: I18n.t(rootItem, "cal.no_events"); color: Style.textSecondary; font.family: Style.fontText; font.pixelSize: Style.px(Style.sizeLabel, rootItem.setting("fontScale",115)); wrapMode: Text.WordWrap }
        // fillWidth: a fixed-width button set the events column's minimum width and pushed it past the edge.
        NotchPillButton { Layout.fillWidth: true; textScale: rootItem.setting("fontScale",115); text: I18n.t(rootItem, "cal.open_google"); onClicked: Qt.openUrlExternally("https://calendar.google.com/calendar/u/0/r") }
    }
}
