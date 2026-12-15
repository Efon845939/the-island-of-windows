// SPDX-License-Identifier: GPL-3.0-or-later
// Pop-up menu that grows out of a home header tile, over the page, without leaving it.
import QtQuick
import QtQuick.Layouts
import QtQuick.Controls as QQC2
import "IslandStyle.js" as Style
import "LowPowerSteps.js" as LowPower
import "I18n.js" as I18n

Item {
    id: menu
    objectName: "homeQuickMenu"
    required property var rootItem
    // "" when closed, otherwise the name of the shown menu.
    property string shown: ""
    property real availableHeight: 240
    // Tools are owned by HomeView so the last reply is on screen at once while the fresh one arrives.
    property var netTools: null
    property var btTools: null
    property var speedMap: ({})
    property bool speedTesting: false
    property string speedError: ""
    signal runSpeedtest()
    function formatSpeed(sp) {
        if (!sp || sp.downloadMbps === undefined) return "";
        const dl = Number(sp.downloadMbps).toFixed(1);
        const ul = sp.uploadMbps !== undefined ? Number(sp.uploadMbps).toFixed(1) : "";
        const ping = sp.pingMs ? (" · " + sp.pingMs + " ms") : "";
        return "↓" + dl + (ul !== "" ? (" ↑" + ul) : "") + " Mbps" + ping;
    }
    property string btPendingAddress: ""
    property bool btDisconnecting: false
    Connections {
        target: menu.btTools
        function onChanged() { if (menu.btTools && !menu.btTools.busy) menu.btPendingAddress = ""; }
    }

    property var powerTools: null
    // sysfs power state (charger, charge limit, platform profile, fans), polled by HomeView.
    property var stateTools: null
    // Plasma's power controls (see PowerControls.qml); null falls back to the helper.
    property var power: null
    // Power profile as HomeView sees it (Plasma's control or the helper). A move of the slider asks HomeView,
    // which switches through Plasma and falls back to powerprofilesctl.
    property var profiles: []
    property string activeProfile: ""
    property string profileTarget: ""
    property string profileError: ""
    property bool lowPowerActive: false
    property bool lowPowerBundleEnabled: true
    property string lowPowerStepsJson: "{}"
    property int lowPowerScreenPercent: 30
    property bool lowPowerBusy: false
    property string lowPowerError: ""
    signal requestProfile(string profile)
    signal toggleLowPower(bool enable)
    signal stepChanged(string stepId, bool enable)
    signal resetAllSteps()
    signal setScreenCap(int pct)
    signal setBundleEnabled(bool enable)
    // Power profiles (power-profiles-daemon) and firmware platform profiles, low to high, one IslandIcon
    // symbol each: leaf = power saver / quiet, balanced = scale, performance = gauge. Breeze has no
    // power-profile-*-symbolic icons (only Adwaita/Papirus do), so the island draws its own, tinted
    // black and white like the rest. HomeView's fan chip reads the same maps from here.
    readonly property string fanMode: String(menu.rootItem.setting("fanMode", "auto") || "auto")
    readonly property var fanNames: ({ "auto": "Auto", "quiet": "Quiet", "balanced": "Balanced", "performance": "Performance" })
    readonly property var profileNames: ({ "power-saver": "Power Saver", "balanced": "Balanced", "performance": "Performance" })
    readonly property var platformNames: ({ "low-power": "Low Power", "cool": "Cool", "quiet": "Quiet", "balanced": "Balanced",
                                            "balanced-performance": "Balanced+", "performance": "Performance", "custom": "Custom" })
    function profileIcon(name) {
        if (name === "power-saver" || name === "quiet" || name === "low-power" || name === "cool") return "leaf";
        if (name === "balanced" || name === "balanced-performance") return "balanced";
        if (name === "performance") return "performance";
        return "";
    }
    property var radios: ({})
    property bool interacting: false
    property bool hovered: hover.hovered || interacting
    signal setRadio(string target, bool enable)
    signal closeRequested()
    readonly property int textScale: rootItem.setting("fontScale",115)
    readonly property bool reducedMotion: rootItem.reduceMotion
    // Keeps showing the last menu while it fades out.
    property string content: ""
    // Active and known/saved networks and paired devices appear right away; "Daha fazla" adds unfamiliar networks.
    property bool showAll: false
    onShownChanged: { if (shown && shown !== content) showAll = false; if (shown) content = shown; else showAll = false; }
    readonly property real desiredHeight: column.implicitHeight + 36 + (wifiMore.visible ? wifiMore.height + 8 : 0)
    width: menu.content === "wifi" ? 336 : menu.content === "brightness" ? 376 : 304
    height: Math.min(availableHeight, desiredHeight)
    transformOrigin: Item.TopRight
    visible: opacity > 0
    enabled: shown !== ""
    opacity: shown ? 1 : 0
    scale: shown ? 1 : 0.92
    Behavior on opacity { enabled: !menu.reducedMotion; NumberAnimation { duration: 170; easing.type: Easing.OutCubic } }
    Behavior on scale { enabled: !menu.reducedMotion; NumberAnimation { duration: 210; easing.type: Easing.OutCubic } }
    Behavior on height { enabled: !menu.reducedMotion; NumberAnimation { duration: 170; easing.type: Easing.OutCubic } }
    HoverHandler { id: hover }
    // Swallow clicks and the wheel so nothing reaches the sliders underneath.
    TapHandler {}
    Rectangle { anchors.fill: parent; radius: 18; color: Style.popover }
    Flickable {
        id: scroller
        objectName: "quickMenuScroller"
        anchors.left: parent.left; anchors.right: parent.right; anchors.top: parent.top
        anchors.bottom: wifiMore.visible ? wifiMore.top : parent.bottom
        anchors.margins: 12
        clip: true
        contentWidth: width
        contentHeight: column.implicitHeight + 12
        boundsBehavior: Flickable.StopAtBounds
        flickableDirection: Flickable.VerticalFlick
        interactive: !menu.interacting
        QQC2.ScrollBar.vertical: QQC2.ScrollBar { policy: QQC2.ScrollBar.AlwaysOff }
        ColumnLayout {
            id: column
            width: scroller.width
            spacing: 8
            Loader { Layout.fillWidth: true; active: menu.content === "wifi"; visible: active; sourceComponent: wifiMenu }
            Loader { Layout.fillWidth: true; active: menu.content === "bluetooth"; visible: active; sourceComponent: bluetoothMenu }
            Loader { Layout.fillWidth: true; active: menu.content === "power"; visible: active; sourceComponent: powerMenu }
            Loader { Layout.fillWidth: true; active: menu.content === "brightness"; visible: active; sourceComponent: brightnessMenu }
        }
    }
    // Keep expansion reachable even when the network list exceeds the popup's height.
    MoreButton {
        id: wifiMore
        objectName: "wifiMoreButton"
        anchors.left: parent.left; anchors.right: parent.right; anchors.bottom: parent.bottom
        anchors.margins: 12
        height: implicitHeight
        visible: menu.content === "wifi" && menu.radios.wifi === true
            && !!menu.netTools && (menu.netTools.data.networks || []).some(n => !n.active && !n.saved)
        onClicked: scroller.contentY = 0
    }
    component Heading: RowLayout {
        id: heading
        property string title: ""
        default property alias trailing: slot.data
        Layout.fillWidth: true
        spacing: 8
        Text { Layout.fillWidth: true; Layout.alignment: Qt.AlignVCenter; text: heading.title; textFormat: Text.PlainText; elide: Text.ElideRight; color: Style.textPrimary; font.family: Style.fontText; font.pixelSize: Style.px(Style.sizeTitle, menu.textScale); font.weight: Font.DemiBold }
        Item { id: slot; Layout.alignment: Qt.AlignVCenter; implicitWidth: childrenRect.width; implicitHeight: childrenRect.height }
    }
    component Note: Text {
        Layout.fillWidth: true
        textFormat: Text.PlainText; wrapMode: Text.WordWrap
        color: Style.textSecondary; font.family: Style.fontText; font.pixelSize: Style.px(Style.sizeCaption, menu.textScale)
    }
    component MoreButton: QQC2.AbstractButton {
        id: more
        Layout.fillWidth: true
        implicitHeight: 30
        hoverEnabled: true
        text: menu.showAll ? "Daha az" : "Daha fazla"
        Accessible.name: text
        onClicked: menu.showAll = !menu.showAll
        background: Rectangle { radius: Style.radiusField; color: more.down ? Style.fillPress : more.hovered ? Style.fillHover : "transparent"; border.width: more.visualFocus ? Style.focusWidth : 0; border.color: Style.gold }
        contentItem: Text { text: more.text; horizontalAlignment: Text.AlignHCenter; verticalAlignment: Text.AlignVCenter; color: Style.textSecondary; font.family: Style.fontText; font.pixelSize: Style.px(Style.sizeCaption, menu.textScale); font.weight: Font.Medium }
    }
    component Row_: QQC2.AbstractButton {
        id: row
        property string iconName: ""
        property string title: ""
        property string note: ""
        property string trail: ""
        property bool lit: false
        Layout.fillWidth: true
        implicitHeight: 40
        hoverEnabled: true
        Accessible.name: title + (note ? " · " + note : "")
        background: Rectangle {
            radius: Style.radiusField
            color: row.lit ? Style.goldFill : row.down ? Style.fillPress : row.hovered ? Style.fillHover : "transparent"
            border.width: row.visualFocus ? Style.focusWidth : 0
            border.color: Style.gold
        }
        contentItem: RowLayout {
            spacing: 10
            Item { implicitWidth: 2 }
            IslandIcon { Layout.preferredWidth: 16; Layout.preferredHeight: 16; iconName: row.iconName; tint: row.lit ? Style.gold : Style.textSecondary }
            ColumnLayout {
                Layout.fillWidth: true; spacing: 0
                Text { Layout.fillWidth: true; text: row.title; textFormat: Text.PlainText; elide: Text.ElideRight; color: row.lit ? Style.gold : Style.textPrimary; font.family: Style.fontText; font.pixelSize: Style.px(Style.sizeLabel, menu.textScale); font.weight: Font.Medium }
                Text { visible: row.note.length > 0; Layout.fillWidth: true; text: row.note; textFormat: Text.PlainText; elide: Text.ElideRight; color: Style.textSecondary; font.family: Style.fontText; font.pixelSize: Style.px(Style.sizeMicro, menu.textScale) }
            }
            Text { visible: row.trail.length > 0; text: row.trail; textFormat: Text.PlainText; color: Style.textSecondary; font.family: Style.fontNumbers; font.pixelSize: Style.px(Style.sizeCaption, menu.textScale); font.features: ({ "tnum": 1 }) }
            Item { implicitWidth: 2 }
        }
    }
    component BrightChannelRow: RowLayout {
        id: bcr
        property string iconName: "sun"
        property string label: ""
        property int fromVal: 1
        property int toVal: 100
        property real wheelStep: 0
        property int currentValue: 50
        property bool customLit: false
        property bool channelEnabled: true
        signal valueMoved(int nextVal)
        Layout.fillWidth: true
        spacing: 8
        IslandIcon {
            Layout.preferredWidth: 14; Layout.preferredHeight: 14
            iconName: bcr.iconName
            tint: bcr.customLit ? Style.gold : Style.textSecondary
            opacity: bcr.channelEnabled ? 1 : Style.disabledOpacity
        }
        NotchLevelSlider {
            id: chSlider
            objectName: "brightChannelSlider"
            thickness: 4
            Layout.fillWidth: true
            from: bcr.fromVal; to: bcr.toVal
            scrollable: false
            wheelStep: bcr.wheelStep
            enabled: bcr.channelEnabled
            fillColor: bcr.customLit ? Style.gold : Style.trackFill
            Accessible.name: bcr.label
            function syncValue() { if (!pressed) value = bcr.currentValue; }
            Component.onCompleted: syncValue()
            Component.onDestruction: if (typeof menu !== "undefined" && menu) menu.interacting = false
            onPressedChanged: { menu.interacting = pressed; if (!pressed) syncValue(); }
            onMoved: bcr.valueMoved(Math.round(value))
            Connections {
                target: bcr
                function onCurrentValueChanged() { chSlider.syncValue(); }
            }
        }
        Text {
            Layout.preferredWidth: 34; horizontalAlignment: Text.AlignRight
            text: Math.round(bcr.currentValue) + "%"
            textFormat: Text.PlainText
            color: bcr.customLit ? Style.gold : Style.textSecondary
            font.family: Style.fontNumbers
            font.pixelSize: Style.px(Style.sizeCaption, menu.textScale)
            font.features: ({ "tnum": 1 })
        }
    }
    Component {
        id: wifiMenu
        ColumnLayout {
            readonly property var reply: menu.netTools ? menu.netTools.data : ({})
            readonly property var wired: reply.wired || ({})
            readonly property bool enabledNow: menu.radios.wifi === true
            readonly property var wiredSp: (wired.name && menu.speedMap && menu.speedMap["wired:" + wired.name]) || (menu.speedMap && menu.speedMap["__wired__"]) || wired.speed || null
            spacing: 6
            Heading {
                title: "Wi-Fi"
                RowLayout {
                    spacing: 8
                    QQC2.AbstractButton {
                        id: speedBtn
                        objectName: "wifiSpeedtestButton"
                        Layout.alignment: Qt.AlignVCenter
                        visible: enabledNow || wired.connected === true
                        enabled: !menu.speedTesting && (wired.connected === true || (reply.networks || []).some(n => n.active))
                        implicitHeight: Math.max(24, Math.ceil(speedBtnLbl.implicitHeight / 2) * 2 + 8)
                        implicitWidth: Math.ceil(speedBtnLbl.implicitWidth / 2) * 2 + 18
                        padding: 0
                        hoverEnabled: true
                        Accessible.name: "İnternet hızını ölç"
                        onClicked: menu.runSpeedtest()
                        background: Rectangle {
                            radius: height / 2
                            color: speedBtn.down ? Style.fillPress : speedBtn.hovered ? Style.fillHover : Style.fill
                            border.width: speedBtn.visualFocus ? Style.focusWidth : 0
                            border.color: Style.gold
                            opacity: speedBtn.enabled ? 1 : 0.55
                        }
                        contentItem: Item {
                            implicitWidth: speedBtnLbl.implicitWidth
                            implicitHeight: speedBtnLbl.implicitHeight
                            Text {
                                id: speedBtnLbl
                                objectName: "wifiSpeedtestLabel"
                                anchors.centerIn: parent
                                anchors.alignWhenCentered: false
                                text: menu.speedTesting ? "Ölçülüyor…" : "Hız testi"
                                textFormat: Text.PlainText
                                color: menu.speedTesting ? Style.gold : Style.textSecondary
                                font.family: Style.fontText
                                font.pixelSize: Style.px(Style.sizeMicro, menu.textScale)
                                font.weight: Font.Medium
                            }
                        }
                    }
                    FlatSwitch {
                        objectName: "wifiSwitch"
                        Layout.alignment: Qt.AlignVCenter
                        on: enabledNow; reducedMotion: menu.reducedMotion
                        enabled: typeof menu.radios.wifi === "boolean"
                        Accessible.name: "Wi-Fi"
                        onClicked: menu.setRadio("wifi", !on)
                    }
                }
            }
            Row_ {
                visible: wired.connected === true; enabled: false; iconName: "ethernet"; title: wired.name || "Ethernet"; lit: true
                note: menu.formatSpeed(wiredSp) ? ("Wired · " + menu.formatSpeed(wiredSp)) : (menu.speedTesting && !(reply.networks || []).some(n => n.active) ? "Wired · Speed test…" : "Wired connection")
            }
            Note { visible: !enabledNow; text: "Wi-Fi off." }
            Note { visible: enabledNow && !!menu.netTools && !(reply.networks && reply.networks.length); text: menu.netTools && menu.netTools.busy ? "Scanning networks…" : "No networks found." }
            Note { visible: !!menu.netTools && !!menu.netTools.error; text: menu.netTools ? menu.netTools.error : ""; color: Style.danger }
            Note { visible: !!menu.speedError && enabledNow; text: menu.speedError; color: Style.danger }
            Note { visible: enabledNow && !!reply.networks && reply.networks.length > 0 && !reply.networks.some(n => n.active || n.saved) && !menu.showAll; text: "No active or saved Wi-Fi networks." }
            Repeater {
                model: enabledNow ? (reply.networks || []).filter(n => menu.showAll || n.active || n.saved) : []
                delegate: Row_ {
                    objectName: "wifiNetworkRow"
                    required property var modelData
                    readonly property var sp: (menu.speedMap && menu.speedMap[modelData.ssid]) || modelData.speed || null
                    readonly property string spText: menu.formatSpeed(sp)
                    readonly property string statusText: modelData.active ? "Connected" : modelData.saved ? "Saved" : modelData.secure ? "Password required" : "Open network"
                    iconName: "wifi"
                    title: modelData.ssid
                    note: spText ? (statusText + " · " + spText) : (modelData.active && menu.speedTesting ? "Connected · Testing speed…" : statusText)
                    trail: modelData.signal + "%"
                    lit: modelData.active
                    enabled: !menu.netTools.busy
                    onClicked: if (!modelData.active) menu.netTools.act("netmenu", "connect", modelData.ssid)
                }
            }

        }
    }
    Component {
        id: bluetoothMenu
        ColumnLayout {
            readonly property var reply: menu.btTools ? menu.btTools.data : ({})
            readonly property bool enabledNow: menu.radios.bluetooth === true
            spacing: 6
            Heading {
                title: "Bluetooth"
                FlatSwitch {
                    on: enabledNow; reducedMotion: menu.reducedMotion
                    enabled: typeof menu.radios.bluetooth === "boolean"
                    Accessible.name: "Bluetooth"
                    onClicked: menu.setRadio("bluetooth", !on)
                }
            }
            Note { visible: !enabledNow; text: "Bluetooth off." }
            Note { visible: enabledNow && !!menu.btTools && !(reply.devices && reply.devices.length); text: menu.btTools && menu.btTools.busy ? "Scanning devices…" : "No paired devices." }
            Note { visible: !!menu.btTools && !!menu.btTools.error; text: menu.btTools ? menu.btTools.error : ""; color: Style.danger }
            Repeater {
                model: enabledNow ? (reply.devices || []) : []
                delegate: Row_ {
                    objectName: "btDeviceRow"
                    required property var modelData
                    iconName: "bluetooth"
                    title: modelData.name
                    note: menu.btPendingAddress === modelData.address ? (menu.btDisconnecting ? "Disconnecting…" : "Connecting…") : modelData.connected ? "Connected · click to disconnect" : "Paired · click to connect"
                    lit: modelData.connected
                    enabled: !menu.btTools.busy
                    onClicked: {
                        menu.btPendingAddress = modelData.address;
                        menu.btDisconnecting = modelData.connected === true;
                        menu.btTools.act("btmenu", "device", JSON.stringify({ address: modelData.address, action: modelData.connected ? "disconnect" : "connect" }));
                    }
                }
            }
        }
    }
    Component {
        id: powerMenu
        ColumnLayout {
            id: powerPage
            readonly property var reply: menu.powerTools ? menu.powerTools.data : ({})
            // Fresh sysfs state from the poll; the menu read carries the same keys as a fallback.
            readonly property var live: menu.stateTools && menu.stateTools.data && menu.stateTools.data.state ? menu.stateTools.data : reply
            readonly property var charger: live.state || ({})
            readonly property var fans: live.fans || []
            readonly property string platformProfile: String(live.platformProfile || "")
            readonly property var profiles: menu.profiles || []
            // Always reflect the confirmed active profile rather than assuming a pending change succeeded.
            readonly property string activeProfile: menu.activeProfile
            readonly property bool blocked: menu.power ? menu.power.inhibition.isManuallyInhibited : reply.blocked === true
            readonly property var statusNames: ({ "Charging": "Şarj oluyor", "Discharging": "Pille çalışıyor", "Full": "Dolu", "Not charging": "Şarj olmuyor" })
            property bool showLowPowerSteps: false
            readonly property var stepMap: LowPower.parseSteps(menu.lowPowerStepsJson)
            readonly property int enabledStepCount: LowPower.enabledCount(menu.lowPowerStepsJson)
            Connections {
                target: menu
                function onShownChanged() { if (menu.shown !== "power") powerPage.showLowPowerSteps = false; }
            }
            // Laptop battery line: what the charger is doing. "Takılı · %80 sınırında" when held at the limit.
            function chargeText(row) {
                const state = powerPage.charger;
                if (!row.laptop || !state.charge) return powerPage.statusNames[row.status] || row.status;
                if (state.charge === "charging") return "Şarj oluyor";
                if (state.charge === "plugged") {
                    if (state.threshold && row.level >= state.threshold) return "Takılı · %" + state.threshold + " sınırında";
                    return row.status === "Full" ? "Takılı · dolu" : "Takılı · şarj olmuyor";
                }
                return "Pille çalışıyor";
            }
            function chargeIcon(row) {
                const charge = row.laptop ? powerPage.charger.charge : "";
                return charge === "charging" || (!charge && row.status === "Charging") ? "battery-charging" : charge === "plugged" ? "battery-plug" : "battery";
            }
            function rpmText(rpm) { return rpm > 0 ? Number(rpm).toLocaleString(Qt.locale("tr_TR"), "f", 0) + " RPM" : "Durdu"; }
            function duration(minutes) {
                const hours = Math.floor(minutes / 60);
                return hours + ":" + String(minutes % 60).padStart(2, "0");
            }
            spacing: 10
            ColumnLayout {
                visible: powerPage.profiles.length > 1
                Layout.fillWidth: true
                spacing: 2
                RowLayout {
                    Layout.fillWidth: true
                    Text { Layout.fillWidth: true; text: "Güç profili"; color: Style.textPrimary; font.family: Style.fontText; font.pixelSize: Style.px(Style.sizeLabel, menu.textScale); font.weight: Font.DemiBold }
                    Text {
                        text: profileSlider.pressed
                            ? (menu.profileNames[powerPage.profiles[profileSlider.value]] || "")
                            : menu.profileTarget
                                ? ((menu.profileNames[powerPage.activeProfile] || "") + " → " + (menu.profileNames[menu.profileTarget] || ""))
                                : (menu.profileNames[powerPage.activeProfile] || "")
                        color: Style.textSecondary
                        font.family: Style.fontText
                        font.pixelSize: Style.px(Style.sizeCaption, menu.textScale)
                    }
                }
                NotchLevelSlider {
                    id: profileSlider
                    Layout.fillWidth: true
                    from: 0; to: Math.max(1, powerPage.profiles.length - 1); stepSize: 1
                    snapMode: QQC2.Slider.SnapAlways
                    scrollable: false
                    handleAlways: true
                    enabled: menu.profileTarget === ""
                    Accessible.name: "Güç profili"
                    readonly property int activeIndex: Math.max(0, powerPage.profiles.indexOf(powerPage.activeProfile))
                    function syncSlider() {
                        if (!pressed && menu.profileTarget === "")
                            value = activeIndex;
                    }
                    function submitStop() {
                        const target = powerPage.profiles[value];
                        if (!target || target === powerPage.activeProfile) {
                            syncSlider();
                            return;
                        }
                        menu.requestProfile(target);
                        if (!menu.profileTarget)
                            syncSlider();
                    }
                    Component.onCompleted: syncSlider()
                    Component.onDestruction: if (typeof menu !== "undefined" && menu) menu.interacting = false
                    onActiveIndexChanged: syncSlider()
                    onEnabledChanged: if (!enabled) menu.interacting = false
                    onVisibleChanged: if (!visible) menu.interacting = false
                    onPressedChanged: {
                        menu.interacting = pressed;
                        if (pressed) return;
                        submitStop();
                    }
                    onMoved: {
                        if (pressed) return;
                        submitStop();
                    }
                }
                Connections {
                    target: menu
                    function onProfileTargetChanged() {
                        if (menu.profileTarget === "")
                            profileSlider.syncSlider();
                    }
                }
                Text {
                    visible: menu.profileError !== ""
                    Layout.fillWidth: true
                    wrapMode: Text.WordWrap
                    text: menu.profileError
                    color: Style.danger
                    font.family: Style.fontText
                    font.pixelSize: Style.px(Style.sizeCaption, menu.textScale)
                }
                // One symbol under each stop (leaf, scale, gauge); the active one white, the others grey.
                Item {
                    Layout.fillWidth: true
                    implicitHeight: 15
                    Repeater {
                        model: powerPage.profiles
                        delegate: IslandIcon {
                            required property string modelData
                            required property int index
                            // Centred under the slider handle's stop (handle 16 px wide).
                            x: 8 + index / Math.max(1, powerPage.profiles.length - 1) * (parent.width - 16) - width / 2
                            width: 15; height: 15
                            iconName: menu.profileIcon(modelData) || "bolt"
                            readonly property bool current: modelData === powerPage.activeProfile
                            tint: current ? Style.textPrimary : Style.textSecondary
                            opacity: current ? 1 : 0.7
                        }
                    }
                }
            }
            Repeater {
                model: powerPage.reply.batteries || []
                delegate: ColumnLayout {
                    id: batteryRow
                    required property var modelData
                    Layout.fillWidth: true
                    spacing: 3
                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 8
                        IslandIcon { Layout.preferredWidth: 17; Layout.preferredHeight: 17; iconName: powerPage.chargeIcon(batteryRow.modelData); batteryLevel: batteryRow.modelData.level !== undefined ? Number(batteryRow.modelData.level) : -1; tint: Style.ink }
                        Text { Layout.fillWidth: true; text: batteryRow.modelData.name; textFormat: Text.PlainText; elide: Text.ElideRight; color: Style.textPrimary; font.family: Style.fontText; font.pixelSize: Style.px(Style.sizeLabel, menu.textScale); font.weight: Font.Medium }
                        // Bolt while charging, plug while the charger is in but not charging.
                        IslandIcon {
                            readonly property string charge: batteryRow.modelData.laptop ? String(powerPage.charger.charge || "") : ""
                            visible: charge === "charging" || charge === "plugged"
                            Layout.preferredWidth: 13; Layout.preferredHeight: 13
                            iconName: charge === "charging" ? "bolt" : "plug"
                            tint: charge === "charging" ? Style.textPrimary : Style.textSecondary
                        }
                        Text { text: powerPage.chargeText(batteryRow.modelData); textFormat: Text.PlainText; color: Style.textSecondary; font.family: Style.fontText; font.pixelSize: Style.px(Style.sizeCaption, menu.textScale) }
                        Text { text: batteryRow.modelData.level + "%"; color: Style.textPrimary; font.family: Style.fontNumbers; font.pixelSize: Style.px(Style.sizeLabel, menu.textScale); font.weight: Font.DemiBold; font.features: ({ "tnum": 1 }) }
                    }
                    Rectangle {
                        Layout.fillWidth: true; Layout.preferredHeight: 5
                        radius: 2.5; color: Style.fillHover
                        Rectangle {
                            height: parent.height; radius: 2.5
                            width: parent.width * Math.max(0, Math.min(100, batteryRow.modelData.level)) / 100
                            color: batteryRow.modelData.level <= 20 ? Style.danger : Style.trackFill
                        }
                    }
                    Text {
                        visible: text.length > 0
                        Layout.fillWidth: true
                        text: [batteryRow.modelData.minutes !== undefined ? (batteryRow.modelData.status === "Charging" ? "Dolmasına " : "Kalan ") + powerPage.duration(batteryRow.modelData.minutes) : "",
                               batteryRow.modelData.health !== undefined ? "Pil sağlığı %" + batteryRow.modelData.health : ""].filter(part => part).join(" · ")
                        textFormat: Text.PlainText
                        color: Style.textSecondary; font.family: Style.fontText; font.pixelSize: Style.px(Style.sizeMicro, menu.textScale)
                    }
                }
            }
            Rectangle {
                id: lowPowerSection
                objectName: "lowPowerSection"
                Layout.fillWidth: true
                radius: 12
                color: Style.fill
                implicitHeight: lpCol.implicitHeight + 16
                ColumnLayout {
                    id: lpCol
                    anchors.fill: parent
                    anchors.margins: 8
                    spacing: 7
                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 7
                        IslandIcon {
                            Layout.preferredWidth: 16; Layout.preferredHeight: 16
                            iconName: "leaf"
                            tint: menu.lowPowerActive ? Style.textPrimary : Style.textSecondary
                        }
                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: 0
                            Text {
                                Layout.fillWidth: true
                                text: "En düşük güç modu"
                                textFormat: Text.PlainText; elide: Text.ElideRight
                                color: Style.textPrimary; font.family: Style.fontText
                                font.pixelSize: Style.px(Style.sizeLabel, menu.textScale); font.weight: Font.DemiBold
                            }
                            Text {
                                Layout.fillWidth: true
                                text: menu.lowPowerActive
                                    ? ("Etkin · " + powerPage.enabledStepCount + "/9 adım (60 Hz · 35W · sessiz fan)")
                                    : (powerPage.enabledStepCount + "/9 adım hazır · pil düğmesi açar")
                                textFormat: Text.PlainText; elide: Text.ElideRight
                                color: menu.lowPowerActive ? Style.gold : Style.textSecondary
                                font.family: Style.fontText; font.pixelSize: Style.px(Style.sizeMicro, menu.textScale)
                            }
                        }
                        QQC2.AbstractButton {
                            id: lpExpandBtn
                            objectName: "lowPowerExpandBtn"
                            implicitHeight: 22; implicitWidth: lpExpLbl.implicitWidth + 12
                            padding: 0; hoverEnabled: true
                            Accessible.name: "9 adımlı düşük güç adımlarını düzenle"
                            onClicked: powerPage.showLowPowerSteps = !powerPage.showLowPowerSteps
                            background: Rectangle {
                                radius: Style.capsule(height)
                                color: lpExpandBtn.down ? Style.fillPress : lpExpandBtn.hovered ? Style.fillHover : Style.fill
                            }
                            contentItem: Item {
                                Text {
                                    id: lpExpLbl
                                    anchors.centerIn: parent
                                    text: powerPage.showLowPowerSteps ? "Gizle" : "9 adım"
                                    textFormat: Text.PlainText
                                    color: Style.textPrimary; font.family: Style.fontText; font.pixelSize: Style.px(Style.sizeMicro, menu.textScale)
                                }
                            }
                        }
                        FlatSwitch {
                            id: lpMasterSwitch
                            objectName: "lowPowerMasterSwitch"
                            on: menu.lowPowerActive
                            reducedMotion: menu.reducedMotion
                            enabled: !menu.lowPowerBusy
                            Accessible.name: "En düşük güç modu"
                            onClicked: menu.toggleLowPower(!on)
                        }
                    }
                    Note {
                        visible: menu.lowPowerError !== ""
                        text: menu.lowPowerError
                        color: Style.danger
                    }
                    ColumnLayout {
                        id: lpStepsBox
                        objectName: "lowPowerStepsList"
                        visible: powerPage.showLowPowerSteps
                        Layout.fillWidth: true
                        spacing: 5
                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 6
                            Text {
                                Layout.fillWidth: true
                                text: "Hedef ekran parlaklığı: %" + menu.lowPowerScreenPercent
                                textFormat: Text.PlainText; elide: Text.ElideRight
                                color: Style.textSecondary; font.family: Style.fontText; font.pixelSize: Style.px(Style.sizeMicro, menu.textScale)
                            }
                            QQC2.AbstractButton {
                                implicitWidth: 24; implicitHeight: 20; padding: 0; hoverEnabled: true
                                enabled: menu.lowPowerScreenPercent > 10
                                Accessible.name: "Hedef parlaklığı azalt"
                                onClicked: menu.setScreenCap(Math.max(10, menu.lowPowerScreenPercent - 5))
                                background: Rectangle { radius: 10; color: parent.down ? Style.fillPress : parent.hovered ? Style.fillHover : Style.fill }
                                contentItem: Item { Text { anchors.centerIn: parent; text: "−"; color: Style.textPrimary; font.pixelSize: 12; font.weight: Font.Bold } }
                            }
                            QQC2.AbstractButton {
                                implicitWidth: 24; implicitHeight: 20; padding: 0; hoverEnabled: true
                                enabled: menu.lowPowerScreenPercent < 80
                                Accessible.name: "Hedef parlaklığı artır"
                                onClicked: menu.setScreenCap(Math.min(80, menu.lowPowerScreenPercent + 5))
                                background: Rectangle { radius: 10; color: parent.down ? Style.fillPress : parent.hovered ? Style.fillHover : Style.fill }
                                contentItem: Item { Text { anchors.centerIn: parent; text: "+"; color: Style.textPrimary; font.pixelSize: 12; font.weight: Font.Bold } }
                            }
                        }
                        Repeater {
                            model: LowPower.STEPS
                            delegate: RowLayout {
                                id: stepRow
                                required property var modelData
                                required property int index
                                readonly property bool stepOn: powerPage.stepMap[modelData.id] !== false
                                Layout.fillWidth: true
                                spacing: 6
                                Text {
                                    Layout.fillWidth: true
                                    text: (stepRow.index + 1) + ". " + stepRow.modelData.title
                                    textFormat: Text.PlainText; elide: Text.ElideRight
                                    color: stepRow.stepOn ? Style.textPrimary : Style.textSecondary
                                    font.family: Style.fontText; font.pixelSize: Style.px(Style.sizeMicro, menu.textScale)
                                }
                                FlatSwitch {
                                    objectName: "lowPowerStepSwitch_" + stepRow.modelData.id
                                    on: stepRow.stepOn
                                    reducedMotion: menu.reducedMotion
                                    Accessible.name: stepRow.modelData.title
                                    onClicked: menu.stepChanged(stepRow.modelData.id, !stepRow.stepOn)
                                }
                            }
                        }
                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 6
                            Text {
                                Layout.fillWidth: true
                                text: "Pil düğmesi bu 9 adımı uygulasın"
                                textFormat: Text.PlainText; elide: Text.ElideRight
                                color: Style.textSecondary; font.family: Style.fontText; font.pixelSize: Style.px(Style.sizeMicro, menu.textScale)
                            }
                            FlatSwitch {
                                objectName: "lowPowerBundleSwitch"
                                on: menu.lowPowerBundleEnabled
                                reducedMotion: menu.reducedMotion
                                Accessible.name: "Pil düğmesi 9 adımlı modu açsın"
                                onClicked: menu.setBundleEnabled(!menu.lowPowerBundleEnabled)
                            }
                        }
                    }
                }
            }
            // CPU/RAM moved to HomeView top-right header; hidden here in battery popup while keeping loader in tree for offscreen tests.
            Loader {
                id: powerMeterLoader
                objectName: "powerMenuMeterLoader"
                Layout.fillWidth: true
                Layout.preferredHeight: 0
                Layout.maximumHeight: 0
                Layout.topMargin: visible ? -10 : 0
                height: 0
                opacity: 0
                clip: true
                active: rootItem.setting("showSystemMeter",true)
                visible: status === Loader.Ready
                function loadMeter() {
                    setSource(Qt.resolvedUrl("SystemMeter.qml"), {
                        rootItem: menu.rootItem,
                        samplingActive: Qt.binding(() => menu.shown === "power")
                    });
                }
                onActiveChanged: if (active) loadMeter()
                Component.onCompleted: if (active) loadMeter()
            }
            RowLayout {
                Layout.fillWidth: true
                spacing: 8
                Text { Layout.fillWidth: true; text: "Uyku ve ekran kilidini engelle"; wrapMode: Text.WordWrap; color: Style.textPrimary; font.family: Style.fontText; font.pixelSize: Style.px(Style.sizeLabel, menu.textScale) }
                FlatSwitch {
                    on: powerPage.blocked; reducedMotion: menu.reducedMotion
                    enabled: !!menu.power || (!!menu.powerTools && !menu.powerTools.busy)
                    Accessible.name: "Uyku ve ekran kilidini engelle"
                    onClicked: {
                        // Plasma's own manual block, the one its battery widget and control centres show.
                        if (menu.power) { if (on) menu.power.inhibition.uninhibit(); else menu.power.inhibition.inhibit("Dynamic Island: kullanıcı uykuyu engelledi"); }
                        else menu.powerTools.act("powermenu", "inhibit", on ? "off" : "on");
                    }
                }
            }
            Note { visible: !!menu.powerTools && !!menu.powerTools.error; text: menu.powerTools ? menu.powerTools.error : ""; color: Style.danger }
        }
    }
    Component {
        id: brightnessMenu
        ColumnLayout {
            id: brightPage
            readonly property var mgr: menu.rootItem ? (menu.rootItem.appBrightness || null) : null
            readonly property var screenB: menu.rootItem ? (menu.rootItem.brightness || null) : null
            readonly property var kbdB: menu.rootItem ? (menu.rootItem.keyboardBrightness || null) : null
            readonly property bool perAppOn: !!mgr && mgr.enabled === true
            readonly property bool hasScr: !!screenB && screenB.available === true
            readonly property bool hasKbd: !!kbdB && kbdB.available === true
            readonly property var openApps: mgr ? (mgr.openAppsList || []) : []
            readonly property var closedSavedApps: mgr ? (mgr.closedSavedAppsList || []) : []
            property bool showClosedRules: false
            spacing: 8
            Heading {
                title: I18n.t(menu.rootItem, "bright.title")
                RowLayout {
                    spacing: 6
                    QQC2.AbstractButton {
                        id: resetAllBtn
                        objectName: "resetAllBrightnessButton"
                        visible: !!brightPage.mgr && brightPage.hasScr
                        implicitHeight: 24; implicitWidth: resetAllRow.implicitWidth + 14
                        padding: 0; hoverEnabled: true
                        Accessible.name: I18n.t(menu.rootItem, "cc.display.reset_all")
                        onClicked: {
                            if (brightPage.mgr && typeof brightPage.mgr.resetAllToHundred === "function") {
                                brightPage.mgr.resetAllToHundred();
                            }
                        }
                        background: Rectangle {
                            radius: Style.capsule(height)
                            color: resetAllBtn.down ? "#36ff9f0a" : resetAllBtn.hovered ? "#28ff9f0a" : "#18ff9f0a"
                            border.width: 0.75
                            border.color: "#45ff9f0a"
                        }
                        contentItem: Item {
                            Row {
                                id: resetAllRow
                                anchors.centerIn: parent
                                spacing: 4
                                IslandIcon { anchors.verticalCenter: parent.verticalCenter; width: 11; height: 11; iconName: "sun"; tint: "#ffb340" }
                                Text {
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: I18n.t(menu.rootItem, "cc.display.reset_all")
                                    textFormat: Text.PlainText
                                    color: "#ffd180"
                                    font.family: Style.fontText; font.pixelSize: Style.px(Style.sizeMicro, menu.textScale); font.weight: Font.DemiBold
                                }
                            }
                        }
                    }
                    FlatSwitch {
                        objectName: "perAppBrightnessSwitch"
                        Layout.alignment: Qt.AlignVCenter
                        on: brightPage.perAppOn
                        reducedMotion: menu.reducedMotion
                        enabled: !!brightPage.mgr && typeof menu.rootItem.setSetting === "function"
                        Accessible.name: I18n.t(menu.rootItem, "bright.title")
                        onClicked: menu.rootItem.setSetting("perAppBrightnessEnabled", !on)
                    }
                    IslandButton {
                        quiet: true; implicitWidth: 26; implicitHeight: 26
                        text: I18n.t(menu.rootItem, "common.close"); iconName: "window-close"
                        reducedMotion: menu.reducedMotion
                        onClicked: menu.closeRequested()
                    }
                }
            }
            Note {
                visible: !brightPage.perAppOn
                text: I18n.t(menu.rootItem, "bright.disabled_note")
            }
            ColumnLayout {
                objectName: "openAppsBrightnessSection"
                visible: !!brightPage.mgr && brightPage.perAppOn
                Layout.fillWidth: true; spacing: 6
                Text {
                    text: I18n.t(menu.rootItem, "bright.open_apps")
                    textFormat: Text.PlainText; color: Style.textSecondary
                    font.family: Style.fontText; font.pixelSize: Style.px(Style.sizeCaption, menu.textScale); font.weight: Font.Medium
                }
                Note {
                    visible: brightPage.openApps.length === 0
                    text: I18n.t(menu.rootItem, "bright.no_open")
                }
                Repeater {
                    model: brightPage.openApps
                    delegate: Rectangle {
                        id: openAppCard
                        required property var modelData
                        objectName: modelData.isActive ? "activeWindowBrightnessCard" : ("openAppBrightnessCard_" + modelData.key)
                        Layout.fillWidth: true; radius: 13; color: Style.fill
                        border.width: 0.75
                        border.color: openAppCard.modelData.isActive ? "#30ffffff" : "#14ffffff"
                        implicitHeight: openAppCol.implicitHeight + 16
                        ColumnLayout {
                            id: openAppCol
                            anchors.fill: parent; anchors.margins: 8; spacing: 5
                            RowLayout {
                                Layout.fillWidth: true; spacing: 6
                                ColumnLayout {
                                    Layout.fillWidth: true; spacing: 1
                                    RowLayout {
                                        Layout.fillWidth: true; spacing: 6
                                        Text {
                                            Layout.fillWidth: true
                                            text: openAppCard.modelData.name
                                            textFormat: Text.PlainText; elide: Text.ElideRight
                                            color: Style.textPrimary; font.family: Style.fontText
                                            font.pixelSize: Style.px(Style.sizeLabel, menu.textScale)
                                            font.weight: openAppCard.modelData.isActive ? Font.DemiBold : Font.Medium
                                        }
                                        Rectangle {
                                            visible: openAppCard.modelData.isActive
                                            implicitWidth: activePillTxt.implicitWidth + 10; implicitHeight: 17; radius: 8.5
                                            color: "#200a84ff"
                                            border.width: 0.75; border.color: "#440a84ff"
                                            Text {
                                                id: activePillTxt
                                                anchors.centerIn: parent
                                                text: I18n.t(menu.rootItem, "bright.active_badge")
                                                textFormat: Text.PlainText
                                                color: "#64d2ff"
                                                font.family: Style.fontText; font.pixelSize: 9; font.weight: Font.DemiBold
                                            }
                                        }
                                    }
                                    Text {
                                        visible: openAppCard.modelData.hasCustom
                                        text: I18n.t(menu.rootItem, "bright.custom_rule")
                                        textFormat: Text.PlainText
                                        color: "#ffb340"
                                        font.family: Style.fontText; font.pixelSize: Style.px(Style.sizeMicro, menu.textScale)
                                    }
                                }
                                QQC2.AbstractButton {
                                    visible: openAppCard.modelData.hasCustom
                                    implicitHeight: 22; implicitWidth: resetRowLbl.implicitWidth + 12
                                    padding: 0; hoverEnabled: true
                                    Accessible.name: openAppCard.modelData.name + " · " + I18n.t(menu.rootItem, "bright.reset")
                                    onClicked: if (brightPage.mgr) brightPage.mgr.resetAppRule(openAppCard.modelData.key)
                                    background: Rectangle {
                                        radius: Style.capsule(height)
                                        color: parent.down ? Style.fillPress : parent.hovered ? Style.fillHover : "#12ffffff"
                                        border.width: 0.75; border.color: "#22ffffff"
                                    }
                                    contentItem: Item { Text { id: resetRowLbl; anchors.centerIn: parent; text: I18n.t(menu.rootItem, "bright.reset"); textFormat: Text.PlainText; color: Style.textPrimary; font.family: Style.fontText; font.pixelSize: Style.px(Style.sizeMicro, menu.textScale); font.weight: Font.Medium } }
                                }
                            }
                            BrightChannelRow {
                                visible: brightPage.hasScr
                                iconName: "sun"; label: openAppCard.modelData.name
                                fromVal: 1; toVal: 100
                                currentValue: openAppCard.modelData.screen
                                customLit: openAppCard.modelData.hasScreen
                                onValueMoved: v => { if (brightPage.mgr) brightPage.mgr.setRuleScreen(openAppCard.modelData.key, v); }
                            }
                            BrightChannelRow {
                                visible: brightPage.hasKbd
                                iconName: "keyboard-brightness"; label: openAppCard.modelData.name + " · " + I18n.t(menu.rootItem, "cc.tile.kb_brightness")
                                fromVal: 0; toVal: 100
                                wheelStep: (brightPage.kbdB && brightPage.kbdB.stepPercent !== undefined) ? brightPage.kbdB.stepPercent : 10
                                currentValue: openAppCard.modelData.keyboard
                                customLit: openAppCard.modelData.hasKeyboard
                                onValueMoved: v => { if (brightPage.mgr) brightPage.mgr.setRuleKeyboard(openAppCard.modelData.key, v); }
                            }
                        }
                    }
                }
            }
            Rectangle {
                objectName: "defaultBrightnessCard"
                visible: !!brightPage.mgr && brightPage.perAppOn
                Layout.fillWidth: true; radius: 13; color: Style.fill
                border.width: 0.75; border.color: "#14ffffff"
                implicitHeight: defCol.implicitHeight + 16
                ColumnLayout {
                    id: defCol
                    anchors.fill: parent; anchors.margins: 8; spacing: 6
                    ColumnLayout {
                        Layout.fillWidth: true; spacing: 0
                        Text { text: I18n.t(menu.rootItem, "bright.default_title"); textFormat: Text.PlainText; color: Style.textPrimary; font.family: Style.fontText; font.pixelSize: Style.px(Style.sizeLabel, menu.textScale); font.weight: Font.Medium }
                        Text { text: I18n.t(menu.rootItem, "bright.default_desc"); textFormat: Text.PlainText; color: Style.textSecondary; font.family: Style.fontText; font.pixelSize: Style.px(Style.sizeMicro, menu.textScale) }
                    }
                    BrightChannelRow {
                        visible: brightPage.hasScr
                        iconName: "sun"; label: I18n.t(menu.rootItem, "cc.tile.brightness")
                        fromVal: 1; toVal: 100
                        currentValue: brightPage.mgr ? brightPage.mgr.defaultScreenPercent : 100
                        onValueMoved: v => { if (brightPage.mgr) brightPage.mgr.setRuleScreen("", v); }
                    }
                    BrightChannelRow {
                        visible: brightPage.hasKbd
                        iconName: "keyboard-brightness"; label: I18n.t(menu.rootItem, "cc.tile.kb_brightness")
                        fromVal: 0; toVal: 100
                        wheelStep: (brightPage.kbdB && brightPage.kbdB.stepPercent !== undefined) ? brightPage.kbdB.stepPercent : 10
                        currentValue: brightPage.mgr ? brightPage.mgr.defaultKeyboardPercent : 0
                        onValueMoved: v => { if (brightPage.mgr) brightPage.mgr.setRuleKeyboard("", v); }
                    }
                }
            }
            ColumnLayout {
                visible: brightPage.perAppOn && brightPage.closedSavedApps.length > 0
                Layout.fillWidth: true; spacing: 6
                RowLayout {
                    Layout.fillWidth: true; spacing: 6
                    QQC2.AbstractButton {
                        id: closedSavedToggleBtn
                        objectName: "closedSavedToggleButton"
                        Layout.fillWidth: true; implicitHeight: 26
                        padding: 0; hoverEnabled: true
                        onClicked: brightPage.showClosedRules = !brightPage.showClosedRules
                        background: Rectangle { radius: 9; color: closedSavedToggleBtn.hovered ? Style.fillHover : "#0cffffff"; border.width: 0.75; border.color: "#14ffffff" }
                        contentItem: RowLayout {
                            anchors.fill: parent; anchors.leftMargin: 8; anchors.rightMargin: 8
                            Text {
                                Layout.fillWidth: true
                                text: I18n.t(menu.rootItem, "bright.closed_rules", brightPage.closedSavedApps.length)
                                textFormat: Text.PlainText; color: Style.textSecondary
                                font.family: Style.fontText; font.pixelSize: Style.px(Style.sizeMicro, menu.textScale)
                            }
                            Text {
                                text: brightPage.showClosedRules ? I18n.t(menu.rootItem, "common.hide") : I18n.t(menu.rootItem, "common.show")
                                textFormat: Text.PlainText; color: Style.gold
                                font.family: Style.fontText; font.pixelSize: Style.px(Style.sizeMicro, menu.textScale); font.weight: Font.Medium
                            }
                        }
                    }
                }
                Repeater {
                    model: brightPage.showClosedRules ? brightPage.closedSavedApps : []
                    delegate: Rectangle {
                        id: closedRuleCard
                        required property var modelData
                        Layout.fillWidth: true; radius: 10; color: Style.fill
                        border.width: 0.75; border.color: "#12ffffff"
                        implicitHeight: closedRow.implicitHeight + 12
                        RowLayout {
                            id: closedRow
                            anchors.fill: parent; anchors.margins: 6; spacing: 6
                            Text { Layout.fillWidth: true; text: closedRuleCard.modelData.name + " · %" + closedRuleCard.modelData.screen; textFormat: Text.PlainText; elide: Text.ElideRight; color: Style.textSecondary; font.family: Style.fontText; font.pixelSize: Style.px(Style.sizeMicro, menu.textScale) }
                            QQC2.AbstractButton {
                                implicitWidth: 22; implicitHeight: 22; padding: 0; hoverEnabled: true
                                Accessible.name: closedRuleCard.modelData.name + " · " + I18n.t(menu.rootItem, "bright.reset")
                                onClicked: if (brightPage.mgr) brightPage.mgr.resetAppRule(closedRuleCard.modelData.key)
                                background: Rectangle { radius: 11; color: parent.down ? Style.fillPress : parent.hovered ? Style.fillHover : "transparent" }
                                contentItem: Item { IslandIcon { anchors.centerIn: parent; width: 11; height: 11; iconName: "close"; tint: Style.textSecondary } }
                            }
                        }
                    }
                }
            }
        }
    }
}
