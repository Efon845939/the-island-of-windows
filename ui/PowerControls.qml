// SPDX-License-Identifier: GPL-3.0-or-later
// Plasma's own power controls, the same objects its battery widget and control centres use, so the island
// and Plasma show one state for the power profile and for "block sleep and screen locking".
// Loaded through a Loader in main.qml: if this module is missing, only these controls go.
import QtQuick
import org.kde.plasma.private.batterymonitor as BatteryMonitor
QtObject {
    property var inhibition: BatteryMonitor.InhibitionControl {}
    property var profiles: BatteryMonitor.PowerProfilesControl {}
}
