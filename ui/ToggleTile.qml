// SPDX-License-Identifier: GPL-3.0-or-later
// Icon-only tile (Wi-Fi / Ethernet, Bluetooth, battery) for the home header. Flat solid colour, gold when on.
import QtQuick
import QtQuick.Controls as QQC2
import "IslandStyle.js" as Style
import "I18n.js" as I18n

QQC2.AbstractButton {
    id: tile
    property var rootItem: null
    property string label: ""
    property string iconOn: "wifi"
    property string iconOff: "wifi-off"
    // known=false: the helper has not reported this radio or sent null; a click asks again instead of toggling.
    property bool known: false
    property bool isOn: false
    // pending: a set command is running or a click is queued for this radio.
    property bool pending: false
    property string problem: ""
    property bool reducedMotion: false
    // Connected network or device, for screen readers only: the tile itself stays icon-only.
    property string detail: ""
    property int iconSize: 22
    property int batteryLevel: -1
    implicitWidth: 32
    implicitHeight: 32
    padding: 0
    hoverEnabled: true
    // Stays enabled while pending so the hover menu keeps working; the click handler checks pending.
    text: label + (!known ? " · " + I18n.t(tile.rootItem, "common.unavailable") : isOn ? " " + I18n.t(tile.rootItem, "common.on") + (detail ? " · " + detail : "") : " " + I18n.t(tile.rootItem, "common.off"))
    Accessible.name: text
    Accessible.role: Accessible.CheckBox
    Accessible.checkable: true
    Accessible.checked: known && isOn
    Accessible.description: problem || ""
    scale: down ? 0.94 : 1
    Behavior on scale { enabled: !tile.reducedMotion; SpringAnimation { spring: 5; damping: 0.8; epsilon: 0.001 } }
    background: Rectangle {
        radius: Style.capsule(height)
        // Subtle specular rim + dark frosted pill fill; icon carries semantic active state cleanly.
        color: tile.down ? Style.fillPress : tile.hovered ? Style.fillHover : "#05ffffff"
        Behavior on color { enabled: !tile.reducedMotion; ColorAnimation { duration: 120 } }
        border.width: tile.visualFocus ? Style.focusWidth : 0
        border.color: Style.gold
    }
    contentItem: Item {
        IslandIcon {
            anchors.centerIn: parent
            width: tile.iconSize; height: tile.iconSize
            iconName: tile.known && !tile.isOn ? tile.iconOff : tile.iconOn
            batteryLevel: tile.batteryLevel
            tint: tile.known && tile.isOn ? Style.gold : Style.textSecondary
            opacity: tile.pending ? 0.45 : tile.known ? 1 : 0.55
            Behavior on opacity { enabled: !tile.reducedMotion; SpringAnimation { spring: 5; damping: 0.8; epsilon: 0.001 } }
        }
    }
}
