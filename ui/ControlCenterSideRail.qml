// SPDX-License-Identifier: GPL-3.0-or-later
import QtQuick
import QtQuick.Controls as QQC2
import "IslandStyle.js" as Style
import "ControlCenterCatalog.js" as CCCatalog
import "I18n.js" as I18n

// Detached companion Control Center rail floating outside beside the main island.
// Uses spacious 42x34 icon buttons, vertically stacked Customize + Settings utility controls,
// and an in-scene hover badge tooltip pointing cleanly toward the gap without Wayland child popups.
Item {
    id: rail
    required property var rootItem
    property string activeGroup: "home"
    property int activeTab: -1
    property bool customizeMode: false
    property string groupOrderSetting: CCCatalog.defaultGroupOrderString
    property string hiddenGroupsSetting: ""

    signal groupSelected(string groupId, int tabId)
    signal customizeToggled()
    signal settingsRequested()

    objectName: "controlCenterSideRail"
    readonly property var groupsModel: {
        const _lang = I18n.langCode(rail.rootItem);
        void _lang;
        return CCCatalog.visibleGroups(rail.groupOrderSetting, rail.hiddenGroupsSetting, rail.rootItem);
    }
    readonly property string resolvedActiveId: CCCatalog.activeGroupIdFor(rail.activeTab, rail.activeGroup)
    readonly property real itemWidth: 42
    readonly property real itemHeight: 34
    readonly property real navSpacing: 5
    readonly property real navPitch: itemHeight + navSpacing
    readonly property real navHeight: groupsModel.length * itemHeight + Math.max(0, groupsModel.length - 1) * navSpacing
    readonly property real footerHeight: itemHeight * 2 + 5
    readonly property real chromeOverhead: footerHeight + 1 + 12 + 20
    readonly property real idealCardHeight: navHeight + chromeOverhead
    readonly property real maxNavViewportHeight: Math.max(itemHeight, height - chromeOverhead)
    readonly property int fittedNavSlots: Math.max(1, Math.floor((maxNavViewportHeight + navSpacing + 0.5) / navPitch))
    readonly property real snappedNavHeight: Math.min(navHeight, fittedNavSlots * navPitch - navSpacing)
    // Fit at least 4 spacious 42x34 domain icons + stacked Customize/Settings cleanly without cramping.
    readonly property real minVisibleNavHeight: Math.min(navHeight, 4 * itemHeight + 3 * navSpacing)
    readonly property real minRequiredHeight: minVisibleNavHeight + chromeOverhead

    implicitWidth: 62
    implicitHeight: idealCardHeight

    property Item hoveredTarget: null
    property string hoveredLabel: ""
    property bool tipVisible: false
    Timer {
        id: tipTimer
        interval: 280
        repeat: false
        onTriggered: if (rail.hoveredTarget && rail.hoveredLabel !== "") rail.tipVisible = true
    }
    function setHoverTip(item, label, hovered) {
        if (hovered) {
            hoveredTarget = item;
            hoveredLabel = String(label || "");
            if (!tipVisible) tipTimer.restart();
        } else if (hoveredTarget === item) {
            hoveredTarget = null;
            hoveredLabel = "";
            tipTimer.stop();
            tipVisible = false;
        }
    }

    readonly property bool eventToday: {
        const cal = rail.rootItem && rail.rootItem.calendarData ? rail.rootItem.calendarData : null;
        if (!cal || !cal.events) return false;
        const d = new Date();
        const start = new Date(d.getFullYear(), d.getMonth(), d.getDate()).getTime();
        const end = start + 86400000;
        return cal.events.some(function(ev) {
            return Number(ev.start) < end && Number(ev.end || ev.start) >= start;
        });
    }

    onResolvedActiveIdChanged: ensureActiveVisible()

    function ensureActiveVisible() {
        const list = rail.groupsModel;
        if (!list || list.length === 0 || navScroll.contentHeight <= navScroll.height + 1) return;
        let idx = 0;
        for (let i = 0; i < list.length; i++) {
            if (list[i].id === rail.resolvedActiveId) { idx = i; break; }
        }
        const itemTop = idx * (rail.itemHeight + rail.navSpacing);
        const itemBot = itemTop + rail.itemHeight;
        if (itemTop < navScroll.contentY) {
            navScroll.contentY = itemTop;
        } else if (itemBot > navScroll.contentY + navScroll.height) {
            navScroll.contentY = Math.min(Math.max(0, navScroll.contentHeight - navScroll.height), itemBot - navScroll.height);
        }
    }

    WheelHandler {
        target: null
        onWheel: event => {
            if (!event.angleDelta.y) return;
            if (navScroll.contentHeight > navScroll.height + 2) {
                const maxY = Math.max(0, navScroll.contentHeight - navScroll.height);
                navScroll.contentY = Math.max(0, Math.min(maxY, navScroll.contentY - event.angleDelta.y * 0.45));
                event.accepted = true;
                return;
            }
            const list = rail.groupsModel;
            if (!list || list.length <= 1) return;
            let idx = 0;
            for (let i = 0; i < list.length; i++) {
                if (list[i].id === rail.resolvedActiveId) { idx = i; break; }
            }
            const step = event.angleDelta.y < 0 ? 1 : -1;
            const next = list[(idx + step + list.length) % list.length];
            if (rail.rootItem && rail.rootItem.controlCenterStepDir !== undefined) {
                rail.rootItem.controlCenterStepDir = step;
            }
            rail.groupSelected(next.id, next.tab);
            event.accepted = true;
        }
    }

    // Floating in-scene tooltip pill appearing smoothly outside the rail's left edge toward the island.
    Rectangle {
        id: inSceneTip
        visible: opacity > 0.01
        opacity: rail.tipVisible && rail.hoveredTarget && rail.hoveredLabel !== "" ? 1 : 0
        z: 50
        x: -width - 10
        y: rail.hoveredTarget
            ? Math.max(4, Math.min(rail.height - height - 4, rail.mapFromItem(rail.hoveredTarget, 0, rail.hoveredTarget.height / 2).y - height / 2))
            : 4
        width: tipText.implicitWidth + 18
        height: 26
        radius: 13
        color: "#e6141418"
        border.width: 0.75
        border.color: "#2effffff"
        Behavior on opacity { enabled: !(rail.rootItem && rail.rootItem.reduceMotion); NumberAnimation { duration: 120 } }
        Text {
            id: tipText
            anchors.centerIn: parent
            text: rail.hoveredLabel
            textFormat: Text.PlainText
            color: Style.textPrimary
            font.family: Style.fontText
            font.pixelSize: 11
            font.weight: Font.Medium
        }
    }

    // Primary domain navigation icons (pure icons, generous hit targets, wheel scroll with zero scrollbar clutter).
    Flickable {
        id: navScroll
        objectName: "controlCenterNavScroll"
        anchors.left: parent.left
        anchors.right: parent.right
        y: 10 + Math.max(0, Math.floor((rail.maxNavViewportHeight - rail.snappedNavHeight) / 2))
        height: Math.min(rail.maxNavViewportHeight, rail.snappedNavHeight)
        clip: true
        onHeightChanged: {
            const maxY = Math.max(0, contentHeight - height);
            if (contentY > maxY) contentY = maxY;
            rail.ensureActiveVisible();
        }
        contentWidth: width
        contentHeight: navCol.implicitHeight
        boundsBehavior: Flickable.StopAtBounds
        flickableDirection: Flickable.VerticalFlick
        interactive: contentHeight > height + 2

        Column {
            id: navCol
            anchors.horizontalCenter: parent.horizontalCenter
            width: rail.itemWidth
            spacing: rail.navSpacing

            Repeater {
                model: rail.groupsModel
                delegate: QQC2.AbstractButton {
                    id: grpBtn
                    required property var modelData
                    readonly property bool selected: !rail.customizeMode && rail.resolvedActiveId === modelData.id
                    readonly property bool hasCalendarDot: modelData.id === "calendar" && rail.eventToday
                    readonly property bool hasGameDot: modelData.id === "game" && !!(rail.rootItem && (rail.rootItem.gameContextActive === true || rail.rootItem.manualGameMode === true))
                    objectName: "ccGroupTab_" + modelData.id
                    anchors.horizontalCenter: parent ? parent.horizontalCenter : undefined
                    width: rail.itemWidth; height: rail.itemHeight
                    padding: 0; hoverEnabled: true
                    Accessible.name: String(modelData.title || modelData.id)
                    onHoveredChanged: rail.setHoverTip(grpBtn, Accessible.name, hovered)
                    scale: grpBtn.down ? 0.92 : 1.0
                    Behavior on scale { enabled: !(rail.rootItem && rail.rootItem.reduceMotion); SpringAnimation { spring: 5.5; damping: 0.8 } }
                    onClicked: rail.groupSelected(modelData.id, Number(modelData.tab))
                    background: Rectangle {
                        radius: 13
                        color: grpBtn.selected
                            ? (grpBtn.down || grpBtn.hovered ? "#3cffffff" : "#26ffffff")
                            : (grpBtn.down ? Style.fillPress : grpBtn.hovered ? "#1affffff" : "transparent")
                        border.width: grpBtn.selected ? 0.75 : 0
                        border.color: "#46ffffff"
                        Behavior on color { enabled: !(rail.rootItem && rail.rootItem.reduceMotion); ColorAnimation { duration: 140 } }
                    }
                    contentItem: Item {
                        IslandIcon {
                            id: tabGlyph
                            anchors.centerIn: parent
                            width: 17; height: 17
                            iconName: String(modelData.icon || "grid")
                            tint: grpBtn.selected ? "#ffffff" : (grpBtn.hovered ? "#f5f5f7" : "#b8b8c2")
                        }
                        Rectangle {
                            visible: grpBtn.hasCalendarDot || grpBtn.hasGameDot
                            x: tabGlyph.x + tabGlyph.width - 2
                            y: tabGlyph.y - 2
                            width: 6; height: 6; radius: 3
                            border.width: 1.25; border.color: "#0b0b0e"
                            color: grpBtn.hasGameDot ? "#30d158" : Style.gold
                        }
                    }
                }
            }
        }
    }

    Rectangle {
        id: footerSep
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.bottom: footerCol.top
        anchors.bottomMargin: 6
        width: 26; height: 1
        color: "#22ffffff"
    }

    // Bottom utility stack: spacious Customize and Settings pills stacked cleanly (never squished side-by-side).
    Column {
        id: footerCol
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.bottom: parent.bottom
        anchors.bottomMargin: 10
        spacing: 5

        QQC2.AbstractButton {
            id: customizeBtn
            objectName: "ccCustomizeButton"
            width: rail.itemWidth; height: rail.itemHeight
            padding: 0; hoverEnabled: true
            Accessible.name: rail.customizeMode ? I18n.t(rail.rootItem, "cc.done") : I18n.t(rail.rootItem, "cc.customize")
            onHoveredChanged: rail.setHoverTip(customizeBtn, Accessible.name, hovered)
            scale: down ? 0.93 : 1.0
            Behavior on scale { enabled: !(rail.rootItem && rail.rootItem.reduceMotion); SpringAnimation { spring: 5.5; damping: 0.8 } }
            onClicked: rail.customizeToggled()
            background: Rectangle {
                radius: 13
                color: rail.customizeMode
                    ? (customizeBtn.down || customizeBtn.hovered ? "#3cffffff" : "#26ffffff")
                    : (customizeBtn.down ? Style.fillPress : customizeBtn.hovered ? "#1affffff" : "transparent")
                border.width: rail.customizeMode ? 0.75 : 0
                border.color: "#46ffffff"
            }
            contentItem: Item {
                IslandIcon {
                    anchors.centerIn: parent
                    width: 16; height: 16
                    iconName: rail.customizeMode ? "check" : "pencil"
                    tint: rail.customizeMode ? "#ffffff" : (customizeBtn.hovered ? "#ffffff" : "#c0c0ca")
                }
            }
        }

        QQC2.AbstractButton {
            id: settingsBtn
            objectName: "ccSettingsButton"
            width: rail.itemWidth; height: rail.itemHeight
            padding: 0; hoverEnabled: true
            Accessible.name: I18n.t(rail.rootItem, "nav.settings")
            onHoveredChanged: rail.setHoverTip(settingsBtn, Accessible.name, hovered)
            scale: down ? 0.93 : 1.0
            Behavior on scale { enabled: !(rail.rootItem && rail.rootItem.reduceMotion); SpringAnimation { spring: 5.5; damping: 0.8 } }
            onClicked: {
                rail.settingsRequested();
                if (rail.rootItem && typeof rail.rootItem.configureIsland === "function") rail.rootItem.configureIsland();
            }
            background: Rectangle {
                radius: 13
                color: settingsBtn.down ? Style.fillPress : settingsBtn.hovered ? "#1affffff" : "transparent"
                border.width: 0
            }
            contentItem: Item {
                IslandIcon {
                    anchors.centerIn: parent
                    width: 16; height: 16
                    iconName: "settings"
                    tint: settingsBtn.hovered ? "#ffffff" : "#c0c0ca"
                }
            }
        }
    }
}
