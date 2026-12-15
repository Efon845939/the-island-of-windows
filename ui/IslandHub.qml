// SPDX-License-Identifier: GPL-3.0-or-later
// Adapted from Vorssaint NotchSectionsView.swift; Copyright (C) 2026 Vorssaint.
import QtQuick
import QtQuick.Layouts
import QtQuick.Controls as QQC2
import org.kde.kirigami as Kirigami
import "ShortcutOrder.js" as Shortcuts
import "IslandStyle.js" as Style
import "I18n.js" as I18n

Flickable {
    id: hub
    objectName: "islandShortcutStrip"
    required property var rootItem
    // Order comes from General.shortcutOrder; bad values fall back per ShortcutOrder.normalize.
    // Game Mode has no extra menu button here; it opens via 3-finger swipe down while the Game Mode island is active.
    readonly property var shown: Shortcuts.entries(rootItem.setting("shortcutOrder", Shortcuts.defaultString), rootItem).filter(entry => entry.tab !== 10 && rootItem.setting(entry.key, true))
    // Tiles share the row evenly; they only scroll when the row is narrower than one tile each.
    readonly property real tileWidth: Math.max(height, Math.floor((width - strip.spacing * Math.max(0, shown.length - 1)) / Math.max(1, shown.length)))
    // Takvim turns red only when an event overlaps today (same overlap rule as CalendarView.dayEvents).
    property int dayStamp: 0
    readonly property bool eventToday: {
        void dayStamp;
        const events = (rootItem.calendarData || {}).events || [];
        const now = new Date();
        const start = new Date(now.getFullYear(), now.getMonth(), now.getDate()).getTime();
        const end = start + 86400000;
        return events.some(e => new Date(e.start).getTime() < end && new Date(e.end).getTime() > start);
    }
    Timer { interval: 60000; repeat: true; running: hub.visible && hub.rootItem.islandVisible; onTriggered: hub.dayStamp++ }
    implicitHeight: 36
    contentWidth: strip.width
    contentHeight: height
    clip: true
    flickableDirection: Flickable.HorizontalFlick
    boundsBehavior: Flickable.StopAtBounds
    WheelHandler {
        target:null
        onWheel:event=>{
            const delta=event.angleDelta.x || event.angleDelta.y;
            if(!delta)return;
            hub.contentX=Math.max(0,Math.min(Math.max(0,hub.contentWidth-hub.width),hub.contentX-delta/2));
            event.accepted=true;
        }
    }
    Row {
        id: strip
        height: hub.height
        spacing: 8
        Repeater {
            model: hub.shown
            delegate: QQC2.AbstractButton {
                id: tile
                required property var modelData
                readonly property bool marked: modelData.tab === 4 && hub.eventToday
                readonly property bool activeHighlight: modelData.tab === 10 && hub.rootItem && (hub.rootItem.gameContextActive === true || hub.rootItem.manualGameMode === true)
                width: hub.tileWidth
                height: hub.height
                hoverEnabled: true
                padding: 0
                text: marked ? modelData.title + " · " + I18n.t(hub.rootItem, "cal.today") : activeHighlight ? modelData.title + " · " + I18n.t(hub.rootItem, "common.on") : modelData.title
                Accessible.name: text
                scale: down ? 0.94 : 1
                Behavior on scale { enabled: !hub.rootItem.reduceMotion; SpringAnimation { spring: 5; damping: 0.8; epsilon: 0.001 } }
                // Flat capsule in a solid colour; a border only as the focus ring.
                background: Rectangle {
                    radius: Style.capsule(height)
                    color: tile.activeHighlight
                        ? (tile.down || tile.hovered || tile.visualFocus ? Style.goldFillHover : Style.goldFill)
                        : (tile.down ? Style.fillPress : tile.hovered || tile.visualFocus ? Style.fillHover : Style.fill)
                    border.width: tile.visualFocus ? Style.focusWidth : 0
                    border.color: Style.gold
                }
                contentItem: Item {
                    IslandIcon {
                        id: hubIcon
                        anchors.centerIn: parent
                        width: 20; height: 20
                        iconName: tile.modelData.icon
                        tint: tile.activeHighlight ? Style.gold : Style.ink
                    }
                    // An event today: a small badge dot on the icon's top-right corner (like an app badge), with a
                    // dark ring so it reads cleanly against the glyph. The icon itself stays centred.
                    Rectangle {
                        objectName: "calendarTodayDot"
                        visible: tile.marked
                        width: 7; height: 7; radius: 3.5
                        color: Style.gold
                        border.width: 1.5; border.color: "#101010"
                        x: hubIcon.x + hubIcon.width - 4
                        y: hubIcon.y - 2
                    }
                }
                onClicked: hub.rootItem.activeTab = modelData.tab
            }
        }
    }
}
