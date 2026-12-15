// SPDX-License-Identifier: GPL-3.0-or-later
import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import "IslandStyle.js" as Style
import "ControlCenterCatalog.js" as CCCatalog
import "I18n.js" as I18n

// Apple iOS 18 Control Center Studio: resizable modular 4-col grid, header slot swapper, & detected-app gallery.
Item {
    id: customizer
    required property var rootItem
    property string groupOrderSetting: CCCatalog.defaultGroupOrderString
    property string hiddenGroupsSetting: ""
    property string hiddenTilesSetting: ""
    property string tileUsageSetting: "{}"
    property string widgetsSetting: ""
    property string headerSlotsSetting: "wifi,bluetooth,battery,notifications"

    signal writeSetting(string key, string value)
    signal resetAll()
    signal doneRequested()

    objectName: "ccCustomizerPane"
    readonly property int fScale: customizer.rootItem && typeof customizer.rootItem.setting === "function" ? customizer.rootItem.setting("fontScale", 115) : 115
    readonly property real naturalHeight: 410
    implicitHeight: naturalHeight

    property bool galleryOpen: false
    property int swappingHeaderSlot: -1
    property string galleryTab: "all"
    property string gallerySearch: ""

    readonly property var wData: (customizer.rootItem && customizer.rootItem.ccWidgetsData) ? customizer.rootItem.ccWidgetsData : ({ services: {}, apps: [] })
    readonly property var rawWidgets: CCCatalog.parseWidgetLayout(widgetsSetting)
    readonly property var packedGrid: CCCatalog.reflowGrid(rawWidgets, 4)
    readonly property var headerSlots: CCCatalog.parseHeaderSlots(headerSlotsSetting)

    Component.onCompleted: {
        if (customizer.rootItem && typeof customizer.rootItem.refreshCcWidgets === "function") {
            customizer.rootItem.refreshCcWidgets();
        }
    }

    function galleryItems() {
        var out = [];
        var q = (gallerySearch || "").trim().toLowerCase();
        var t = galleryTab;
        if (t === "all" || t === "ai" || t === "system") {
            for (var i = 0; i < CCCatalog.builtInGalleryWidgets.length; i++) {
                var b = CCCatalog.builtInGalleryWidgets[i];
                var matchCat = (t === "all") || (t === "ai" && b.cat === "ai") || (t === "system" && b.cat !== "ai");
                if (!matchCat) continue;
                var blob = (b.title + " " + b.detail + " " + b.id).toLowerCase();
                if (q && blob.indexOf(q) < 0) continue;
                var sub = b.detail;
                if (b.id === "claude_5h" && wData.services && wData.services.claude_5h) sub = String(wData.services.claude_5h.statusText || b.detail);
                else if (b.id === "codex_5h" && wData.services && wData.services.codex_5h) sub = String(wData.services.codex_5h.statusText || b.detail);
                else if (b.id === "ollama" && wData.services && wData.services.ollama) sub = String(wData.services.ollama.statusText || b.detail);
                out.push({ id: b.id, title: b.title, subtitle: sub, icon: b.icon, desktopIcon: "", defaultSize: b.defaultSize, isAi: b.cat === "ai" });
            }
        }
        if (t === "all" || t === "apps") {
            var apps = (wData && wData.apps && wData.apps.length !== undefined) ? wData.apps : [];
            var limit = (q.length > 0 || t === "apps") ? apps.length : Math.min(18, apps.length);
            for (var j = 0; j < limit; j++) {
                var a = apps[j];
                if (q && String(a.search || a.title || "").toLowerCase().indexOf(q) < 0) continue;
                out.push({ id: a.id, title: a.title, subtitle: a.subtitle || "Uygulama", icon: "external-link", desktopIcon: a.icon || "application-x-executable", defaultSize: "2x1", isAi: false });
            }
        }
        return out;
    }

    Item {
        id: customHead
        anchors.left: parent.left; anchors.right: parent.right; anchors.top: parent.top
        height: 28

        Text {
            renderType: Text.NativeRendering
            anchors.left: parent.left; anchors.verticalCenter: parent.verticalCenter
            anchors.right: addCtrlBtn.left; anchors.rightMargin: 8
            elide: Text.ElideRight
            text: customizer.swappingHeaderSlot >= 0
                ? ("Slot " + (customizer.swappingHeaderSlot + 1))
                : (customizer.galleryOpen ? I18n.t(customizer.rootItem, "cc.gallery_title") : I18n.t(customizer.rootItem, "cc.customize"))
            textFormat: Text.PlainText
            color: Style.textPrimary
            font.family: Style.fontDisplay
            font.pixelSize: Style.px(14, customizer.fScale)
            font.weight: Font.DemiBold
        }

        QQC2.AbstractButton {
            id: addCtrlBtn
            objectName: "ccAddControlBtn"
            anchors.right: resetBtn.left; anchors.rightMargin: 6; anchors.verticalCenter: parent.verticalCenter
            height: 24; width: addTxt.implicitWidth + 18; padding: 0; hoverEnabled: true
            onClicked: {
                customizer.swappingHeaderSlot = -1;
                customizer.galleryOpen = !customizer.galleryOpen;
            }
            background: Rectangle {
                radius: 12
                color: customizer.galleryOpen ? Style.goldFillHover : (addCtrlBtn.hovered ? "#22ffffff" : "#14ffffff")
                border.width: 0.9
                border.color: customizer.galleryOpen ? Style.gold : "#28ffffff"
            }
            contentItem: Item {
                Text {
                    id: addTxt; anchors.centerIn: parent; renderType: Text.NativeRendering
                    text: customizer.galleryOpen ? I18n.t(customizer.rootItem, "cc.canvas_btn") : I18n.t(customizer.rootItem, "cc.add_btn")
                    color: customizer.galleryOpen ? Style.gold : Style.textPrimary
                    font.family: Style.fontText; font.pixelSize: Style.px(Style.sizeMicro, customizer.fScale); font.weight: Font.DemiBold
                }
            }
        }

        QQC2.AbstractButton {
            id: resetBtn
            objectName: "ccResetCustomizeBtn"
            anchors.right: doneBtn.left; anchors.rightMargin: 6; anchors.verticalCenter: parent.verticalCenter
            height: 24; width: resetTxt.implicitWidth + 16; padding: 0; hoverEnabled: true
            onClicked: {
                customizer.swappingHeaderSlot = -1;
                customizer.galleryOpen = false;
                customizer.resetAll();
            }
            background: Rectangle {
                radius: 12
                color: resetBtn.down ? Style.fillPress : resetBtn.hovered ? Style.fillHover : "#0effffff"
                border.width: 0.9; border.color: "#1effffff"
            }
            contentItem: Item {
                Text {
                    id: resetTxt; anchors.centerIn: parent; renderType: Text.NativeRendering
                    text: I18n.t(customizer.rootItem, "cc.reset"); textFormat: Text.PlainText
                    color: Style.textSecondary; font.family: Style.fontText; font.pixelSize: Style.px(Style.sizeMicro, customizer.fScale); font.weight: Font.Medium
                }
            }
        }

        QQC2.AbstractButton {
            id: doneBtn
            objectName: "ccDoneCustomizeBtn"
            anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter
            height: 24; width: doneTxt.implicitWidth + 18; padding: 0; hoverEnabled: true
            onClicked: customizer.doneRequested()
            background: Rectangle {
                radius: 12
                color: doneBtn.down || doneBtn.hovered ? Style.goldFillHover : Style.goldFill
                border.width: 0.9; border.color: "#44f0c36d"
            }
            contentItem: Item {
                Text {
                    id: doneTxt; anchors.centerIn: parent; renderType: Text.NativeRendering
                    text: I18n.t(customizer.rootItem, "cc.done"); textFormat: Text.PlainText
                    color: Style.gold; font.family: Style.fontText; font.pixelSize: Style.px(Style.sizeMicro, customizer.fScale); font.weight: Font.DemiBold
                }
            }
        }
    }

    // MAIN CANVAS MODE: Header 4-slot bar + Live Resizable 4-Col Apple Widget Grid
    Flickable {
        visible: !customizer.galleryOpen
        anchors.left: parent.left; anchors.right: parent.right
        anchors.top: customHead.bottom; anchors.topMargin: 10
        anchors.bottom: parent.bottom
        clip: true
        contentWidth: width
        contentHeight: canvasCol.implicitHeight + 8
        boundsBehavior: Flickable.StopAtBounds

        Column {
            id: canvasCol
            width: parent.width
            spacing: 10

            // Section 1: Header 4 Quick Slots (swap Notifications for Claude 5h limit, Codex, or any app)
            RowLayout {
                width: parent.width
                spacing: 8
                Text {
                    renderType: Text.NativeRendering
                    text: I18n.t(customizer.rootItem, "cc.slots_hint")
                    color: Style.textSecondary
                    font.family: Style.fontText
                    font.pixelSize: Style.px(Style.sizeMicro, customizer.fScale)
                    font.weight: Font.DemiBold
                    Layout.fillWidth: true
                }
            }

            RowLayout {
                width: parent.width
                spacing: 8
                Repeater {
                    model: customizer.headerSlots
                    delegate: Rectangle {
                        id: slotBox
                        required property string modelData
                        required property int index
                        readonly property var smeta: CCCatalog.widgetMeta(modelData, customizer.wData)
                        Layout.fillWidth: true
                        Layout.preferredHeight: 42
                        radius: 13
                        color: slotMouse.containsMouse ? "#18ffffff" : "#08ffffff"
                        border.width: 0.9
                        border.color: slotMouse.containsMouse ? Style.gold : "#22ffffff"

                        RowLayout {
                            anchors.fill: parent
                            anchors.leftMargin: 8; anchors.rightMargin: 8
                            spacing: 6
                            Kirigami.Icon {
                                visible: !!slotBox.smeta.desktopIcon
                                Layout.preferredWidth: 16; Layout.preferredHeight: 16
                                source: String(slotBox.smeta.desktopIcon || "")
                            }
                            IslandIcon {
                                visible: !slotBox.smeta.desktopIcon
                                Layout.preferredWidth: 15; Layout.preferredHeight: 15
                                iconName: String(slotBox.smeta.icon || "sparkles")
                                tint: Style.gold
                            }
                            Text {
                                renderType: Text.NativeRendering
                                Layout.fillWidth: true
                                text: String(slotBox.smeta.title || slotBox.modelData)
                                color: Style.textPrimary
                                font.family: Style.fontText
                                font.pixelSize: Style.px(10, customizer.fScale)
                                font.weight: Font.Medium
                                elide: Text.ElideRight
                            }
                        }

                        MouseArea {
                            id: slotMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                customizer.swappingHeaderSlot = slotBox.index;
                                customizer.galleryTab = "all";
                                customizer.galleryOpen = true;
                            }
                        }
                    }
                }
            }

            // Section 2: Interactive 4-Column Apple Grid (resize handle in corner, automatic reflow)
            RowLayout {
                width: parent.width
                Text {
                    renderType: Text.NativeRendering
                    text: I18n.t(customizer.rootItem, "cc.widgets_hint")
                    color: Style.textSecondary
                    font.family: Style.fontText
                    font.pixelSize: Style.px(Style.sizeMicro, customizer.fScale)
                    font.weight: Font.DemiBold
                    Layout.fillWidth: true
                }
            }

            Rectangle {
                id: emptyHint
                visible: customizer.packedGrid.items.length === 0
                width: parent.width
                height: 86
                radius: 16
                color: "#06ffffff"
                border.width: 1
                border.color: "#20ffffff"

                Column {
                    anchors.centerIn: parent
                    spacing: 6
                    Text {
                        renderType: Text.NativeRendering
                        anchors.horizontalCenter: parent.horizontalCenter
                        text: "Henüz ana menüye parça eklenmedi"
                        color: Style.textPrimary
                        font.family: Style.fontText
                        font.pixelSize: Style.px(Style.sizeCaption, customizer.fScale)
                        font.weight: Font.Medium
                    }
                    Text {
                        renderType: Text.NativeRendering
                        anchors.horizontalCenter: parent.horizontalCenter
                        text: "Örnek: Claude 5s Limiti, Codex 5s, kurulu uygulamalar veya hava durumu ekle"
                        color: Style.textSecondary
                        font.family: Style.fontText
                        font.pixelSize: Style.px(Style.sizeMicro, customizer.fScale)
                    }
                }
                MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        customizer.swappingHeaderSlot = -1;
                        customizer.galleryOpen = true;
                    }
                }
            }

            Item {
                id: previewGrid
                visible: customizer.packedGrid.items.length > 0
                width: parent.width
                readonly property real colGap: 8
                readonly property real cellW: Math.floor((width - colGap * 3) / 4)
                readonly property real cellH: 52
                height: Math.max(54, customizer.packedGrid.rows * (cellH + colGap) - colGap + 8)

                Repeater {
                    model: customizer.packedGrid.items
                    delegate: ModularWidgetTile {
                        required property var modelData
                        rootItem: customizer.rootItem
                        homeView: null
                        entry: modelData
                        editMode: true
                        cellW: previewGrid.cellW
                        cellH: previewGrid.cellH
                        gap: previewGrid.colGap
                        fontScale: customizer.fScale
                        onRemoveClicked: idx => customizer.writeSetting("ccWidgets", CCCatalog.removeWidget(customizer.widgetsSetting, idx))
                        onResizeClicked: idx => customizer.writeSetting("ccWidgets", CCCatalog.cycleWidgetSize(customizer.widgetsSetting, idx))
                        onMoveLeftClicked: idx => customizer.writeSetting("ccWidgets", CCCatalog.moveWidget(customizer.widgetsSetting, idx, -1))
                        onMoveRightClicked: idx => customizer.writeSetting("ccWidgets", CCCatalog.moveWidget(customizer.widgetsSetting, idx, 1))
                    }
                }
            }

            // Quick "+ Denetim Ekle" capsule directly under the canvas just like iOS 18 Control Center
            Rectangle {
                width: parent.width
                height: 36
                radius: 18
                color: bigAddMouse.containsMouse ? "#1affffff" : "#0bffffff"
                border.width: 0.9
                border.color: bigAddMouse.containsMouse ? Style.gold : "#26ffffff"
                Text {
                    renderType: Text.NativeRendering
                    anchors.centerIn: parent
                    text: I18n.t(customizer.rootItem, "cc.add_control")
                    color: bigAddMouse.containsMouse ? Style.gold : Style.textPrimary
                    font.family: Style.fontText
                    font.pixelSize: Style.px(Style.sizeCaption, customizer.fScale)
                    font.weight: Font.DemiBold
                }
                MouseArea {
                    id: bigAddMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        customizer.swappingHeaderSlot = -1;
                        customizer.galleryOpen = true;
                    }
                }
            }
        }
    }

    // APPLE CONTROLS GALLERY MODE: Search + Tabs (All / AI Limits / Installed PC Apps / System / Tabs)
    ColumnLayout {
        visible: customizer.galleryOpen
        anchors.left: parent.left; anchors.right: parent.right
        anchors.top: customHead.bottom; anchors.topMargin: 8
        anchors.bottom: parent.bottom
        spacing: 8

        Rectangle {
            Layout.fillWidth: true
            Layout.preferredHeight: 32
            radius: 16
            color: "#12ffffff"
            border.width: 0.9
            border.color: gallerySearchInput.activeFocus ? Style.gold : "#22ffffff"
            RowLayout {
                anchors.fill: parent
                anchors.leftMargin: 12; anchors.rightMargin: 10
                spacing: 6
                Text { renderType: Text.NativeRendering; text: "⌕"; color: Style.textSecondary; font.pixelSize: 13 }
                TextInput {
                    id: gallerySearchInput
                    Layout.fillWidth: true
                    color: Style.textPrimary
                    font.family: Style.fontText
                    font.pixelSize: Style.px(Style.sizeCaption, customizer.fScale)
                    clip: true
                    text: customizer.gallerySearch
                    onTextChanged: customizer.gallerySearch = text
                    Text {
                        renderType: Text.NativeRendering
                        anchors.fill: parent
                        verticalAlignment: Text.AlignVCenter
                        text: "Claude 5s, Codex, kurulu uygulama veya sistem denetimi ara..."
                        color: Style.textTertiary
                        font.family: Style.fontText
                        font.pixelSize: Style.px(Style.sizeMicro, customizer.fScale)
                        visible: gallerySearchInput.text.length === 0
                    }
                }
                Text {
                    renderType: Text.NativeRendering
                    visible: gallerySearchInput.text.length > 0
                    text: "✕"; color: Style.textSecondary; font.pixelSize: 11
                    MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: gallerySearchInput.text = "" }
                }
            }
        }

        RowLayout {
            Layout.fillWidth: true
            spacing: 5
            Repeater {
                model: [
                    { id: "all", label: I18n.t(customizer.rootItem, "cc.cat_all") },
                    { id: "ai", label: I18n.t(customizer.rootItem, "cc.cat_ai") },
                    { id: "apps", label: I18n.t(customizer.rootItem, "cc.cat_apps") },
                    { id: "system", label: I18n.t(customizer.rootItem, "cc.cat_system") },
                    { id: "tabs", label: I18n.t(customizer.rootItem, "cc.cat_tabs") }
                ]
                delegate: Rectangle {
                    required property var modelData
                    readonly property bool sel: customizer.galleryTab === modelData.id
                    Layout.fillWidth: true
                    Layout.preferredHeight: 24
                    radius: 12
                    color: sel ? Style.goldFill : "#0cffffff"
                    border.width: 0.9
                    border.color: sel ? Style.gold : "#1cffffff"
                    Text {
                        renderType: Text.NativeRendering
                        anchors.centerIn: parent
                        text: modelData.label
                        color: sel ? Style.gold : Style.textSecondary
                        font.family: Style.fontText
                        font.pixelSize: 10
                        font.weight: sel ? Font.DemiBold : Font.Normal
                    }
                    MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: customizer.galleryTab = modelData.id }
                }
            }
        }

        // Gallery grid OR Tab/Group order list
        Flickable {
            visible: customizer.galleryTab !== "tabs"
            Layout.fillWidth: true
            Layout.fillHeight: true
            clip: true
            contentWidth: width
            contentHeight: galGrid.implicitHeight + 6
            boundsBehavior: Flickable.StopAtBounds

            Grid {
                id: galGrid
                width: parent.width
                columns: 2
                spacing: 8

                Repeater {
                    model: customizer.galleryItems()
                    delegate: Rectangle {
                        id: gItem
                        required property var modelData
                        width: Math.floor((galGrid.width - 8) / 2)
                        height: 54
                        radius: 14
                        color: gMouse.containsMouse ? "#18ffffff" : "#08ffffff"
                        border.width: 0.9
                        border.color: gMouse.containsMouse ? Style.gold : (modelData.isAi ? "#32f0c36d" : "#1cffffff")

                        RowLayout {
                            anchors.fill: parent
                            anchors.leftMargin: 10; anchors.rightMargin: 10
                            spacing: 8

                            Kirigami.Icon {
                                visible: !!gItem.modelData.desktopIcon
                                Layout.preferredWidth: 20; Layout.preferredHeight: 20
                                source: String(gItem.modelData.desktopIcon || "")
                            }
                            IslandIcon {
                                visible: !gItem.modelData.desktopIcon
                                Layout.preferredWidth: 18; Layout.preferredHeight: 18
                                iconName: String(gItem.modelData.icon || "sparkles")
                                tint: gItem.modelData.isAi ? Style.gold : Style.ink
                            }
                            ColumnLayout {
                                Layout.fillWidth: true
                                spacing: 1
                                Text {
                                    renderType: Text.NativeRendering
                                    Layout.fillWidth: true
                                    text: gItem.modelData.title
                                    color: Style.textPrimary
                                    font.family: Style.fontText
                                    font.pixelSize: 11
                                    font.weight: Font.DemiBold
                                    elide: Text.ElideRight
                                }
                                Text {
                                    renderType: Text.NativeRendering
                                    Layout.fillWidth: true
                                    text: gItem.modelData.subtitle
                                    color: Style.textSecondary
                                    font.family: Style.fontText
                                    font.pixelSize: 10
                                    elide: Text.ElideRight
                                }
                            }
                            Text {
                                renderType: Text.NativeRendering
                                text: customizer.swappingHeaderSlot >= 0 ? "Seç" : "+"
                                color: Style.gold
                                font.pixelSize: customizer.swappingHeaderSlot >= 0 ? 11 : 15
                                font.bold: true
                            }
                        }

                        MouseArea {
                            id: gMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                if (customizer.swappingHeaderSlot >= 0) {
                                    customizer.writeSetting("ccHeaderSlots", CCCatalog.replaceHeaderSlot(customizer.headerSlotsSetting, customizer.swappingHeaderSlot, gItem.modelData.id));
                                    customizer.swappingHeaderSlot = -1;
                                } else {
                                    customizer.writeSetting("ccWidgets", CCCatalog.addWidget(customizer.widgetsSetting, gItem.modelData.id, gItem.modelData.defaultSize));
                                }
                                customizer.galleryOpen = false;
                            }
                        }
                    }
                }
            }
        }

        // Legacy & Tab Order section preserved cleanly under "Sekmeler"
        Flickable {
            visible: customizer.galleryTab === "tabs"
            Layout.fillWidth: true
            Layout.fillHeight: true
            clip: true
            contentWidth: width
            contentHeight: tabsCol.implicitHeight
            boundsBehavior: Flickable.StopAtBounds

            Column {
                id: tabsCol
                width: parent.width
                spacing: 6
                Repeater {
                    model: CCCatalog.allGroups(customizer.groupOrderSetting, customizer.hiddenGroupsSetting, customizer.rootItem)
                    delegate: Rectangle {
                        id: grpRow
                        required property var modelData
                        required property int index
                        width: tabsCol.width
                        height: 32
                        radius: 11
                        color: modelData.hidden ? "#06ffffff" : "#0cffffff"
                        border.width: 0.75; border.color: "#1affffff"

                        IslandIcon {
                            id: grpIco
                            anchors.left: parent.left; anchors.leftMargin: 10; anchors.verticalCenter: parent.verticalCenter
                            width: 14; height: 14
                            iconName: String(grpRow.modelData.icon || "grid")
                            tint: grpRow.modelData.hidden ? Style.textTertiary : Style.ink
                        }
                        Text {
                            renderType: Text.NativeRendering
                            anchors.left: grpIco.right; anchors.leftMargin: 8
                            anchors.right: moveUpBtn.left; anchors.rightMargin: 8; anchors.verticalCenter: parent.verticalCenter
                            text: String(grpRow.modelData.title || grpRow.modelData.id)
                            color: grpRow.modelData.hidden ? Style.textTertiary : Style.textPrimary
                            font.family: Style.fontText; font.pixelSize: 11; font.weight: Font.Medium; elide: Text.ElideRight
                        }
                        QQC2.AbstractButton {
                            id: moveUpBtn; objectName: "ccMoveUp_" + grpRow.modelData.id
                            anchors.right: moveDnBtn.left; anchors.rightMargin: 4; anchors.verticalCenter: parent.verticalCenter
                            enabled: grpRow.index > 0; width: 22; height: 22; padding: 0; hoverEnabled: true
                            onClicked: customizer.writeSetting("ccGroupOrder", CCCatalog.moveGroupOrder(customizer.groupOrderSetting, grpRow.modelData.id, -1))
                            background: Rectangle { radius: 8; color: moveUpBtn.enabled && moveUpBtn.hovered ? Style.fillHover : "transparent" }
                            contentItem: Item { IslandIcon { anchors.centerIn: parent; width: 11; height: 11; rotation: 180; iconName: "chevron"; tint: moveUpBtn.enabled ? Style.textSecondary : Style.textTertiary } }
                        }
                        QQC2.AbstractButton {
                            id: moveDnBtn; objectName: "ccMoveDown_" + grpRow.modelData.id
                            anchors.right: toggleGrpBtn.left; anchors.rightMargin: 6; anchors.verticalCenter: parent.verticalCenter
                            enabled: grpRow.index < CCCatalog.defaultGroupOrder.length - 1; width: 22; height: 22; padding: 0; hoverEnabled: true
                            onClicked: customizer.writeSetting("ccGroupOrder", CCCatalog.moveGroupOrder(customizer.groupOrderSetting, grpRow.modelData.id, 1))
                            background: Rectangle { radius: 8; color: moveDnBtn.enabled && moveDnBtn.hovered ? Style.fillHover : "transparent" }
                            contentItem: Item { IslandIcon { anchors.centerIn: parent; width: 11; height: 11; iconName: "chevron"; tint: moveDnBtn.enabled ? Style.textSecondary : Style.textTertiary } }
                        }
                        QQC2.AbstractButton {
                            id: toggleGrpBtn; objectName: "ccToggleGroup_" + grpRow.modelData.id
                            anchors.right: parent.right; anchors.rightMargin: 8; anchors.verticalCenter: parent.verticalCenter
                            enabled: grpRow.modelData.id !== "home"; width: 42; height: 20; padding: 0; hoverEnabled: true
                            onClicked: customizer.writeSetting("ccHiddenGroups", CCCatalog.toggleCsvToken(customizer.hiddenGroupsSetting, grpRow.modelData.id))
                            background: Rectangle { radius: 10; color: !grpRow.modelData.hidden ? Style.goldFill : Style.fillHover }
                            contentItem: Item {
                                Text {
                                    renderType: Text.NativeRendering
                                    anchors.centerIn: parent
                                    text: grpRow.modelData.id === "home" ? "Sabit" : (!grpRow.modelData.hidden ? "Açık" : "Gizli")
                                    color: !grpRow.modelData.hidden ? Style.gold : Style.textSecondary
                                    font.family: Style.fontText; font.pixelSize: 10; font.weight: Font.Medium
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
