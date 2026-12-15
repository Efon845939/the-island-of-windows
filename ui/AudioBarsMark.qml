// SPDX-License-Identifier: GPL-3.0-or-later
import QtQuick
import "IslandStyle.js" as Style

// Live 6-bar slender audio equalizer bound directly to 6 independent real FFT bands (zero cross-smearing).
Item {
    id: bars
    required property var rootItem
    property bool active: true
    property color barColor: Style.gold
    property real barWidth: 1.25
    property real barSpacing: 1.3
    property real minBarHeight: 2.5

    readonly property var liveState: rootItem ? rootItem.livePillState : null
    readonly property var bands: liveState ? liveState.bands : [0, 0, 0, 0]
    readonly property var bands6: {
        if (liveState && liveState.bands6 && liveState.bands6.length === 6) return liveState.bands6;
        const b = bands || [0, 0, 0, 0];
        const b0 = Number(b[0] || 0), b1 = Number(b[1] || 0), b2 = Number(b[2] || 0), b3 = Number(b[3] || 0);
        return [b0, (b0 + b1) * 0.5, b1, b2, (b2 + b3) * 0.5, b3];
    }
    readonly property bool liveAudio: liveState ? liveState.liveAudio : false

    implicitWidth: Math.round(6 * barWidth + 5 * barSpacing)
    implicitHeight: 22

    Row {
        anchors.centerIn: parent
        spacing: bars.barSpacing
        Repeater {
            model: 6
            Rectangle {
                required property int index
                anchors.verticalCenter: parent.verticalCenter
                width: bars.barWidth
                radius: width / 2
                color: bars.barColor
                readonly property real rawBand: Math.max(0, Math.min(1, Number((bars.bands6 && bars.bands6[index]) || 0)))
                readonly property real energy: bars.active ? Math.max(0, Math.min(1, Math.pow(rawBand, 1.08))) : 0
                readonly property real maxBarH: Math.max(9, bars.height - 2)
                height: bars.minBarHeight + (maxBarH - bars.minBarHeight) * energy
                Behavior on height {
                    enabled: !bars.rootItem || bars.rootItem.reduceMotion !== true
                    NumberAnimation { duration: 36; easing.type: Easing.OutCubic }
                }
            }
        }
    }
}
