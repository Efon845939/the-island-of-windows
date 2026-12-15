.pragma library
.import "I18n.js" as I18n

// Parse date-only calendar values in local time; Date("yyyy-MM-dd") otherwise means UTC.
function stamp(value) {
    if (typeof value !== "string" || !value.trim()) return NaN;
    const day = /^(\d{4})-(\d{2})-(\d{2})$/.exec(value);
    if (day) {
        const date = new Date(Number(day[1]), Number(day[2])-1, Number(day[3]));
        return date.getFullYear()===Number(day[1]) && date.getMonth()===Number(day[2])-1 && date.getDate()===Number(day[3]) ? date.getTime() : NaN;
    }
    return new Date(value).getTime();
}

function _normalizeEvent(event) {
    if (!event || event.status === "cancelled") return null;
    const start = stamp(event.start), end = stamp(event.end);
    if (!isFinite(start) || !isFinite(end) || end <= start) return null;
    return {
        id: String(event.id || event.start),
        title: String(event.title || "Event"),
        start: start,
        end: end,
        allDay: event.allDay === true,
        calendar: String(event.calendar || ""),
        location: String(event.location || ""),
        description: String(event.description || ""),
        meetingUrl: String(event.meetingUrl || ""),
        url: String(event.url || ""),
        attendeesCount: Number(event.attendeesCount || 0),
        organizer: String(event.organizer || "")
    };
}

function choose(events, now) {
    if ((!events || typeof events.length!=="number") || !isFinite(now)) return null;
    const valid = Array.prototype.map.call(events, _normalizeEvent).filter(function(event){return event!==null && event.end>now;});
    const active = valid.filter(function(event){return !event.allDay && event.start<=now;})
        .sort(function(a,b){return a.end-b.end || a.start-b.start;});
    const future = valid.filter(function(event){return event.start>now;})
        .sort(function(a,b){return a.start-b.start || Number(a.allDay)-Number(b.allDay);});
    const futureTimed = future.filter(function(event){return !event.allDay;});
    // An imminent timed event (e.g. starting in 4 min) takes priority over a long-running/multi-day active event.
    if (active.length) {
        if (futureTimed.length) {
            const untilNext = futureTimed[0].start - now;
            const activeLeft = active[0].end - now;
            if ((untilNext <= 1800000 && activeLeft > 7200000) || (untilNext <= 900000 && activeLeft > 300000)) {
                return futureTimed[0];
            }
        }
        return active[0];
    }
    const allDay = valid.filter(function(event){return event.allDay && event.start<=now;})
        .sort(function(a,b){return a.end-b.end;});
    const date = new Date(now), tomorrow = new Date(date.getFullYear(),date.getMonth(),date.getDate()+1).getTime();
    // A whole-day entry must not hide a timed appointment later today.
    if (future.length && (!allDay.length || future[0].start<tomorrow)) return future[0];
    return allDay.length ? allDay[0] : future.length ? future[0] : null;
}

function remaining(event, now, ctx) {
    if (!event) return "";
    if (event.allDay && event.start<=now) return I18n.t(ctx,"cal.today") + " · " + I18n.t(ctx,"cal.all_day");
    const ongoing=event.start<=now, delta=(ongoing?event.end:event.start)-now;
    const minutes=Math.max(1,Math.ceil(delta/60000));
    const days=Math.floor(minutes/1440), hours=Math.floor((minutes%1440)/60), mins=minutes%60;
    let value=days ? days+"d"+(hours?" "+hours+"h":"") : hours ? hours+"h"+(mins?" "+mins+"m":"") : minutes+"m";
    return ongoing ? I18n.t(ctx,"common.left",value) : I18n.t(ctx,"common.in_time",value);
}

function _pad2(n) { return n < 10 ? "0" + n : String(n); }
function _hhmm(ms) {
    const d = new Date(ms);
    return _pad2(d.getHours()) + ":" + _pad2(d.getMinutes());
}
function _sameDay(aMs, bMs) {
    const a = new Date(aMs), b = new Date(bMs);
    return a.getFullYear() === b.getFullYear() && a.getMonth() === b.getMonth() && a.getDate() === b.getDate();
}

function formatRange(event, ctx) {
    if (!event) return "";
    if (event.allDay) return I18n.t(ctx,"cal.all_day");
    return _hhmm(event.start) + " – " + _hhmm(event.end);
}

function durationLabel(event) {
    if (!event || event.allDay) return "";
    const mins = Math.max(1, Math.round((event.end - event.start) / 60000));
    const h = Math.floor(mins / 60), m = mins % 60;
    if (h > 0 && m > 0) return h + "h " + m + "m";
    if (h > 0) return h + "h";
    return mins + "m";
}

function timeBadge(event, now, ctx) {
    if (!event) return "";
    const same = _sameDay(event.start, now);
    if (event.allDay) return same ? I18n.t(ctx,"cal.today") : _pad2(new Date(event.start).getDate()) + "." + _pad2(new Date(event.start).getMonth() + 1);
    if (same) return _hhmm(event.start);
    const tomorrow = now + 86400000;
    if (_sameDay(event.start, tomorrow)) return I18n.t(ctx,"cal.tomorrow") + " " + _hhmm(event.start);
    const d = new Date(event.start);
    return _pad2(d.getDate()) + "." + _pad2(d.getMonth() + 1) + " " + _hhmm(event.start);
}

function upcomingList(events, now, excludeId, limit) {
    if (!events || typeof events.length !== "number" || !isFinite(now)) return [];
    const lim = limit > 0 ? limit : 3;
    const items = Array.prototype.map.call(events, _normalizeEvent)
        .filter(function(ev) { return ev !== null && ev.end > now && String(ev.id) !== String(excludeId || ""); })
        .sort(function(a, b) { return a.start - b.start || Number(a.allDay) - Number(b.allDay) || a.end - b.end; })
        .slice(0, lim);
    return items.map(function(ev) {
        return {
            id: ev.id,
            title: ev.title,
            start: ev.start,
            end: ev.end,
            allDay: ev.allDay,
            location: ev.location,
            calendar: ev.calendar,
            meetingUrl: ev.meetingUrl,
            url: ev.url,
            countdown: remaining(ev, now),
            timeBadge: timeBadge(ev, now)
        };
    });
}

function todayCount(events, now) {
    if (!events || typeof events.length !== "number" || !isFinite(now)) return 0;
    const d = new Date(now);
    const dayStart = new Date(d.getFullYear(), d.getMonth(), d.getDate()).getTime();
    const dayEnd = dayStart + 86400000;
    let n = 0;
    for (let i = 0; i < events.length; i++) {
        const ev = _normalizeEvent(events[i]);
        if (ev && ev.end > now && ev.start < dayEnd && ev.end > dayStart) n++;
    }
    return n;
}
