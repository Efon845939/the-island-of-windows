// SPDX-License-Identifier: GPL-3.0-or-later
// Icon-only notification button. Turns green while unread notifications exist.
// Capsule surface uses the shared IslandStyle tokens (NotchControlSurface fill + hairline).
import QtQuick
import QtQuick.Controls as QQC2
import "IslandStyle.js" as Style
import "I18n.js" as I18n

QQC2.AbstractButton {
    id: bell
    property var rootItem: null
    property int unread: 0
    property bool showUnread: true
    property bool reducedMotion: false
    // countOnly: closed pill shows the unread number in a capsule instead of the bell icon (width unchanged:
    // a circle for one digit, a capsule for "12" / "99+").
    property bool countOnly: false
    property real textScale: 115
    property int iconSize: 22
    readonly property bool lit: showUnread && unread > 0
    implicitWidth: countOnly ? Math.max(implicitHeight, countLabel.implicitWidth + 14) : 32
    implicitHeight: 32
    padding: 0
    hoverEnabled: true
    text: lit ? I18n.t(bell.rootItem, "nav.notifications") + " · " + unread + " " + I18n.t(bell.rootItem, "notif.unread") : I18n.t(bell.rootItem, "nav.notifications")
    Accessible.name: text
    scale: down ? 0.94 : 1
    Behavior on scale { enabled: !bell.reducedMotion; SpringAnimation { spring: 5; damping: 0.8; epsilon: 0.001 } }
    background: Rectangle {
        radius: Style.capsule(height)
        // Closed pill: a black circle with a white outline around the unread number. Home header: flat tile.
        color: bell.countOnly ? (bell.down ? Style.fillPress : bell.hovered ? Style.fillHover : "#000000")
            : bell.down ? Style.fillPress : bell.hovered ? Style.fillHover : "#05ffffff"
        border.width: bell.countOnly ? 1.5 : bell.visualFocus ? Style.focusWidth : 0
        border.color: Style.gold
    }
    contentItem: Item {
        Text {
            id: countLabel
            visible: bell.countOnly
            anchors.centerIn: parent
            text: bell.unread > 99 ? "99+" : String(Math.max(0, bell.unread))
            textFormat: Text.PlainText
            color: bell.unread > 0 ? Style.textPrimary : Style.textSecondary
            font.family: Style.fontNumbers; font.pixelSize: Style.px(13, bell.textScale); font.weight: Font.Black; font.features: ({ "tnum": 1 })
        }
        IslandIcon {
            visible: !bell.countOnly
            anchors.centerIn: parent
            width: bell.iconSize; height: bell.iconSize
            iconName: "bell"
            tint: bell.lit ? Style.green : bell.hovered ? Style.ink : Style.textSecondary
        }
        // Unread count: small round badge at the bell's top-right, number only, capped at "9+".
        Rectangle {
            visible: bell.lit && !bell.countOnly
            anchors.right: parent.right; anchors.top: parent.top
            anchors.rightMargin: -2; anchors.topMargin: -2
            width: Math.max(height, badgeText.implicitWidth + 6); height: 15; radius: height / 2
            color: Style.green
            Text { id: badgeText; anchors.centerIn: parent; text: bell.unread > 9 ? "9+" : String(bell.unread); textFormat: Text.PlainText; color: Style.inkOnAccent; font.family: Style.fontNumbers; font.pixelSize: 9; font.weight: Font.Bold; font.features: ({ "tnum": 1 }) }
        }
    }
}
