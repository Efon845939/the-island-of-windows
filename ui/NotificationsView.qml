import QtQuick
import QtQuick.Layouts
import QtQuick.Controls as QQC2
import QtQuick.Effects
import org.kde.kirigami as Kirigami
import org.kde.notificationmanager as NotificationManager
import "IslandStyle.js" as Style
import "LinkText.js" as LinkText
import "I18n.js" as I18n
ColumnLayout {
    id: view
    required property var rootItem
    property string expandedGroup: ""
    property var expandedKeys: ({})
    property var collapsedSingleKeys: ({})
    function isGroupExpanded(group) {
        if (!group) return false;
        if (group.items.length === 1) return view.collapsedSingleKeys[group.key] !== true;
        return view.expandedGroup === group.key || view.expandedKeys[group.key] === true;
    }
    function setGroupExpanded(key, singleItem, expand) {
        if (singleItem) {
            const next = Object.assign({}, view.collapsedSingleKeys);
            if (expand) delete next[key];
            else next[key] = true;
            view.collapsedSingleKeys = next;
            return;
        }
        const next = Object.assign({}, view.expandedKeys);
        if (expand) next[key] = true;
        else delete next[key];
        view.expandedKeys = next;
        if (!expand && view.expandedGroup === key) view.expandedGroup = "";
    }
    readonly property var groups: {
        const result=[]; const buckets={}; const entries=rootItem.notificationArchive.entries;
        // Settings read once per rebuild, not once per entry. Split clusters separated by > 30 min (or > 2h total span).
        const byApp=rootItem.setting("groupNotifications",true); const bySender=rootItem.setting("groupSenders",true);
        const MAX_GAP_MS = 30 * 60 * 1000;
        const MAX_SPAN_MS = 2 * 60 * 60 * 1000;
        for(let i=0;i<entries.length;i++){
            const entry=entries[i];
            const src=String(entry.applicationName||"")+" "+String(entry.applicationIconName||"")+" "+String(entry.originName||"");
            const isWa=/whatsapp/i.test(src);
            const isPriv=isWa || /(discord|vesktop|armcord|webcord|dorion|telegram|signal|element|slack|teams|viber|messenger|instagram|messages|beeper|mattermost|rocketchat|zulip|skype)/i.test(src);
            const cleanSum=String(entry.summary||"").replace(/<[^>]*>/g,"").trim();
            const appLabel=isWa ? "WhatsApp" : (entry.applicationName || I18n.t(rootItem, "sound.system"));
            const sender=isPriv ? ((cleanSum && cleanSum.toLowerCase()!=="whatsapp" && cleanSum.toLowerCase()!=="whatsapp web") ? cleanSum : "") : (entry.originName || cleanSum);
            const baseKey=(byApp && (!isPriv || !bySender || sender)) ? "app:"+appLabel.toLowerCase()+(bySender && sender ? "|sender:"+sender.toLowerCase() : "") : "entry:"+entry.key;
            const dt = entry.created ? new Date(entry.created) : null;
            const ts = (dt && !isNaN(dt.getTime())) ? dt.getTime() : 0;
            let state = buckets[baseKey];
            if (!state) {
                state = { seq: 0, lastTs: ts, anchorTs: ts, group: null };
                buckets[baseKey] = state;
            } else if (state.group && ts > 0 && state.lastTs > 0 && (Math.abs(state.lastTs - ts) > MAX_GAP_MS || Math.abs(state.anchorTs - ts) > MAX_SPAN_MS)) {
                state.seq += 1;
                state.anchorTs = ts;
                state.lastTs = ts;
                state.group = null;
            } else if (ts > 0) {
                state.lastTs = ts;
                if (!(state.anchorTs > 0)) state.anchorTs = ts;
            }
            const key = baseKey + "#" + state.seq;
            let group = state.group;
            const frontTitle = isWa ? (sender || "Yeni mesaj") : (sender && sender.toLowerCase() !== appLabel.toLowerCase() ? sender : appLabel);
            const showFrontSub = !isWa && cleanSum !== "" && cleanSum.toLowerCase() !== frontTitle.toLowerCase();
            const entryAvatar = entry.avatar || entry.picture || "";
            if(!group){
                group={key:key,appLabel:appLabel,frontTitle:frontTitle,showFrontSub:showFrontSub,icon:isWa ? "whatsapp" : (entry.applicationIconName || "notifications"),picture:entryAvatar,latest:entry,items:[]};
                state.group=group;
                result.push(group);
            }
            else if(!group.picture && entryAvatar){group.picture=entryAvatar;}
            group.items.push({entry:entry,row:i});
        }
        return result;
    }
    NotificationManager.Settings { id: settings }
    spacing: 10
    // Silence for one hour via shared rootItem.toggleDnd() when available.
    function toggleMute() {
        if (rootItem && typeof rootItem.toggleDnd === "function") { rootItem.toggleDnd(); return; }
        if (rootItem.dnd) { settings.revokeApplicationInhibitions(); settings.notificationsInhibitedUntil = new Date(0); NotificationManager.Server.inhibited = false; }
        else settings.notificationsInhibitedUntil = new Date(Date.now()+3600000);
        settings.save();
    }
    Component.onCompleted: rootItem.notificationArchive.markRead()
    readonly property bool showingWebPreview: !!(rootItem && rootItem.notifWebPreviewUrl && String(rootItem.notifWebPreviewUrl) !== "")
    readonly property real naturalHeight: showingWebPreview ? 440 : rootItem.notifCount > 0
        ? Math.min(440, Math.max(220, headerRow.implicitHeight + spacing + Math.max(120, list.contentHeight) + 14))
        : 108
    RowLayout {
        id: headerRow
        visible: !view.showingWebPreview
        Layout.fillWidth: true
        Text { Layout.fillWidth: true; Layout.minimumWidth: 0; text: rootItem.notifCount + " · " + view.groups.length + " groups"; color: Style.textSecondary; font.family: Style.fontText; font.pixelSize: Style.px(Style.sizeLabel, rootItem.setting("fontScale",115)); font.weight: Font.Medium; elide: Text.ElideRight }
        // Icon-only silence toggle: a bell with a slash while notifications are silenced.
        QQC2.AbstractButton {
            id: muteButton
            implicitWidth: 32; implicitHeight: 32
            Layout.alignment: Qt.AlignVCenter
            hoverEnabled: true
            Accessible.name: rootItem.dnd ? "Unmute" : "Silence"
            onClicked: view.toggleMute()
            background: Rectangle {
                radius: Style.capsule(height)
                color: rootItem.dnd ? (muteButton.down || muteButton.hovered || muteButton.visualFocus ? Style.goldFillHover : Style.goldFill)
                    : muteButton.down ? Style.fillPress : muteButton.hovered || muteButton.visualFocus ? Style.fillHover : Style.fill
                border.width: muteButton.visualFocus ? Style.focusWidth : 1
                border.color: muteButton.visualFocus ? Style.gold : rootItem.dnd ? Style.goldStroke : muteButton.hovered ? Style.strokeHover : Style.stroke
            }
            contentItem: Item {
                IslandIcon {
                    anchors.centerIn: parent
                    width: 16; height: 16
                    iconName: rootItem.dnd ? "bell-off" : "bell"
                    tint: rootItem.dnd ? Style.gold : Style.ink
                }
            }
        }
        IslandButton { implicitWidth: 32; implicitHeight: 32; iconSize: 16; Layout.alignment: Qt.AlignVCenter; text: I18n.t(rootItem, "notif.clear_all"); iconName: "edit-clear-all"; reducedMotion: rootItem.reduceMotion; enabled: rootItem.notifCount>0; onClicked: rootItem.notificationArchive.clear() }
    }
    Text { visible: !view.showingWebPreview && !rootItem.notifCount; Layout.fillWidth: true; Layout.fillHeight: true; horizontalAlignment: Text.AlignHCenter; verticalAlignment: Text.AlignVCenter; text: I18n.t(rootItem, "notif.empty"); color: Style.textSecondary; font.family: Style.fontText; font.pixelSize: Style.px(Style.sizeBody, rootItem.setting("fontScale",115)) }
    ListView {
        id: list
        visible: !view.showingWebPreview && rootItem.notifCount>0; Layout.fillWidth: true; Layout.fillHeight: true; clip: true; spacing: 12; topMargin: 2; bottomMargin: 12
        model: view.groups
        delegate: Item {
            id: stack
            required property var modelData
            readonly property bool isSingle: modelData.items.length === 1
            readonly property bool expanded: view.isGroupExpanded(modelData)
            readonly property int stackPeekDepth: (!expanded && modelData.items.length >= 3) ? 10 : (!expanded && modelData.items.length === 2) ? 5 : 0
            width: list.width
            implicitHeight: (expanded ? expandedGroupCol.implicitHeight : collapsedCard.implicitHeight) + stackPeekDepth

            // Apple-style rear peek cards behind the front stacked notification (no header bar above!)
            Rectangle {
                visible: !stack.expanded && stack.modelData.items.length >= 3
                z: 0
                x: 14; y: Math.max(0, collapsedCard.height - 2)
                width: Math.max(40, parent.width - 28); height: 12
                radius: Style.radiusCard
                color: Style.solidLow
                border.color: Style.solidEdge
            }
            Rectangle {
                visible: !stack.expanded && stack.modelData.items.length >= 2
                z: 1
                x: 7; y: Math.max(0, collapsedCard.height - 7)
                width: Math.max(40, parent.width - 14); height: 12
                radius: Style.radiusCard
                color: Style.solidMid
                border.color: Style.solidEdge
            }

            // Collapsed card (handles both stacked multi-item fronts AND minimized single notifications)
            QQC2.AbstractButton {
                id: collapsedCard
                objectName: "collapsedNotificationCard"
                visible: !stack.expanded
                z: 2
                width: parent.width
                implicitHeight: collapsedRow.implicitHeight + (stack.isSingle ? 16 : 22)
                padding: 0
                hoverEnabled: true
                Accessible.name: stack.isSingle ? "Expand notification" : ("Expand " + stack.modelData.items.length + " notifications")
                onClicked: view.setGroupExpanded(stack.modelData.key, stack.isSingle, true)
                background: Rectangle {
                    radius: Style.radiusCard
                    color: collapsedCard.hovered ? Style.solidHover : Style.solidHigh
                    border.color: Style.solidEdge
                }
                contentItem: RowLayout {
                    id: collapsedRow
                    anchors.left: parent.left; anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter
                    anchors.leftMargin: 12; anchors.rightMargin: 12
                    spacing: 10
                    Item {
                        visible: rootItem.setting("showNotificationPictures", true) && !!(stack.modelData.latest.avatar || stack.modelData.latest.picture)
                        Layout.preferredWidth: stack.isSingle ? 28 : 36
                        Layout.preferredHeight: stack.isSingle ? 28 : 36
                        Layout.alignment: Qt.AlignVCenter
                        RoundedImage { anchors.fill: parent; source: stack.modelData.latest.avatar || stack.modelData.latest.picture || ""; radius: width / 2 }
                    }
                    Kirigami.Icon {
                        visible: !(rootItem.setting("showNotificationPictures", true) && !!(stack.modelData.latest.avatar || stack.modelData.latest.picture))
                        source: stack.modelData.icon
                        Layout.preferredWidth: stack.isSingle ? 22 : 28
                        Layout.preferredHeight: stack.isSingle ? 22 : 28
                        Layout.alignment: Qt.AlignVCenter
                    }
                    ColumnLayout {
                        Layout.fillWidth: true
                        Layout.minimumWidth: 0
                        spacing: stack.isSingle ? 1 : 3
                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 6
                            Text {
                                objectName: "collapsedCardTitle"
                                Layout.fillWidth: true
                                text: stack.modelData.frontTitle
                                textFormat: Text.PlainText
                                color: Style.textPrimary
                                font.family: Style.fontText
                                font.pixelSize: Style.px(Style.sizeLabel, rootItem.setting("fontScale", 115))
                                font.weight: Font.DemiBold
                                elide: Text.ElideRight
                                maximumLineCount: 1
                            }
                            Text {
                                visible: !stack.isSingle
                                text: stack.modelData.items.length + " bildirim"
                                textFormat: Text.PlainText
                                color: Style.textTertiary
                                font.family: Style.fontText
                                font.pixelSize: Style.px(Style.sizeMicro, rootItem.setting("fontScale", 115))
                                font.weight: Font.Medium
                            }
                            Text {
                                text: Qt.formatDateTime(new Date(stack.modelData.latest.created), "HH:mm")
                                textFormat: Text.PlainText
                                color: Style.textTertiary
                                font.family: Style.fontNumbers
                                font.pixelSize: Style.px(Style.sizeMicro, rootItem.setting("fontScale", 115))
                                font.features: ({ "tnum": 1 })
                            }
                        }
                        Text {
                            visible: stack.modelData.showFrontSub && !stack.isSingle
                            Layout.fillWidth: true
                            text: stack.modelData.latest.summary || ""
                            textFormat: Text.PlainText
                            color: Style.textBody
                            font.family: Style.fontText
                            font.pixelSize: Style.px(Style.sizeCaption, rootItem.setting("fontScale", 115))
                            font.weight: Font.Medium
                            elide: Text.ElideRight
                            maximumLineCount: 1
                        }
                        Text {
                            visible: String(stack.modelData.latest.body || "").trim() !== ""
                            Layout.fillWidth: true
                            Layout.minimumWidth: 0
                            text: LinkText.normalizeTextWithLinks(stack.modelData.latest.body || "", false)
                            textFormat: Text.PlainText
                            color: Style.textSecondary
                            font.family: Style.fontText
                            font.pixelSize: Style.px(Style.sizeCaption, rootItem.setting("fontScale", 115))
                            maximumLineCount: stack.isSingle ? 1 : 2
                            elide: Text.ElideRight
                            wrapMode: stack.isSingle ? Text.NoWrap : Text.Wrap
                        }
                    }
                }
            }

            // Expanded state: for stacks -> transparent App Name header + "Daha az göster" button above vertical cards; for single -> collapsible NotificationCard
            ColumnLayout {
                id: expandedGroupCol
                visible: stack.expanded
                width: parent.width
                spacing: 8
                RowLayout {
                    objectName: "expandedGroupHeader"
                    visible: stack.expanded && !stack.isSingle
                    Layout.fillWidth: true
                    Layout.leftMargin: 4
                    Layout.rightMargin: 2
                    spacing: 8
                    Text {
                        objectName: "expandedGroupAppName"
                        Layout.fillWidth: true
                        text: stack.modelData.appLabel
                        textFormat: Text.PlainText
                        color: Style.textPrimary
                        font.family: Style.fontText
                        font.pixelSize: Style.px(Style.sizeLabel, rootItem.setting("fontScale", 115))
                        font.weight: Font.DemiBold
                        elide: Text.ElideRight
                    }
                    QQC2.AbstractButton {
                        id: showLessBtn
                        objectName: "showLessGroupBtn"
                        implicitHeight: 24
                        implicitWidth: showLessRow.implicitWidth + 24
                        padding: 0
                        hoverEnabled: true
                        Accessible.name: "Show less"
                        onClicked: view.setGroupExpanded(stack.modelData.key, false, false)
                        background: Rectangle {
                            radius: Style.capsule(height)
                            color: showLessBtn.down ? Style.fillPress : showLessBtn.hovered ? Style.fillHover : Style.fill
                            border.color: Style.solidEdge
                        }
                        contentItem: Item {
                            Row {
                                id: showLessRow
                                anchors.centerIn: parent
                                spacing: 5
                                IslandIcon {
                                    anchors.verticalCenter: parent.verticalCenter
                                    width: 10; height: 10
                                    iconName: "chevron"
                                    rotation: 180
                                    tint: Style.textPrimary
                                }
                                Text {
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: "Show less"
                                    textFormat: Text.PlainText
                                    color: Style.textPrimary
                                    font.family: Style.fontText
                                    font.pixelSize: Style.px(Style.sizeMicro, rootItem.setting("fontScale", 115))
                                    font.weight: Font.Medium
                                }
                            }
                        }
                    }
                }
                Repeater {
                    model: stack.expanded ? stack.modelData.items : []
                    delegate: NotificationCard {
                        required property var modelData
                        Layout.fillWidth: true
                        rootItem: view.rootItem
                        entry: modelData.entry
                        archiveRow: modelData.row
                        collapsible: stack.isSingle
                        showHeaderAppName: stack.isSingle
                        onCollapseRequested: view.setGroupExpanded(stack.modelData.key, true, false)
                    }
                }
            }
        }
    }
    WebPreviewPane {
        objectName: "notifArchiveWebPreviewPane"
        visible: view.showingWebPreview
        Layout.fillWidth: true
        Layout.fillHeight: true
        Layout.preferredHeight: 416
        rootItem: view.rootItem
        bridge: view.rootItem ? view.rootItem.webPreviewBridge : null
        initialUrl: view.rootItem ? String(view.rootItem.notifWebPreviewUrl || "") : ""
        compact: true
        onBackToNotification: if (view.rootItem && typeof view.rootItem.clearNotifWebPreview === "function") view.rootItem.clearNotifWebPreview()
        onCloseRequested: {
            if (view.rootItem && typeof view.rootItem.clearNotifWebPreview === "function") view.rootItem.clearNotifWebPreview();
            if (view.rootItem && typeof view.rootItem.closeIsland === "function") view.rootItem.closeIsland();
        }
    }
}
