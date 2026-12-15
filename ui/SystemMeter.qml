// SPDX-License-Identifier: GPL-3.0-or-later
// Passive power-menu readout. Same ksystemstats subscriptions; no extra polling or controls.
// Loaded optionally so an unavailable sensors module leaves the power menu working.
import QtQuick
import org.kde.ksysguard.sensors as Sensors
import "IslandStyle.js" as Style

Item {
    id: meter
    objectName: "powerSystemMeter"
    property bool samplingActive: true
    required property var rootItem
    readonly property real fontScale: rootItem.setting("fontScale",115)
    readonly property int numberSize: Math.max(10, Style.px(10, fontScale))
    readonly property bool live: samplingActive && visible && rootItem.islandVisible && rootItem.activeTab === -1
    function percent(value) {
        if (value === null || value === undefined || value === "" || !isFinite(Number(value))) return "—";
        return Math.round(Math.max(0, Math.min(100, Number(value)))) + "%";
    }
    readonly property string cpuText: "CPU " + percent(cpu.value)
    readonly property string ramText: "RAM " + percent(ram.value)
    readonly property string summary: cpuText + ", " + ramText
    implicitWidth: Math.ceil(widest.implicitWidth * 2 + values.spacing)
    Accessible.role: Accessible.StaticText
    Accessible.name: summary
    implicitHeight: values.implicitHeight
    Sensors.Sensor { id: cpu; objectName: "powerCpuSensor"; sensorId: "cpu/all/usage"; updateRateLimit: 2000; enabled: meter.live }
    Sensors.Sensor { id: ram; objectName: "powerRamSensor"; sensorId: "memory/physical/usedPercent"; updateRateLimit: 2000; enabled: meter.live }
    // Reserve the worst-case width so changing values never shifts the neighbouring buttons.
    Text { id: widest; visible: false; text: "RAM 100%"; font: cpuTextItem.font }
    Row {
        id: values
        spacing: 20
        Text {
            id: cpuTextItem
            objectName: "powerCpuText"
            text: meter.cpuText; textFormat: Text.PlainText
            color: Style.textPrimary; font.family: Style.fontNumbers; font.pixelSize: meter.numberSize
            font.weight: Font.DemiBold; font.features: ({ "tnum": 1 })
        }
        Text {
            id: ramTextItem
            objectName: "powerRamText"
            text: meter.ramText; textFormat: Text.PlainText
            color: Style.textPrimary; font: cpuTextItem.font
        }
    }
}
