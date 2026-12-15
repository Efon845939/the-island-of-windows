// SPDX-License-Identifier: GPL-3.0-or-later
import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Effects
import "IslandStyle.js" as Style
import "ControlCenterCatalog.js" as CCCatalog
import "I18n.js" as I18n
import "native" as Native

// Focused Control Center group panes with balanced Apple bento density and zero Layout cycles.
Item {
    id: groupHost
    required property var rootItem
    required property var homeView
    property string activeGroup: "connectivity"
    property string groupOrderSetting: CCCatalog.defaultGroupOrderString
    property string hiddenGroupsSetting: ""

    objectName: "ccGroupHost"
    readonly property url helper: Qt.resolvedUrl("../code/linux_tools.py")
    readonly property int fScale: rootItem && typeof rootItem.setting === "function" ? rootItem.setting("fontScale", 115) : 115
    Native.LinuxTools { id: displayTools; helper: groupHost.helper }
    onActiveGroupChanged: if (activeGroup === "display" && !displayTools.busy) displayTools.refresh("display_modes")
    Component.onCompleted: if (activeGroup === "display") displayTools.refresh("display_modes")

    component DisplayTogglePill: QQC2.AbstractButton {
        id: dpBtn
        property bool activeState: false
        property string iconName: ""
        property string labelText: ""
        property string accentHex: "#ffffff"
        property string activeFill: "#12ffffff"
        property string activeBorder: "#38ffffff"
        property bool badgeStyle: false
        property bool statusDotMode: false
        padding: 0; hoverEnabled: true
        scale: down ? 0.96 : 1.0
        Behavior on scale { enabled: !(groupHost.rootItem && groupHost.rootItem.reduceMotion); SpringAnimation { spring: 5.5; damping: 0.8 } }
        background: Rectangle {
            radius: dpBtn.badgeStyle ? 13 : 10
            color: dpBtn.activeState ? dpBtn.activeFill : (dpBtn.hovered ? "#10ffffff" : "#05ffffff")
            border.width: 0.9
            border.color: dpBtn.activeState ? dpBtn.activeBorder : (dpBtn.hovered ? "#2cffffff" : "#1cffffff")
            Behavior on color { enabled: !(groupHost.rootItem && groupHost.rootItem.reduceMotion); ColorAnimation { duration: 130 } }
        }
        contentItem: Item {
            Row {
                visible: dpBtn.badgeStyle
                anchors.left: parent.left; anchors.leftMargin: 10; anchors.right: parent.right; anchors.rightMargin: 10
                anchors.verticalCenter: parent.verticalCenter
                spacing: 8
                Rectangle {
                    anchors.verticalCenter: parent.verticalCenter
                    width: 26; height: 26; radius: 13
                    color: dpBtn.activeState ? dpBtn.activeFill : "#18ffffff"
                    border.width: 0.75
                    border.color: dpBtn.activeState ? dpBtn.activeBorder : "#20ffffff"
                    IslandIcon { anchors.centerIn: parent; width: 14; height: 14; iconName: dpBtn.iconName; tint: dpBtn.activeState ? dpBtn.accentHex : Style.textSecondary }
                }
                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    width: Math.max(40, parent.width - 34)
                    elide: Text.ElideRight
                    text: dpBtn.labelText; textFormat: Text.PlainText
                    color: dpBtn.activeState ? Style.textPrimary : Style.textBody
                    font.family: Style.fontText; font.pixelSize: 12; font.weight: dpBtn.activeState ? Font.DemiBold : Font.Medium
                }
            }
            Row {
                visible: !dpBtn.badgeStyle
                anchors.centerIn: parent; spacing: 6
                Rectangle {
                    visible: dpBtn.statusDotMode
                    anchors.verticalCenter: parent.verticalCenter
                    width: 6; height: 6; radius: 3
                    color: dpBtn.activeState ? "#30d158" : "#44ffffff"
                }
                IslandIcon {
                    visible: !dpBtn.statusDotMode && dpBtn.iconName !== ""
                    anchors.verticalCenter: parent.verticalCenter; width: 13; height: 13
                    iconName: dpBtn.iconName; tint: dpBtn.activeState ? dpBtn.accentHex : Style.textSecondary
                }
                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    text: dpBtn.labelText; textFormat: Text.PlainText
                    color: dpBtn.activeState ? Style.textPrimary : Style.textSecondary
                    font.family: Style.fontText; font.pixelSize: 11; font.weight: Font.Medium
                }
            }
        }
    }
    readonly property var inlineGroupsModel: {
        const _lang = I18n.langCode(groupHost.rootItem);
        void _lang;
        return CCCatalog.inlineGroups(groupHost.groupOrderSetting, groupHost.hiddenGroupsSetting, groupHost.rootItem);
    }
    readonly property var activeEntry: {
        const _lang = I18n.langCode(groupHost.rootItem);
        void _lang;
        return CCCatalog.entryById(groupHost.activeGroup, groupHost.rootItem);
    }

    readonly property real activePaneHeight: headerRow.height + 12 + (
        activeGroup === "media" ? mediaPane.implicitHeight
        : activeGroup === "connectivity" ? connectivityPane.implicitHeight
        : activeGroup === "display" ? displayPane.implicitHeight
        : 260
    )
    implicitHeight: activePaneHeight

    // Top group icon + title + inline group indicator dots
    Item {
        id: headerRow
        z: 20
        anchors.left: parent.left; anchors.right: parent.right; anchors.top: parent.top
        height: 28

        IslandIcon {
            id: headIcon
            anchors.left: parent.left; anchors.verticalCenter: parent.verticalCenter
            width: 16; height: 16
            iconName: String(groupHost.activeEntry.icon || "control-center")
            tint: Style.gold
        }

        Text {
            anchors.left: headIcon.right; anchors.leftMargin: 8
            anchors.verticalCenter: parent.verticalCenter
            anchors.right: dotsRow.left; anchors.rightMargin: 10
            elide: Text.ElideRight; textFormat: Text.PlainText
            text: String(groupHost.activeEntry.title || I18n.t(groupHost.rootItem, "cc.title"))
            color: Style.textPrimary
            font.family: Style.fontDisplay
            font.pixelSize: Style.px(15, groupHost.fScale)
            font.weight: Font.DemiBold
        }

        ControlCenterPagerDots {
            id: dotsRow
            objectName: "ccGroupPagerDots"
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            rootItem: groupHost.rootItem
            activeGroup: groupHost.activeGroup
            activeTab: -1
            groupOrderSetting: groupHost.groupOrderSetting
            hiddenGroupsSetting: groupHost.hiddenGroupsSetting
            onEntrySelected: (groupId, tabId, stepDir) => {
                if (groupHost.homeView && typeof groupHost.homeView.navigatePagerEntry === "function") {
                    groupHost.homeView.navigatePagerEntry(groupId, tabId, stepDir);
                }
            }
            onStepRequested: stepDir => {
                if (groupHost.homeView && typeof groupHost.homeView.stepPager === "function") {
                    groupHost.homeView.stepPager(stepDir);
                }
            }
        }
    }

    // ── Group 1: Connectivity, Power & Live Telemetry ──
    Column {
        id: connectivityPane
        objectName: "ccGroupConnectivityPane"
        visible: groupHost.activeGroup === "connectivity"
        anchors.left: parent.left; anchors.right: parent.right
        anchors.top: headerRow.bottom; anchors.topMargin: 12
        spacing: 10

        readonly property string activeSpeedKey: {
            const hv = groupHost.homeView;
            if (!hv) return "";
            if (hv.wired) return (groupHost.rootItem && groupHost.rootItem.wiredName) ? ("wired:" + groupHost.rootItem.wiredName) : "__wired__";
            const ssid = hv.radioNames && hv.radioNames.wifi ? String(hv.radioNames.wifi) : "";
            return ssid;
        }
        readonly property var speedEntry: (groupHost.homeView && groupHost.homeView.speedMap && activeSpeedKey)
            ? groupHost.homeView.speedMap[activeSpeedKey] : null

        Row {
            width: parent.width
            spacing: 10
            readonly property real halfW: Math.floor((width - spacing) / 2)

            Rectangle {
                id: wifiMenuCard
                objectName: "ccWifiMenuCard"
                width: parent.halfW; height: 68; radius: Style.radiusCard
                readonly property bool wifiActive: !!(groupHost.homeView.wired || groupHost.homeView.radios.wifi)
                color: wifiMenuMouse.containsMouse ? "#16ffffff" : (wifiActive ? "#10ffffff" : Style.fill)
                border.width: 0.75; border.color: wifiActive ? "#18ffffff" : "#0bffffff"
                Behavior on color { enabled: !(groupHost.rootItem && groupHost.rootItem.reduceMotion); ColorAnimation { duration: 130 } }
                MouseArea {
                    id: wifiMenuMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        if (groupHost.homeView && typeof groupHost.homeView.openControlMenu === "function") {
                            groupHost.homeView.openControlMenu("wifi");
                        }
                    }
                }
                IslandIcon {
                    id: connWifiIcon
                    anchors.left: parent.left; anchors.leftMargin: 14; anchors.verticalCenter: parent.verticalCenter
                    width: 20; height: 20
                    iconName: groupHost.homeView.wired ? "ethernet" : (groupHost.homeView.radios.wifi ? "wifi" : "wifi-off")
                    tint: wifiMenuCard.wifiActive ? Style.gold : Style.textSecondary
                }
                Column {
                    anchors.left: connWifiIcon.right; anchors.leftMargin: 11; anchors.right: wifiSwitchPill.left; anchors.rightMargin: 8; anchors.verticalCenter: parent.verticalCenter
                    spacing: 2
                    Text { width: parent.width; elide: Text.ElideRight; text: groupHost.homeView.wired ? "Ethernet" : I18n.t(groupHost.rootItem, "home.wifi"); textFormat: Text.PlainText; color: Style.textPrimary; font.family: Style.fontText; font.pixelSize: Style.px(Style.sizeCaption, groupHost.fScale); font.weight: Font.DemiBold }
                    Text { width: parent.width; elide: Text.ElideRight; text: (groupHost.homeView.wired ? String((groupHost.rootItem && groupHost.rootItem.wiredName) || I18n.t(groupHost.rootItem, "cc.net.connected")) : String((groupHost.homeView.radioNames && groupHost.homeView.radioNames.wifi) || (groupHost.homeView.radios.wifi ? I18n.t(groupHost.rootItem, "cc.net.connected") : I18n.t(groupHost.rootItem, "common.off")))) + "  ›"; textFormat: Text.PlainText; color: Style.textSecondary; font.family: Style.fontText; font.pixelSize: Style.px(Style.sizeMicro, groupHost.fScale) }
                }
                Rectangle {
                    id: wifiSwitchPill
                    objectName: "ccWifiRadioSwitch"
                    anchors.right: parent.right; anchors.rightMargin: 11; anchors.verticalCenter: parent.verticalCenter
                    z: 2
                    width: 34; height: 20; radius: 10
                    readonly property bool onState: groupHost.homeView.radios.wifi === true
                    color: onState ? "#30d158" : "#26ffffff"
                    Behavior on color { enabled: !(groupHost.rootItem && groupHost.rootItem.reduceMotion); ColorAnimation { duration: 150 } }
                    Rectangle {
                        width: 14; height: 14; radius: 7
                        anchors.verticalCenter: parent.verticalCenter
                        x: wifiSwitchPill.onState ? (parent.width - width - 3) : 3
                        color: "#ffffff"
                        Behavior on x { enabled: !(groupHost.rootItem && groupHost.rootItem.reduceMotion); NumberAnimation { duration: 150; easing.type: Easing.OutCubic } }
                    }
                    MouseArea {
                        anchors.fill: parent
                        anchors.margins: -4
                        cursorShape: Qt.PointingHandCursor
                        onClicked: groupHost.homeView.toggleRadio("wifi")
                    }
                }
            }

            Rectangle {
                id: btMenuCard
                objectName: "ccBluetoothMenuCard"
                width: parent.halfW; height: 68; radius: Style.radiusCard
                readonly property bool btActive: groupHost.homeView.radios.bluetooth === true
                color: btMenuMouse.containsMouse ? "#16ffffff" : (btActive ? "#10ffffff" : Style.fill)
                border.width: 0.75; border.color: btActive ? "#18ffffff" : "#0bffffff"
                Behavior on color { enabled: !(groupHost.rootItem && groupHost.rootItem.reduceMotion); ColorAnimation { duration: 130 } }
                MouseArea {
                    id: btMenuMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        if (groupHost.homeView && typeof groupHost.homeView.openControlMenu === "function") {
                            groupHost.homeView.openControlMenu("bluetooth");
                        }
                    }
                }
                IslandIcon {
                    id: connBtIcon
                    anchors.left: parent.left; anchors.leftMargin: 14; anchors.verticalCenter: parent.verticalCenter
                    width: 20; height: 20
                    iconName: btMenuCard.btActive ? "bluetooth" : "bluetooth-off"
                    tint: btMenuCard.btActive ? Style.gold : Style.textSecondary
                }
                Column {
                    anchors.left: connBtIcon.right; anchors.leftMargin: 11; anchors.right: btSwitchPill.left; anchors.rightMargin: 8; anchors.verticalCenter: parent.verticalCenter
                    spacing: 2
                    Text { width: parent.width; elide: Text.ElideRight; text: I18n.t(groupHost.rootItem, "home.bluetooth"); textFormat: Text.PlainText; color: Style.textPrimary; font.family: Style.fontText; font.pixelSize: Style.px(Style.sizeCaption, groupHost.fScale); font.weight: Font.DemiBold }
                    Text { width: parent.width; elide: Text.ElideRight; text: String((groupHost.homeView.radioNames && groupHost.homeView.radioNames.bluetooth) || (btMenuCard.btActive ? I18n.t(groupHost.rootItem, "common.on") : I18n.t(groupHost.rootItem, "common.off"))) + "  ›"; textFormat: Text.PlainText; color: Style.textSecondary; font.family: Style.fontText; font.pixelSize: Style.px(Style.sizeMicro, groupHost.fScale) }
                }
                Rectangle {
                    id: btSwitchPill
                    objectName: "ccBluetoothRadioSwitch"
                    anchors.right: parent.right; anchors.rightMargin: 11; anchors.verticalCenter: parent.verticalCenter
                    z: 2
                    width: 34; height: 20; radius: 10
                    readonly property bool onState: groupHost.homeView.radios.bluetooth === true
                    color: onState ? "#0a84ff" : "#26ffffff"
                    Behavior on color { enabled: !(groupHost.rootItem && groupHost.rootItem.reduceMotion); ColorAnimation { duration: 150 } }
                    Rectangle {
                        width: 14; height: 14; radius: 7
                        anchors.verticalCenter: parent.verticalCenter
                        x: btSwitchPill.onState ? (parent.width - width - 3) : 3
                        color: "#ffffff"
                        Behavior on x { enabled: !(groupHost.rootItem && groupHost.rootItem.reduceMotion); NumberAnimation { duration: 150; easing.type: Easing.OutCubic } }
                    }
                    MouseArea {
                        anchors.fill: parent
                        anchors.margins: -4
                        cursorShape: Qt.PointingHandCursor
                        onClicked: groupHost.homeView.toggleRadio("bluetooth")
                    }
                }
            }
        }

        // Power Profile & Battery Bento Card
        Rectangle {
            width: parent.width
            height: 92
            radius: Style.radiusCard
            color: Style.fill
            border.width: 0.75; border.color: "#18ffffff"
            Column {
                anchors.fill: parent; anchors.margins: 12
                spacing: 10
                Item {
                    width: parent.width; height: 24
                    Row {
                        anchors.left: parent.left; anchors.verticalCenter: parent.verticalCenter
                        spacing: 7
                        IslandIcon {
                            anchors.verticalCenter: parent.verticalCenter
                            width: 15; height: 15
                            iconName: groupHost.homeView.charge === "charging" ? "battery-charging" : (groupHost.homeView.charge === "plugged" ? "battery-plug" : "battery")
                            batteryLevel: groupHost.homeView.batteryLevel
                            tint: (groupHost.homeView.lowPowerActive || groupHost.homeView.saver) ? Style.gold : Style.ink
                        }
                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            text: I18n.t(groupHost.rootItem, "home.battery") + (groupHost.homeView.batteryLevel >= 0 ? (" · " + groupHost.homeView.batteryLevel + "%") : "") + "  ›"
                            textFormat: Text.PlainText; color: Style.textPrimary
                            font.family: Style.fontText; font.pixelSize: Style.px(Style.sizeCaption, groupHost.fScale); font.weight: Font.DemiBold
                        }
                    }
                    MouseArea {
                        anchors.left: parent.left; anchors.top: parent.top; anchors.bottom: parent.bottom; anchors.right: lpMenuPill.left; anchors.rightMargin: 8
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            if (groupHost.homeView && typeof groupHost.homeView.openControlMenu === "function") {
                                groupHost.homeView.openControlMenu("power");
                            }
                        }
                    }
                    QQC2.AbstractButton {
                        id: lpMenuPill
                        anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter
                        height: 24; width: lpLbl.implicitWidth + 18; padding: 0; hoverEnabled: true
                        onClicked: groupHost.homeView.toggleSaver()
                        background: Rectangle { radius: 12; color: (groupHost.homeView.lowPowerActive || groupHost.homeView.saver) ? Style.goldFill : Style.fillHover }
                        contentItem: Item {
                            Text { id: lpLbl; anchors.centerIn: parent; text: I18n.t(groupHost.rootItem, "home.low_power"); textFormat: Text.PlainText; color: (groupHost.homeView.lowPowerActive || groupHost.homeView.saver) ? Style.gold : Style.textPrimary; font.family: Style.fontText; font.pixelSize: Style.px(Style.sizeMicro, groupHost.fScale); font.weight: Font.Medium }
                        }
                    }
                }

                Rectangle {
                    width: parent.width; height: 34; radius: 11; color: "#12000000"
                    Row {
                        anchors.fill: parent; anchors.margins: 3; spacing: 3
                        readonly property real segW: (width - 6) / 3
                        Repeater {
                            model: ["power-saver", "balanced", "performance"]
                            delegate: QQC2.AbstractButton {
                                id: profBtn
                                required property string modelData
                                readonly property bool activeProf: groupHost.homeView.activeProfile === modelData
                                width: parent.segW; height: parent.height; padding: 0; hoverEnabled: true
                                enabled: groupHost.homeView.profileList.indexOf(modelData) >= 0
                                opacity: enabled ? 1.0 : 0.45
                                onClicked: groupHost.homeView.setProfile(modelData)
                                background: Rectangle { radius: 8; color: profBtn.activeProf ? Style.goldFill : (profBtn.hovered ? Style.fillHover : "transparent") }
                                contentItem: Item {
                                    Row {
                                        anchors.centerIn: parent; spacing: 5
                                        IslandIcon { anchors.verticalCenter: parent.verticalCenter; width: 13; height: 13; iconName: profBtn.modelData === "power-saver" ? "leaf" : (profBtn.modelData === "performance" ? "performance" : "balanced"); tint: profBtn.activeProf ? Style.gold : Style.ink }
                                        Text {
                                            anchors.verticalCenter: parent.verticalCenter
                                            text: profBtn.modelData === "power-saver" ? I18n.t(groupHost.rootItem, "home.quiet") : (profBtn.modelData === "performance" ? I18n.t(groupHost.rootItem, "home.perf") : I18n.t(groupHost.rootItem, "home.balanced"))
                                            textFormat: Text.PlainText; color: profBtn.activeProf ? Style.gold : Style.textPrimary
                                            font.family: Style.fontText; font.pixelSize: Style.px(Style.sizeMicro, groupHost.fScale); font.weight: Font.Medium
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }

        // System Telemetry + Network Speed Bento Row (balances layout height cleanly with zero dead space)
        Row {
            width: parent.width
            spacing: 10
            readonly property real halfW: Math.floor((width - spacing) / 2)

            Rectangle {
                width: parent.halfW; height: 86; radius: Style.radiusCard; color: Style.fill
                border.width: 0.75; border.color: "#18ffffff"
                Column {
                    anchors.fill: parent; anchors.margins: 12; spacing: 6
                    Grid {
                        width: parent.width; columns: 2; columnSpacing: 10; rowSpacing: 7
                        readonly property real cellW: Math.floor((width - columnSpacing) / 2)
                        Repeater {
                            model: [
                                { k: "CPU", v: groupHost.homeView.cpuUsage, col: Style.gold },
                                { k: "RAM", v: groupHost.homeView.ramUsage, col: "#30d158" },
                                { k: "GPU", v: groupHost.homeView.gpuUsage, col: "#0a84ff" },
                                { k: "VRAM", v: groupHost.homeView.vramUsage, col: "#bf5af2" }
                            ]
                            delegate: Column {
                                required property var modelData
                                width: parent.cellW; spacing: 3
                                Item {
                                    width: parent.width; height: 13
                                    Text { anchors.left: parent.left; anchors.verticalCenter: parent.verticalCenter; text: modelData.k; textFormat: Text.PlainText; color: Style.textSecondary; font.family: Style.fontText; font.pixelSize: 10; font.weight: Font.Medium }
                                    Text { anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter; text: modelData.v >= 0 ? (Math.round(modelData.v) + "%") : "—"; textFormat: Text.PlainText; color: Style.textPrimary; font.family: Style.fontNumbers; font.pixelSize: 10; font.weight: Font.DemiBold; font.features: ({ "tnum": 1 }) }
                                }
                                Rectangle {
                                    width: parent.width; height: 3.5; radius: 1.75; color: "#22ffffff"
                                    Rectangle {
                                        width: modelData.v >= 0 ? Math.max(3, Math.round(parent.width * Math.min(100, modelData.v) / 100)) : 0
                                        height: parent.height; radius: 1.75
                                        color: modelData.col
                                    }
                                }
                            }
                        }
                    }
                }
            }

            Rectangle {
                width: parent.halfW; height: 86; radius: Style.radiusCard; color: Style.fill
                border.width: 0.75; border.color: "#18ffffff"
                Column {
                    anchors.fill: parent; anchors.margins: 12; spacing: 8
                    Item {
                        width: parent.width; height: 22
                        Item {
                            anchors.left: parent.left; anchors.right: spBtn.left; anchors.rightMargin: 6; anchors.verticalCenter: parent.verticalCenter
                            height: 16
                            IslandIcon { id: spIcon; anchors.left: parent.left; anchors.verticalCenter: parent.verticalCenter; width: 13; height: 13; iconName: "network"; tint: Style.gold }
                            Text { anchors.left: spIcon.right; anchors.leftMargin: 6; anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter; elide: Text.ElideRight; text: connectivityPane.speedEntry && connectivityPane.speedEntry.pingMs >= 0 ? (Math.round(connectivityPane.speedEntry.pingMs) + " ms") : I18n.t(groupHost.rootItem, "cc.section.speed"); textFormat: Text.PlainText; color: Style.textPrimary; font.family: Style.fontNumbers; font.pixelSize: 11; font.weight: Font.DemiBold; font.features: ({ "tnum": 1 }) }
                        }
                        QQC2.AbstractButton {
                            id: spBtn
                            anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter
                            height: 22; width: spLbl.implicitWidth + 14; padding: 0; hoverEnabled: true
                            onClicked: groupHost.homeView.runSpeedtest()
                            background: Rectangle { radius: 11; color: spBtn.hovered ? Style.goldFill : Style.fillHover }
                            contentItem: Item {
                                Text { id: spLbl; anchors.centerIn: parent; text: I18n.t(groupHost.rootItem, "cc.speed.run"); textFormat: Text.PlainText; color: Style.gold; font.family: Style.fontText; font.pixelSize: 10; font.weight: Font.DemiBold }
                            }
                        }
                    }
                    Row {
                        width: parent.width; spacing: 10
                        Column {
                            width: (parent.width - 10) / 2; spacing: 2
                            Text { text: "↓ Download"; textFormat: Text.PlainText; color: Style.textSecondary; font.family: Style.fontText; font.pixelSize: 10 }
                            Text {
                                text: connectivityPane.speedEntry && connectivityPane.speedEntry.downMbps >= 0 ? (Math.round(connectivityPane.speedEntry.downMbps) + " Mbps") : "— Mbps"
                                textFormat: Text.PlainText; color: Style.textPrimary; font.family: Style.fontNumbers; font.pixelSize: 12; font.weight: Font.DemiBold; font.features: ({ "tnum": 1 })
                            }
                        }
                        Column {
                            width: (parent.width - 10) / 2; spacing: 2
                            Text { text: "↑ Upload"; textFormat: Text.PlainText; color: Style.textSecondary; font.family: Style.fontText; font.pixelSize: 10 }
                            Text {
                                text: connectivityPane.speedEntry && connectivityPane.speedEntry.upMbps >= 0 ? (Math.round(connectivityPane.speedEntry.upMbps) + " Mbps") : "— Mbps"
                                textFormat: Text.PlainText; color: Style.textPrimary; font.family: Style.fontNumbers; font.pixelSize: 12; font.weight: Font.DemiBold; font.features: ({ "tnum": 1 })
                            }
                        }
                    }
                }
            }
        }

        // Quick Session Actions Row (Noctalia-inspired Lock Screen & Display Off)
        Row {
            id: ccSessionBar
            objectName: "ccSessionBar"
            width: parent.width; spacing: 10
            readonly property real halfW: (width - spacing) / 2
            DisplayTogglePill {
                objectName: "ccSessionLockButton"
                width: parent.halfW; height: 32
                iconName: "lock"
                labelText: I18n.t(groupHost.rootItem, "cc.session.lock")
                activeState: false
                onClicked: {
                    if (groupHost.homeView && typeof groupHost.homeView.recordQuickTileTap === "function") groupHost.homeView.recordQuickTileTap("lock_screen");
                    if (groupHost.rootItem && typeof groupHost.rootItem.closeIsland === "function") groupHost.rootItem.closeIsland();
                    if (groupHost.rootItem && groupHost.rootItem.screenPower && typeof groupHost.rootItem.screenPower.lockScreen === "function") {
                        if (!groupHost.rootItem.screenPower.lockScreen()) displayTools.act("display_modes", "lock_screen", "");
                    } else {
                        displayTools.act("display_modes", "lock_screen", "");
                    }
                }
            }
            DisplayTogglePill {
                objectName: "ccSessionDisplayButton"
                width: parent.halfW; height: 32
                iconName: "sun"
                readonly property bool dispOff: !!(groupHost.rootItem && groupHost.rootItem.screenPower && groupHost.rootItem.screenPower.off)
                labelText: I18n.t(groupHost.rootItem, dispOff ? "cc.session.display_on" : "cc.session.display_off")
                activeState: dispOff
                enabled: !!(groupHost.rootItem && groupHost.rootItem.screenPower && groupHost.rootItem.screenPower.available)
                onClicked: if (groupHost.rootItem && groupHost.rootItem.screenPower) groupHost.rootItem.screenPower.toggle()
            }
        }
    }

    // ── Group 2: Display & Lighting ──
    Column {
        id: displayPane
        objectName: "ccGroupDisplayPane"
        visible: groupHost.activeGroup === "display"
        anchors.left: parent.left; anchors.right: parent.right
        anchors.top: headerRow.bottom; anchors.topMargin: 12
        spacing: 10

        readonly property int screenPct: (groupHost.rootItem && groupHost.rootItem.brightness && groupHost.rootItem.brightness.available)
            ? Number(groupHost.rootItem.brightness.percent || 1) : 100
        readonly property bool kbdAvail: !!(groupHost.rootItem && groupHost.rootItem.keyboardBrightness && groupHost.rootItem.keyboardBrightness.available)
        readonly property var dModes: displayTools.data || ({})
        readonly property bool isDarkMode: dModes.darkMode === true
        readonly property bool nightLightAvail: dModes.nightLightAvailable !== false
        readonly property bool nightLightOn: dModes.nightLightEnabled === true || dModes.nightLightRunning === true

        Rectangle {
            width: parent.width
            height: dispCol.implicitHeight + 24
            radius: Style.radiusCard
            color: Style.fill
            border.width: 0.75; border.color: "#18ffffff"
            Column {
                id: dispCol
                anchors.left: parent.left; anchors.right: parent.right; anchors.top: parent.top; anchors.margins: 12
                spacing: 12

                Item {
                    width: parent.width; height: 32
                    IslandButton {
                        id: dispBtn; anchors.left: parent.left; anchors.verticalCenter: parent.verticalCenter
                        quiet: true; implicitWidth: 32; implicitHeight: 32; iconName: "sun"
                        text: I18n.t(groupHost.rootItem, "home.brightness")
                        enabled: !!(groupHost.rootItem && groupHost.rootItem.screenPower && groupHost.rootItem.screenPower.available)
                        prominent: !!(groupHost.rootItem && groupHost.rootItem.screenPower && groupHost.rootItem.screenPower.off)
                        onClicked: if (groupHost.rootItem && groupHost.rootItem.screenPower) groupHost.rootItem.screenPower.toggle()
                        reducedMotion: groupHost.rootItem ? groupHost.rootItem.reduceMotion === true : false
                    }
                    NotchLevelSlider {
                        anchors.left: dispBtn.right; anchors.leftMargin: 10
                        anchors.right: dispPct.left; anchors.rightMargin: 8; anchors.verticalCenter: parent.verticalCenter
                        from: 1; to: 100; thickness: 5
                        enabled: !!(groupHost.rootItem && groupHost.rootItem.brightness && groupHost.rootItem.brightness.available)
                        value: displayPane.screenPct
                        onMoved: {
                            if (groupHost.rootItem && groupHost.rootItem.appBrightness) groupHost.rootItem.appBrightness.userSetScreen(value);
                            else if (groupHost.rootItem && groupHost.rootItem.brightness) groupHost.rootItem.brightness.setPercent(value);
                        }
                    }
                    Text { id: dispPct; anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter; width: 38; horizontalAlignment: Text.AlignRight; text: (groupHost.rootItem && groupHost.rootItem.brightness && groupHost.rootItem.brightness.available) ? (displayPane.screenPct + "%") : "—"; color: Style.textSecondary; font.family: Style.fontNumbers; font.pixelSize: Style.px(Style.sizeMicro, groupHost.fScale); font.features: ({ "tnum": 1 }) }
                }

                // Quick Brightness Presets
                Row {
                    width: parent.width; spacing: 6
                    readonly property real chipW: (width - 18) / 4
                    Repeater {
                        model: [25, 50, 75, 100]
                        delegate: QQC2.AbstractButton {
                            id: brPreset
                            required property int modelData
                            readonly property bool near: Math.abs(displayPane.screenPct - modelData) <= 5
                            width: parent.chipW; height: 26; padding: 0; hoverEnabled: true
                            enabled: !!(groupHost.rootItem && groupHost.rootItem.brightness && groupHost.rootItem.brightness.available)
                            onClicked: {
                                if (groupHost.rootItem && groupHost.rootItem.appBrightness) groupHost.rootItem.appBrightness.userSetScreen(modelData);
                                else if (groupHost.rootItem && groupHost.rootItem.brightness) groupHost.rootItem.brightness.setPercent(modelData);
                            }
                            background: Rectangle { radius: 9; color: brPreset.near ? Style.goldFill : (brPreset.hovered ? Style.fillHover : "#10ffffff") }
                            contentItem: Item {
                                Text { anchors.centerIn: parent; text: modelData + "%"; textFormat: Text.PlainText; color: brPreset.near ? Style.gold : Style.textSecondary; font.family: Style.fontNumbers; font.pixelSize: 11; font.weight: Font.Medium; font.features: ({ "tnum": 1 }) }
                            }
                        }
                    }
                }

                Item {
                    width: parent.width; height: 32
                    visible: displayPane.kbdAvail
                    IslandIcon { id: kbdIco; anchors.left: parent.left; anchors.leftMargin: 7; anchors.verticalCenter: parent.verticalCenter; width: 18; height: 18; iconName: "keyboard-brightness"; tint: Style.ink }
                    NotchLevelSlider {
                        anchors.left: kbdIco.right; anchors.leftMargin: 17
                        anchors.right: kbdPct.left; anchors.rightMargin: 8; anchors.verticalCenter: parent.verticalCenter
                        from: 0; to: 100; thickness: 5
                        value: (groupHost.rootItem && groupHost.rootItem.keyboardBrightness) ? Number(groupHost.rootItem.keyboardBrightness.percent || 0) : 0
                        onMoved: {
                            if (groupHost.rootItem && groupHost.rootItem.appBrightness) groupHost.rootItem.appBrightness.userSetKeyboard(value);
                            else if (groupHost.rootItem && groupHost.rootItem.keyboardBrightness) groupHost.rootItem.keyboardBrightness.setPercent(value);
                        }
                    }
                    Text { id: kbdPct; anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter; width: 38; horizontalAlignment: Text.AlignRight; text: (groupHost.rootItem && groupHost.rootItem.keyboardBrightness) ? (groupHost.rootItem.keyboardBrightness.percent + "%") : "—"; color: Style.textSecondary; font.family: Style.fontNumbers; font.pixelSize: Style.px(Style.sizeMicro, groupHost.fScale); font.features: ({ "tnum": 1 }) }
                }
            }
        }

        // Apple Control Center Display Modes: Dark Mode, Night Shift, Per-App & Island Appearance
        Rectangle {
            width: parent.width; height: dispAppearCol.implicitHeight + 24; radius: Style.radiusCard; color: Style.fill
            border.width: 0.75; border.color: "#18ffffff"
            Column {
                id: dispAppearCol
                anchors.fill: parent; anchors.margins: 12; spacing: 8
                Text {
                    text: I18n.t(groupHost.rootItem, "cc.section.appearance")
                    textFormat: Text.PlainText; color: Style.textSecondary
                    font.family: Style.fontText; font.pixelSize: Style.px(Style.sizeMicro, groupHost.fScale); font.weight: Font.DemiBold
                }
                Row {
                    width: parent.width; spacing: 8
                    readonly property real colW: (width - 8) / 2
                    DisplayTogglePill {
                        objectName: "ccDisplayDarkModeButton"
                        width: parent.colW; height: 42
                        badgeStyle: true
                        iconName: displayPane.isDarkMode ? "moon" : "sun"
                        labelText: I18n.t(groupHost.rootItem, displayPane.isDarkMode ? "cc.display.darkmode" : "cc.display.lightmode")
                        activeState: displayPane.isDarkMode
                        accentHex: "#64d2ff"
                        activeFill: "#1c0a84ff"
                        activeBorder: "#440a84ff"
                        Accessible.name: labelText
                        onClicked: {
                            if (groupHost.homeView && typeof groupHost.homeView.recordQuickTileTap === "function") groupHost.homeView.recordQuickTileTap("dark_mode");
                            displayTools.act("display_modes", "darkmode_toggle", "");
                        }
                    }
                    DisplayTogglePill {
                        objectName: "ccDisplayNightLightButton"
                        width: parent.colW; height: 42
                        badgeStyle: true
                        iconName: "nightlight"
                        labelText: I18n.t(groupHost.rootItem, "cc.display.nightlight")
                        activeState: displayPane.nightLightOn
                        accentHex: "#ffb340"
                        activeFill: "#20ff9f0a"
                        activeBorder: "#48ff9f0a"
                        enabled: displayPane.nightLightAvail
                        Accessible.name: labelText
                        onClicked: {
                            if (groupHost.homeView && typeof groupHost.homeView.recordQuickTileTap === "function") groupHost.homeView.recordQuickTileTap("night_light");
                            displayTools.act("display_modes", "nightlight_toggle", "");
                        }
                    }
                }
                Row {
                    width: parent.width; spacing: 8
                    readonly property real colW: (width - 8) / 2
                    DisplayTogglePill {
                        objectName: "ccDisplayPerAppButton"
                        width: parent.colW; height: 30
                        iconName: "mixer"
                        labelText: I18n.t(groupHost.rootItem, "cc.display.per_app")
                        activeState: !!(groupHost.rootItem && groupHost.rootItem.appBrightness && groupHost.rootItem.appBrightness.currentHasAnyCustom)
                        accentHex: "#ffb340"
                        activeFill: "#1aff9f0a"
                        activeBorder: "#3aff9f0a"
                        onClicked: {
                            if (groupHost.homeView && typeof groupHost.homeView.openControlMenu === "function") {
                                groupHost.homeView.openControlMenu("brightness");
                            }
                        }
                    }
                    DisplayTogglePill {
                        objectName: "ccDisplayResetAllButton"
                        width: parent.colW; height: 30
                        iconName: "sun"
                        labelText: I18n.t(groupHost.rootItem, "cc.display.reset_all")
                        activeState: false
                        onClicked: if (groupHost.rootItem && groupHost.rootItem.appBrightness && typeof groupHost.rootItem.appBrightness.resetAllToHundred === "function") groupHost.rootItem.appBrightness.resetAllToHundred()
                    }
                }
                Row {
                    width: parent.width; spacing: 8
                    readonly property real colW: (width - 8) / 2
                    DisplayTogglePill {
                        id: glassBtn
                        width: parent.colW; height: 28
                        statusDotMode: true
                        labelText: I18n.t(groupHost.rootItem, "cc.display.glass")
                        activeState: !groupHost.rootItem || typeof groupHost.rootItem.setting !== "function" || groupHost.rootItem.setting("glassEnabled", true) === true
                        activeFill: "#14ffffff"
                        activeBorder: "#26ffffff"
                        onClicked: if (groupHost.rootItem && typeof groupHost.rootItem.setSetting === "function") groupHost.rootItem.setSetting("glassEnabled", !activeState)
                    }
                    DisplayTogglePill {
                        id: outlineBtn
                        width: parent.colW; height: 28
                        statusDotMode: true
                        labelText: I18n.t(groupHost.rootItem, "cc.display.outline")
                        activeState: !groupHost.rootItem || typeof groupHost.rootItem.setting !== "function" || groupHost.rootItem.setting("outlineEnabled", true) === true
                        activeFill: "#14ffffff"
                        activeBorder: "#26ffffff"
                        onClicked: if (groupHost.rootItem && typeof groupHost.rootItem.setSetting === "function") groupHost.rootItem.setSetting("outlineEnabled", !activeState)
                    }
                }
                DisplayTogglePill {
                    objectName: "ccCustomizeButton"
                    width: parent.width; height: 30
                    iconName: "pencil"
                    labelText: I18n.t(groupHost.rootItem, "cc.customize")
                    activeState: false
                    onClicked: {
                        if (groupHost.rootItem && typeof groupHost.rootItem.toggleControlCenterCustomize === "function") {
                            groupHost.rootItem.toggleControlCenterCustomize();
                        } else if (groupHost.homeView && typeof groupHost.homeView.toggleCustomizeMode === "function") {
                            groupHost.homeView.toggleCustomizeMode();
                        }
                    }
                }
            }
        }
    }

    // ── Group 3: Media & Outputs ──
    Column {
        id: mediaPane
        objectName: "ccGroupMediaPane"
        visible: groupHost.activeGroup === "media"
        anchors.left: parent.left; anchors.right: parent.right
        anchors.top: headerRow.bottom; anchors.topMargin: 12
        spacing: 10

        readonly property double effLength: (groupHost.rootItem && groupHost.rootItem.mediaLengthUs > 0)
            ? Number(groupHost.rootItem.mediaLengthUs)
            : ((groupHost.rootItem && groupHost.rootItem.currentPlayer) ? Number(groupHost.rootItem.currentPlayer.length || 0) : 0)
        readonly property double effPos: (groupHost.rootItem && groupHost.rootItem.mediaPositionUs >= 0)
            ? Number(groupHost.rootItem.mediaPositionUs)
            : ((groupHost.rootItem && groupHost.rootItem.currentPlayer) ? Number(groupHost.rootItem.currentPlayer.position || 0) : 0)

        Rectangle {
            width: parent.width
            height: 112
            radius: Style.radiusCard
            color: Style.fill
            border.width: 0.75; border.color: "#18ffffff"

            Item {
                id: ccArtBox
                anchors.left: parent.left; anchors.leftMargin: 12; anchors.verticalCenter: parent.verticalCenter
                width: 66; height: 66
                Rectangle { anchors.fill: parent; radius: Style.radiusArt; color: Style.solidHigh }
                Rectangle { id: ccArtMask; anchors.fill: parent; radius: Style.radiusArt; color: "black"; layer.enabled: ccArtImg.status === Image.Ready && ccArtImg.visible; visible: false }
                Image {
                    id: ccArtImg
                    anchors.fill: parent
                    source: groupHost.rootItem && groupHost.rootItem.effectiveArtUrl ? groupHost.rootItem.effectiveArtUrl : ""
                    sourceSize: Qt.size(160, 160)
                    fillMode: Image.PreserveAspectCrop; asynchronous: true; visible: status === Image.Ready
                    layer.enabled: status === Image.Ready && visible
                    layer.effect: MultiEffect { maskEnabled: true; maskSource: ccArtMask; maskThresholdMin: 0.5; maskSpreadAtMin: 1.0 }
                }
                IslandIcon { anchors.centerIn: parent; width: 24; height: 24; iconName: "music"; visible: !groupHost.rootItem || !groupHost.rootItem.effectiveArtUrl; tint: Style.gold }
                // Noctalia-inspired live audio wave pill on album art while playing
                Rectangle {
                    visible: !!(groupHost.rootItem && groupHost.rootItem.isPlaying === true)
                    anchors.right: parent.right; anchors.bottom: parent.bottom; anchors.margins: 4
                    width: 20; height: 14; radius: 7
                    color: "#b80b0b0e"
                    border.width: 0.75; border.color: "#36ffffff"
                    Row {
                        id: ccMediaWave
                        objectName: "ccMediaWave"
                        anchors.centerIn: parent; spacing: 2
                        Repeater {
                            model: [4, 8, 5]
                            delegate: Rectangle {
                                id: eqBar
                                required property int modelData
                                required property int index
                                anchors.bottom: parent ? parent.bottom : undefined
                                width: 2; height: modelData; radius: 1
                                color: "#30d158"
                                SequentialAnimation on height {
                                    running: mediaPane.visible && !!(groupHost.rootItem && groupHost.rootItem.isPlaying === true) && !(groupHost.rootItem && groupHost.rootItem.reduceMotion === true)
                                    loops: Animation.Infinite
                                    NumberAnimation { from: 3; to: eqBar.index === 1 ? 9 : 7; duration: 340 + eqBar.index * 95; easing.type: Easing.InOutSine }
                                    NumberAnimation { from: eqBar.index === 1 ? 9 : 7; to: 3; duration: 320 + eqBar.index * 80; easing.type: Easing.InOutSine }
                                }
                            }
                        }
                    }
                }
                MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: if (groupHost.rootItem) groupHost.rootItem.activeTab = 0 }
            }

            Column {
                anchors.left: ccArtBox.right; anchors.leftMargin: 12
                anchors.right: mediaBtnsRow.left; anchors.rightMargin: 10
                anchors.verticalCenter: parent.verticalCenter
                spacing: 4
                Text {
                    width: parent.width; elide: Text.ElideRight; textFormat: Text.PlainText
                    text: (groupHost.rootItem && groupHost.rootItem.currentPlayer) ? String(groupHost.rootItem.currentPlayer.track || groupHost.rootItem.currentPlayer.identity || I18n.t(groupHost.rootItem, "media.idle")) : I18n.t(groupHost.rootItem, "media.idle")
                    color: Style.textPrimary; font.family: Style.fontDisplay
                    font.pixelSize: Style.px(14, groupHost.fScale); font.weight: Font.DemiBold
                }
                Text {
                    width: parent.width; elide: Text.ElideRight; textFormat: Text.PlainText
                    text: (groupHost.rootItem && groupHost.rootItem.currentPlayer && groupHost.rootItem.currentPlayer.artist) ? String(groupHost.rootItem.currentPlayer.artist) : I18n.t(groupHost.rootItem, "nav.media")
                    color: Style.textSecondary; font.family: Style.fontText
                    font.pixelSize: Style.px(Style.sizeMicro, groupHost.fScale)
                }
                NotchLevelSlider {
                    width: parent.width
                    from: 0; to: Math.max(1, mediaPane.effLength > 0 ? mediaPane.effLength : 1)
                    value: Math.min(to, Math.max(0, mediaPane.effPos))
                    scrollable: false; thickness: 5
                    enabled: !!(groupHost.rootItem && groupHost.rootItem.currentPlayer && groupHost.rootItem.currentPlayer.canSeek && mediaPane.effLength > 0)
                    onMoved: if (groupHost.rootItem && groupHost.rootItem.currentPlayer && groupHost.rootItem.currentPlayer.canSeek) {
                        const target = Math.round(value);
                        groupHost.rootItem.currentPlayer.position = target;
                        if (groupHost.rootItem.seekMediaPosition) groupHost.rootItem.seekMediaPosition(target);
                    }
                }
            }

            Row {
                id: mediaBtnsRow
                anchors.right: parent.right; anchors.rightMargin: 12; anchors.verticalCenter: parent.verticalCenter
                spacing: 6
                IslandButton {
                    implicitWidth: 32; implicitHeight: 32; iconSize: 16
                    text: I18n.t(groupHost.rootItem, "media.prev"); iconName: "previous"
                    enabled: !!(groupHost.rootItem && groupHost.rootItem.currentPlayer && groupHost.rootItem.currentPlayer.canGoPrevious)
                    onClicked: if (groupHost.rootItem && groupHost.rootItem.currentPlayer) groupHost.rootItem.currentPlayer.Previous()
                    reducedMotion: groupHost.rootItem ? groupHost.rootItem.reduceMotion === true : false
                }
                IslandButton {
                    implicitWidth: 34; implicitHeight: 34; iconSize: 17; prominent: true
                    text: (groupHost.rootItem && groupHost.rootItem.isPlaying) ? I18n.t(groupHost.rootItem, "media.pause") : I18n.t(groupHost.rootItem, "media.play")
                    iconName: (groupHost.rootItem && groupHost.rootItem.isPlaying) ? "pause" : "play"
                    enabled: !!(groupHost.rootItem && groupHost.rootItem.currentPlayer)
                    onClicked: if (groupHost.rootItem && groupHost.rootItem.currentPlayer) groupHost.rootItem.currentPlayer.PlayPause()
                    reducedMotion: groupHost.rootItem ? groupHost.rootItem.reduceMotion === true : false
                }
                IslandButton {
                    implicitWidth: 32; implicitHeight: 32; iconSize: 16
                    text: I18n.t(groupHost.rootItem, "media.next"); iconName: "next"
                    enabled: !!(groupHost.rootItem && groupHost.rootItem.currentPlayer && groupHost.rootItem.currentPlayer.canGoNext)
                    onClicked: if (groupHost.rootItem && groupHost.rootItem.currentPlayer) groupHost.rootItem.currentPlayer.Next()
                    reducedMotion: groupHost.rootItem ? groupHost.rootItem.reduceMotion === true : false
                }
            }
        }

        Rectangle {
            width: parent.width
            height: sinkListCol.implicitHeight + 20
            radius: Style.radiusCard
            color: Style.fill
            border.width: 0.75; border.color: "#18ffffff"
            Column {
                id: sinkListCol
                anchors.left: parent.left; anchors.right: parent.right; anchors.top: parent.top; anchors.margins: 10
                spacing: 6
                Item {
                    width: parent.width; height: 20
                    Text {
                        anchors.left: parent.left; anchors.verticalCenter: parent.verticalCenter
                        text: I18n.t(groupHost.rootItem, "sound.output")
                        textFormat: Text.PlainText; color: Style.textSecondary
                        font.family: Style.fontText; font.pixelSize: Style.px(Style.sizeMicro, groupHost.fScale); font.weight: Font.DemiBold
                    }
                    Row {
                        anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter
                        spacing: 6
                        QQC2.AbstractButton {
                            visible: !!(groupHost.rootItem && groupHost.rootItem.currentPlayer)
                            height: 19; width: lyrPillTxt.implicitWidth + 12; padding: 0; hoverEnabled: true
                            onClicked: if (groupHost.rootItem) { groupHost.rootItem.mediaDetailMode = "lyrics"; groupHost.rootItem.activeTab = 7; }
                            background: Rectangle { radius: 9.5; color: parent.hovered ? Style.fillHover : "#12ffffff"; border.width: 0.75; border.color: "#1effffff" }
                            contentItem: Item { Text { id: lyrPillTxt; anchors.centerIn: parent; text: I18n.t(groupHost.rootItem, "cc.media.lyrics"); textFormat: Text.PlainText; color: Style.textPrimary; font.family: Style.fontText; font.pixelSize: 10; font.weight: Font.Medium } }
                        }
                        QQC2.AbstractButton {
                            visible: !!(groupHost.rootItem && groupHost.rootItem.currentPlayer)
                            height: 19; width: quePillTxt.implicitWidth + 12; padding: 0; hoverEnabled: true
                            onClicked: if (groupHost.rootItem) { groupHost.rootItem.mediaDetailMode = "queue"; groupHost.rootItem.activeTab = 7; }
                            background: Rectangle { radius: 9.5; color: parent.hovered ? Style.fillHover : "#12ffffff"; border.width: 0.75; border.color: "#1effffff" }
                            contentItem: Item { Text { id: quePillTxt; anchors.centerIn: parent; text: I18n.t(groupHost.rootItem, "cc.media.queue"); textFormat: Text.PlainText; color: Style.textPrimary; font.family: Style.fontText; font.pixelSize: 10; font.weight: Font.Medium } }
                        }
                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            text: I18n.t(groupHost.rootItem, "nav.sound") + " ›"
                            textFormat: Text.PlainText; color: Style.gold
                            font.family: Style.fontText; font.pixelSize: 10; font.weight: Font.Medium
                            MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: if (groupHost.rootItem) groupHost.rootItem.activeTab = 2 }
                        }
                    }
                }
                Text {
                    visible: !groupHost.rootItem || !groupHost.rootItem.audio || !groupHost.rootItem.audio.sinks || groupHost.rootItem.audio.sinks.count === 0
                    width: parent.width; elide: Text.ElideRight; textFormat: Text.PlainText
                    text: (groupHost.rootItem && groupHost.rootItem.audio && groupHost.rootItem.audio.description) ? String(groupHost.rootItem.audio.description) : I18n.t(groupHost.rootItem, "sound.output")
                    color: Style.textPrimary; font.family: Style.fontText; font.pixelSize: Style.px(Style.sizeCaption, groupHost.fScale)
                }
                Repeater {
                    model: groupHost.rootItem && groupHost.rootItem.audio ? groupHost.rootItem.audio.sinks : []
                    delegate: QQC2.AbstractButton {
                        id: sinkBtn
                        required property var model
                        width: sinkListCol.width; height: 34; padding: 0; hoverEnabled: true
                        readonly property bool isDefault: !!model.Default
                        onClicked: {
                            if (groupHost.rootItem && groupHost.rootItem.audio && typeof groupHost.rootItem.audio.setDefaultSink === "function") {
                                groupHost.rootItem.audio.setDefaultSink(model.PulseObject);
                            } else if (model.PulseObject) {
                                model.PulseObject.default = true;
                            }
                        }
                        background: Rectangle {
                            radius: 10
                            color: sinkBtn.isDefault ? Style.goldFill : sinkBtn.hovered ? Style.fillHover : "#10ffffff"
                        }
                        contentItem: Item {
                            IslandIcon { id: sinkVolIco; anchors.left: parent.left; anchors.leftMargin: 10; anchors.verticalCenter: parent.verticalCenter; width: 14; height: 14; iconName: "volume"; tint: sinkBtn.isDefault ? Style.gold : Style.ink }
                            IslandIcon { id: sinkChkIco; visible: sinkBtn.isDefault; anchors.right: parent.right; anchors.rightMargin: 10; anchors.verticalCenter: parent.verticalCenter; width: 12; height: 12; iconName: "check"; tint: Style.gold }
                            Text {
                                anchors.left: sinkVolIco.right; anchors.leftMargin: 8
                                anchors.right: sinkChkIco.visible ? sinkChkIco.left : parent.right; anchors.rightMargin: sinkChkIco.visible ? 8 : 10
                                anchors.verticalCenter: parent.verticalCenter
                                elide: Text.ElideRight; textFormat: Text.PlainText
                                text: String(sinkBtn.model.Description || sinkBtn.model.Name || "")
                                color: sinkBtn.isDefault ? Style.gold : Style.textPrimary
                                font.family: Style.fontText; font.pixelSize: Style.px(Style.sizeMicro, groupHost.fScale)
                            }
                        }
                    }
                }
            }
        }
    }
}
