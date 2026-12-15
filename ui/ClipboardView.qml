// SPDX-License-Identifier: GPL-3.0-or-later
// Interactive Klipper history. Click an entry to copy it back to the active clipboard, or clear history.
import QtQuick
import QtQuick.Layouts
import QtQuick.Controls as C
import QtQuick.Effects
import "native" as Native
import "IslandStyle.js" as Style
import "I18n.js" as I18n
ColumnLayout {
    id: view
    objectName: "clipboardHistoryView"
    required property var rootItem
    readonly property real fontScale: rootItem.setting("fontScale",115) / 100
    function fs(px) { return Math.round(px * fontScale) }
    // Doom palette shared with the assistant view.
    readonly property color panel: "#141414"
    readonly property color smoke: "#1c1c1c"
    readonly property color edge: "#2c2c2c"
    readonly property color gold: Style.gold
    readonly property color steel: Style.textSecondary
    readonly property color ink: "#ededed"
    readonly property color muted: Style.textTertiary
    readonly property color alert: "#e09a86"
    readonly property int rowHeight: fs(54)
    property string query: ""
    property string copiedId: ""
    Timer { id: copiedTimer; interval: 1400; onTriggered: view.copiedId = "" }
    // history.data is an empty map until the first reply and stays the last good list after an error.
    readonly property var items: history.data && history.data.kind === "clipboard" ? history.data.items || [] : []
    readonly property var filtered: {
        if (!query) return items;
        const needle = query.toLocaleLowerCase();
        return items.filter(item => String(item.kind === "image" ? "görsel resim " + (item.size || "") : (item.title || "")).toLocaleLowerCase().includes(needle));
    }
    spacing: 8
    Native.LinuxTools { id: history; helper: Qt.resolvedUrl("../code/linux_tools.py") }
    Component.onCompleted: history.refresh("clipboard")
    // A page kept alive while the island is hidden must re-read Klipper when the island shows again.
    Connections {
        target: view.rootItem
        function onIslandVisibleChanged() {
            if (view.rootItem.islandVisible && !history.busy) history.refresh("clipboard");
        }
    }

    RowLayout {
        Layout.fillWidth: true; spacing: 8
        C.TextField {
            id: search
            Layout.fillWidth: true; implicitHeight: 34
            leftPadding: 12; rightPadding: 12
            placeholderText: I18n.t(view.rootItem, "clip.search"); placeholderTextColor: view.muted
            color: view.ink; selectionColor: "#4a4a4a"; selectedTextColor: view.ink
            font.family: Style.fontText; font.pixelSize: view.fs(12)
            text: view.query; onTextEdited: view.query = text; selectByMouse: true
            background: Rectangle { radius: Style.radiusField; color: view.panel; border.width: 1; border.color: search.activeFocus ? view.gold : view.edge }
        }
        IslandButton { text: I18n.t(view.rootItem, "common.clear"); iconName: "edit-clear-all"; implicitWidth: 34; implicitHeight: 34; reducedMotion: view.rootItem.reduceMotion; enabled: !history.busy && view.items.length > 0; onClicked: { view.copiedId = ""; history.act("clipboard", "clear", ""); } }
        IslandButton { text: I18n.t(view.rootItem, "common.refresh"); iconName: "reset"; implicitWidth: 34; implicitHeight: 34; reducedMotion: view.rootItem.reduceMotion; enabled: !history.busy; onClicked: history.refresh("clipboard") }
    }

    Text {
        Layout.fillWidth: true
        text: history.error ? history.error
            : history.busy && !view.items.length ? I18n.t(view.rootItem, "common.loading")
            : view.copiedId ? I18n.t(view.rootItem, "clip.copied")
            : history.data.kind === "clipboard" ? history.data.summary || "" : ""
        textFormat: Text.PlainText; color: history.error ? view.alert : view.copiedId ? view.gold : view.muted
        font.family: Style.fontText; font.pixelSize: view.fs(10); elide: Text.ElideRight
    }

    ListView {
        id: list
        Layout.fillWidth: true; Layout.fillHeight: true
        clip: true; spacing: 6
        boundsBehavior: Flickable.StopAtBounds
        model: view.filtered
        delegate: Rectangle {
            id: row
            required property var modelData
            readonly property bool picture: modelData.kind === "image"
            readonly property bool justCopied: view.copiedId === String(modelData.id || "")
            width: list.width
            height: view.rowHeight
            radius: Style.radiusField
            color: justCopied ? Style.goldFill : rowHover.hovered ? Style.fillHover : view.panel
            border.width: 1
            border.color: justCopied ? Style.goldStroke : rowHover.hovered ? Style.strokeHover : view.edge
            HoverHandler { id: rowHover; cursorShape: Qt.PointingHandCursor }
            TapHandler {
                onTapped: {
                    if (history.busy || !row.modelData || !row.modelData.id) return;
                    view.copiedId = String(row.modelData.id);
                    copiedTimer.restart();
                    history.act("clipboard", "copy", String(row.modelData.id));
                    view.rootItem.closeIsland();
                }
            }
            RowLayout {
                anchors.fill: parent; anchors.leftMargin: 8; anchors.rightMargin: 12; spacing: 10
                Rectangle {
                    Layout.preferredWidth: view.rowHeight - 14; Layout.preferredHeight: view.rowHeight - 14
                    radius: 8; color: view.smoke
                    Rectangle { id: thumbMask; anchors.fill: parent; radius: 8; color: "black"; layer.enabled: true; visible: false }
                    Image {
                        id: thumb
                        anchors.fill: parent
                        visible: row.picture && !!row.modelData.image && status === Image.Ready
                        source: row.picture && row.modelData.image ? row.modelData.image : ""
                        sourceSize.width: 96; sourceSize.height: 96
                        fillMode: Image.PreserveAspectCrop; asynchronous: true; cache: false; smooth: true
                        layer.enabled: true
                        layer.effect: MultiEffect {
                            maskEnabled: true; maskSource: thumbMask
                            maskThresholdMin: 0.5; maskSpreadAtMin: 1.0
                        }
                    }
                    IslandIcon {
                        anchors.centerIn: parent; width: 18; height: 18
                        visible: !(row.picture && !!row.modelData.image && thumb.status === Image.Ready)
                        iconName: row.picture ? "device" : "clipboard"
                        tint: row.picture ? view.gold : view.steel
                    }
                }
                ColumnLayout {
                    Layout.fillWidth: true; spacing: 2
                    Text {
                        Layout.fillWidth: true
                        text: row.picture ? I18n.t(view.rootItem, "clip.image") : String(row.modelData.title || "") + (row.modelData.truncated ? "…" : "")
                        textFormat: Text.PlainText; color: view.ink; font.family: Style.fontText; font.pixelSize: view.fs(12)
                        wrapMode: row.picture ? Text.NoWrap : Text.Wrap
                        maximumLineCount: row.picture ? 1 : 2; elide: Text.ElideRight
                    }
                    Text {
                        visible: row.picture
                        Layout.fillWidth: true
                        text: (row.modelData.size || I18n.t(view.rootItem, "common.unknown")) + (row.modelData.image ? "" : " · no preview")
                        textFormat: Text.PlainText; color: view.muted; font.family: Style.fontText; font.pixelSize: view.fs(10); elide: Text.ElideRight
                    }
                }
                Text {
                    visible: row.justCopied || rowHover.hovered
                    text: row.justCopied ? I18n.t(view.rootItem, "clip.copied") : I18n.t(view.rootItem, "common.copy")
                    color: row.justCopied ? view.gold : view.steel
                    font.family: Style.fontText
                    font.pixelSize: view.fs(10)
                    font.weight: Font.Medium
                }
            }
        }
        Text {
            anchors.centerIn: parent
            visible: !view.filtered.length && !history.busy
            text: history.error ? I18n.t(view.rootItem, "common.unavailable") : view.query ? I18n.t(view.rootItem, "apps.empty") : I18n.t(view.rootItem, "clip.empty")
            textFormat: Text.PlainText; color: view.muted; font.family: Style.fontText; font.pixelSize: view.fs(12)
        }
    }
}
