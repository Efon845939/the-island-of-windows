// SPDX-License-Identifier: GPL-3.0-or-later
import QtQuick
import QtQuick.Layouts
import "native" as Native
import "IslandStyle.js" as Style
Item {
    id: hud
    required property var rootItem
    property bool active: false
    readonly property string fanMode: String(reader.data.platformProfile || "")
    Native.LinuxTools { id: reader; helper: Qt.resolvedUrl("../code/linux_tools.py") }
    function refresh() { if (active && !reader.busy) reader.refresh("powerstate"); }
    onActiveChanged: if (active) refresh()
    Component.onCompleted: refresh()
    Timer { interval: 5000; running: hud.active; repeat: true; onTriggered: hud.refresh() }
    RowLayout {
        anchors.centerIn: parent; spacing: 10
        Text { text: hud.rootItem.shortTimeString; color: Style.textPrimary; font.family: Style.fontNumbers; font.pixelSize: 12; font.weight: Font.DemiBold; font.features: ({"tnum":1}) }
        IslandIcon { visible: hud.fanMode !== ""; Layout.preferredWidth: 14; Layout.preferredHeight: 14; iconName: hud.fanMode === "performance" ? "performance" : hud.fanMode === "quiet" ? "leaf" : "balanced"; tint: Style.textSecondary }
        Text { visible: hud.fanMode !== ""; text: hud.fanMode === "performance" ? "Perf." : hud.fanMode === "quiet" ? "Sessiz" : "Dengeli"; color: Style.textSecondary; font.family: Style.fontText; font.pixelSize: 10 }
    }
}
