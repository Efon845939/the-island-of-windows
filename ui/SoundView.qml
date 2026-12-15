// SPDX-License-Identifier: GPL-3.0-or-later
import QtQuick
import QtQuick.Layouts
import QtQuick.Controls as QQC2
import org.kde.kirigami as Kirigami
import "IslandStyle.js" as Style
import "I18n.js" as I18n

ColumnLayout {
    id: mixer
    required property var rootItem
    property bool selecting: false
    property bool routingApp: false
    property var routedStream: null
    property var routedEntry: null
    property string routedApplication: ""
    spacing: 14

    readonly property bool hasUnifiedApps: !!(rootItem && rootItem.audio && rootItem.audio.appEntries !== undefined)
    readonly property var streamsModel: hasUnifiedApps
        ? rootItem.audio.appEntries
        : (rootItem && rootItem.audio ? rootItem.audio.streams : [])

    function triggerRefresh() {
        if (rootItem && rootItem.audio && typeof rootItem.audio.refreshAppList === "function") {
            rootItem.audio.refreshAppList();
        }
    }

    Component.onCompleted: triggerRefresh()
    onVisibleChanged: if (visible) triggerRefresh()
    Timer {
        interval: 3000
        repeat: true
        running: mixer.visible && !!mixer.rootItem && mixer.rootItem.islandVisible === true
        onTriggered: mixer.triggerRefresh()
    }

    QQC2.AbstractButton {
        id: output
        Layout.fillWidth: true; implicitHeight: 40
        hoverEnabled: true
        onClicked: {
            if (mixer.selecting) mixer.selecting = false;
            else {
                mixer.routingApp = false;
                mixer.routedStream = null;
                mixer.routedEntry = null;
                mixer.selecting = true;
            }
        }
        background: Rectangle {
            radius: Style.radiusTile
            color: output.down ? Style.fillPress : output.hovered ? Style.fillHover : Style.fill
            border.color: output.hovered ? Style.strokeHover : Style.stroke
        }
        contentItem: RowLayout {
            spacing: 12
            IslandIcon { iconName: "volume"; Layout.preferredWidth: 20; Layout.preferredHeight: 20; Layout.leftMargin: 12 }
            Text {
                Layout.fillWidth: true
                text: mixer.selecting && mixer.routingApp
                    ? (mixer.routedApplication + " · " + I18n.t(rootItem, "sound.select_output"))
                    : (rootItem && rootItem.audio ? String(rootItem.audio.description || I18n.t(rootItem, "sound.output")) : I18n.t(rootItem, "sound.output"))
                textFormat: Text.PlainText
                color: Style.textPrimary
                font.family: Style.fontText
                font.pixelSize: Style.px(Style.sizeLabel, rootItem ? rootItem.setting("fontScale", 115) : 115)
                font.weight: Font.Medium
                elide: Text.ElideRight
            }
            IslandIcon { iconName: "chevron"; Layout.preferredWidth: 13; Layout.preferredHeight: 13; Layout.rightMargin: 14; rotation: mixer.selecting ? 180 : 0 }
        }
    }

    QQC2.ScrollView {
        id: sinkSelectorScroll
        visible: mixer.selecting
        Layout.fillWidth: true; Layout.fillHeight: true; clip: true
        QQC2.ScrollBar.vertical.policy: QQC2.ScrollBar.AlwaysOff
        QQC2.ScrollBar.horizontal.policy: QQC2.ScrollBar.AlwaysOff
        ColumnLayout {
            width: sinkSelectorScroll.availableWidth; spacing: 6

            QQC2.AbstractButton {
                id: clearOverrideBtn
                visible: mixer.routingApp && !!mixer.routedEntry && mixer.routedEntry.pinned === true
                Layout.fillWidth: true; implicitHeight: 40
                hoverEnabled: true
                onClicked: {
                    if (rootItem && rootItem.audio && typeof rootItem.audio.routeApp === "function") {
                        rootItem.audio.routeApp(mixer.routedEntry, null, true);
                    }
                    mixer.selecting = false;
                }
                background: Rectangle {
                    radius: Style.radiusTile
                    color: clearOverrideBtn.down ? Style.fillPress : clearOverrideBtn.hovered ? Style.fillHover : "#18ffffff"
                    border.width: 1; border.color: "#22ffffff"
                }
                contentItem: RowLayout {
                    Text {
                        Layout.fillWidth: true; Layout.leftMargin: 14; Layout.rightMargin: 14
                        text: "Follow system default"
                        textFormat: Text.PlainText
                        color: Style.textSecondary
                        font.family: Style.fontText
                        font.pixelSize: Style.px(Style.sizeCaption, rootItem ? rootItem.setting("fontScale", 115) : 115)
                        font.weight: Font.Medium
                    }
                }
            }

            Repeater {
                model: rootItem && rootItem.audio ? rootItem.audio.sinks : []
                delegate: QQC2.AbstractButton {
                    id: deviceButton
                    required property var model
                    Layout.fillWidth: true; implicitHeight: 48
                    hoverEnabled: true
                    enabled: !mixer.routingApp || !!mixer.routedEntry || !!mixer.routedStream
                    readonly property bool selected: {
                        if (!mixer.routingApp) return !!model.Default;
                        if (mixer.routedEntry && mixer.routedEntry.effectiveSinkName) {
                            return String(mixer.routedEntry.effectiveSinkName) === String(model.Name || "");
                        }
                        return !!mixer.routedStream && mixer.routedStream.deviceIndex === model.Index;
                    }
                    onClicked: {
                        if (mixer.routingApp) {
                            if (mixer.routedEntry && rootItem.audio && typeof rootItem.audio.routeApp === "function") {
                                rootItem.audio.routeApp(mixer.routedEntry, model.PulseObject, false);
                            } else if (rootItem.audio && typeof rootItem.audio.routeStream === "function") {
                                rootItem.audio.routeStream(mixer.routedStream, model.PulseObject);
                            }
                        } else if (rootItem.audio && typeof rootItem.audio.setDefaultSink === "function") {
                            rootItem.audio.setDefaultSink(model.PulseObject);
                        } else if (model.PulseObject) {
                            model.PulseObject.default = true;
                        }
                        mixer.selecting = false;
                    }
                    background: Rectangle {
                        radius: Style.radiusTile
                        color: deviceButton.selected ? Style.goldFill : deviceButton.hovered ? Style.fillHover : Style.fill
                        border.color: deviceButton.selected ? Style.goldStroke : Style.stroke
                    }
                    contentItem: RowLayout {
                        Text {
                            Layout.fillWidth: true; Layout.leftMargin: 14
                            text: deviceButton.model.Description || deviceButton.model.Name
                            textFormat: Text.PlainText
                            color: Style.textPrimary
                            font.family: Style.fontText
                            font.pixelSize: Style.px(Style.sizeLabel, rootItem ? rootItem.setting("fontScale", 115) : 115)
                            elide: Text.ElideRight
                        }
                        Text {
                            Layout.rightMargin: 16
                            text: deviceButton.selected ? "✓" : ""
                            color: Style.gold
                            font.family: Style.fontText
                            font.pixelSize: Math.round(16 * (rootItem ? rootItem.setting("fontScale", 115) : 115) / 100)
                        }
                    }
                }
            }
        }
    }

    RowLayout {
        visible: !mixer.selecting
        Layout.fillWidth: true; Layout.fillHeight: true; spacing: 10
        VolumeColumn {
            Layout.minimumWidth: 66; Layout.maximumWidth: 66; Layout.preferredWidth: 66; Layout.fillHeight: true
            device: rootItem && rootItem.audio ? rootItem.audio.sink : null
            label: I18n.t(rootItem, "sound.system"); iconName: "audio-volume-high"
        }
        Rectangle { Layout.preferredWidth: 1; Layout.fillHeight: true; color: Style.stroke }
        // Default input (microphone): volume and mute, same column as the output.
        VolumeColumn {
            Layout.minimumWidth: 66; Layout.maximumWidth: 66; Layout.preferredWidth: 66; Layout.fillHeight: true
            device: rootItem && rootItem.audio ? (rootItem.audio.source || null) : null
            label: I18n.t(rootItem, "sound.input"); iconName: "audio-input-microphone"
        }
        Rectangle { Layout.preferredWidth: 1; Layout.fillHeight: true; color: Style.stroke }
        ListView {
            id: streamsScroll
            objectName: "soundAppList"
            Layout.fillWidth: true; Layout.fillHeight: true; clip: true
            orientation: ListView.Horizontal
            spacing: 8
            bottomMargin: 8
            boundsBehavior: Flickable.StopAtBounds
            model: mixer.streamsModel
            WheelHandler {
                target: null
                onWheel: event => {
                    const delta = event.angleDelta.x !== 0 ? event.angleDelta.x : event.angleDelta.y;
                    if (!delta) return;
                    const maxX = Math.max(0, streamsScroll.contentWidth - streamsScroll.width);
                    if (maxX <= 0) return;
                    streamsScroll.contentX = Math.max(0, Math.min(maxX, streamsScroll.contentX - delta / 2));
                    event.accepted = true;
                }
            }
            QQC2.ScrollBar.horizontal: QQC2.ScrollBar {
                policy: QQC2.ScrollBar.AlwaysOff
                interactive: false
            }
            delegate: Item {
                id: streamSlot
                readonly property var entryObj: mixer.hasUnifiedApps && typeof modelData !== "undefined" ? modelData : null
                readonly property var rawRow: typeof model !== "undefined" ? model : null
                readonly property var streamObj: entryObj ? entryObj.device : (rawRow ? rawRow.PulseObject : null)
                readonly property string appLabel: entryObj
                    ? String(entryObj.label || "Uygulama")
                    : (((rawRow ? rawRow.Properties : null) || {})["application.name"]
                        || (rawRow && rawRow.PulseObject && rawRow.PulseObject.properties ? rawRow.PulseObject.properties["application.name"] : "")
                        || (rawRow && rawRow.Client ? rawRow.Client.name : "")
                        || (rawRow ? rawRow.Name : "") || "Uygulama")
                readonly property string appIcon: entryObj
                    ? String(entryObj.iconName || "application-x-executable")
                    : (((rawRow ? rawRow.Properties : null) || {})["application.icon_name"]
                        || (rawRow && rawRow.PulseObject && rawRow.PulseObject.properties ? rawRow.PulseObject.properties["application.icon_name"] : "")
                        || (rawRow ? rawRow.IconName : "") || "application-x-executable")
                readonly property string appSinkDesc: entryObj
                    ? String(entryObj.effectiveSinkDesc || "")
                    : (rootItem && rootItem.audio && typeof rootItem.audio.sinkDescription === "function"
                        ? rootItem.audio.sinkDescription(streamObj ? streamObj.deviceIndex : -1)
                        : "")
                readonly property string appBtnText: entryObj ? String(entryObj.shortSinkLabel || (I18n.t(rootItem, "sound.output") + " ⌄")) : (I18n.t(rootItem, "sound.output") + " ⌄")
                readonly property bool appPinned: entryObj ? (entryObj.pinned === true) : false
                readonly property bool appActive: entryObj ? (entryObj.active === true) : true

                objectName: "soundAppSlot_" + (entryObj ? String(entryObj.id || "") : appLabel)
                width: 88
                height: Math.max(40, streamsScroll.height - 8)
                clip: true
                VolumeColumn {
                    anchors.fill: parent
                    device: streamSlot.streamObj
                    appEntry: streamSlot.entryObj
                    audioBackend: mixer.rootItem ? mixer.rootItem.audio : null
                    label: streamSlot.appLabel
                    iconName: streamSlot.appIcon
                    maximumPercent: 200
                    routingAvailable: true
                    outputDescription: streamSlot.appSinkDesc
                    routeButtonText: streamSlot.appBtnText
                    isCustomRouted: streamSlot.appPinned
                    isActiveStream: streamSlot.appActive
                    onRouteRequested: (stream, applicationName, entry) => {
                        mixer.routedStream = stream;
                        mixer.routedEntry = entry;
                        mixer.routedApplication = applicationName;
                        mixer.routingApp = true;
                        mixer.selecting = true;
                    }
                }
            }
            Text {
                visible: streamsScroll.count === 0
                anchors.fill: parent
                text: I18n.t(rootItem, "sound.apps_empty")
                color: Style.textSecondary
                font.family: Style.fontText
                font.pixelSize: Style.px(Style.sizeLabel, rootItem ? rootItem.setting("fontScale", 115) : 115)
                horizontalAlignment: Text.AlignHCenter
                verticalAlignment: Text.AlignVCenter
            }
        }
    }
}
