import QtQuick
import "Agenda.js" as Agenda

QtObject {
    id: upcoming
    property var calendarData: ({})
    property bool enabled: true
    property double nowMs: Date.now()
    readonly property var event: Agenda.choose(calendarData.events || [],nowMs)
    readonly property bool withinSatelliteWindow: !!event && !event.allDay && (event.start <= nowMs || (event.start - nowMs) <= 3600000)
    readonly property bool showDetails: !!event && !event.allDay && (event.start <= nowMs || (event.start - nowMs) <= 1800000)
    readonly property bool hasEvent: withinSatelliteWindow
    readonly property string title: event ? event.title : ""
    readonly property string countdown: Agenda.remaining(event,nowMs)
    readonly property bool ongoing: !!event && event.start<=nowMs
    readonly property string timeRange: Agenda.formatRange(event)
    readonly property string durationLabel: Agenda.durationLabel(event)
    readonly property string locationText: event && event.location ? String(event.location) : ""
    readonly property string descriptionText: event && event.description ? String(event.description) : ""
    readonly property string meetingUrl: event && event.meetingUrl ? String(event.meetingUrl) : ""
    readonly property string calendarName: event && event.calendar ? String(event.calendar) : ""
    readonly property int attendeesCount: event ? Number(event.attendeesCount || 0) : 0
    readonly property real progress: (ongoing && !event.allDay && event.end > event.start)
        ? Math.max(0, Math.min(1, (nowMs - event.start) / (event.end - event.start))) : 0
    readonly property var upcomingEvents: Agenda.upcomingList(calendarData && calendarData.events ? calendarData.events : [], nowMs, event ? event.id : "", 3)
    readonly property int todayTotalCount: Agenda.todayCount(calendarData && calendarData.events ? calendarData.events : [], nowMs)
    // The countdown stays alive independently of the open calendar page.
    property Timer clock: Timer {
        interval:15000;repeat:true;running:upcoming.enabled;triggeredOnStart:true
        onTriggered:upcoming.nowMs=Date.now()
    }
    onEnabledChanged: if(enabled)nowMs=Date.now()
}
