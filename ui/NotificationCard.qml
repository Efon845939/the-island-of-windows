import QtQuick
import QtQuick.Layouts
import QtQuick.Controls as QQC2
import QtQuick.Effects
import org.kde.kirigami as Kirigami
import org.kde.notificationmanager as NotificationManager
import "IslandStyle.js" as Style
import "LinkText.js" as LinkText
import "I18n.js" as I18n
Rectangle {
            id: notice
            readonly property int liveModelRow: (rootItem && rootItem.notificationArchive && typeof rootItem.notificationArchive.liveRow === "function")
                ? rootItem.notificationArchive.liveRow(archiveRow)
                : -1
            readonly property bool nativeCanReply: liveModelRow >= 0 && !!rootItem.notifications && typeof rootItem.notifications.data === "function"
                && rootItem.notifications.data(rootItem.notifications.index(liveModelRow, 0), NotificationManager.Notifications.HasReplyActionRole) === true
            readonly property bool waCanReply: notice.isWhatsApp && !!rootItem && rootItem.waBridgeConnected === true && (!rootItem.setting || rootItem.setting("waBridgeEnabled", true)) && typeof rootItem.sendWhatsAppReply === "function"
            readonly property bool canReply: nativeCanReply || waCanReply
            readonly property string replyHint: nativeCanReply
                ? String(rootItem.notifications.data(rootItem.notifications.index(liveModelRow, 0), NotificationManager.Notifications.ReplyPlaceholderTextRole) || I18n.t(rootItem, "notif.reply"))
                : I18n.t(rootItem, "notif.reply")
            property bool replyOpen: false
            function act(row, action) {
                const live = rootItem.notificationArchive.liveRow(row);
                if (live < 0) return;
                const idx = rootItem.notifications.index(live, 0);
                if(action)rootItem.notifications.invokeAction(idx,action);
                else rootItem.notifications.invokeDefaultAction(idx);
            }
            function sendCardReply(text) {
                const msg = String(text || "").trim();
                if (!msg || !canReply) return false;
                if (waCanReply) {
                    const createdMs = notice.entry.created ? new Date(notice.entry.created).getTime() : 0;
                    rootItem.sendWhatsAppReply("", "", notice.waSenderName || notice.headerLabel, createdMs, notice.entry.body || "", msg);
                    replyOpen = false;
                    return true;
                }
                const idx = rootItem.notifications.index(liveModelRow, 0);
                if (rootItem.notifications.data(idx, NotificationManager.Notifications.HasReplyActionRole) !== true) return false;
                rootItem.notifications.reply(idx, msg, NotificationManager.Notifications.Close);
                replyOpen = false;
                return true;
            }

            required property var entry
            required property var rootItem
            required property int archiveRow
            property bool collapsible: false
            property bool showHeaderAppName: true
            signal collapseRequested()
            property int index: archiveRow
            readonly property string sourceHint: String(entry.applicationName || "") + " " + String(entry.applicationIconName || "") + " " + String(entry.originName || "")
            readonly property bool isWhatsApp: /whatsapp/i.test(sourceHint)
            readonly property string cleanSummaryText: String(entry.summary || "").replace(/<[^>]*>/g, "").trim()
            readonly property string waSenderName: cleanSummaryText && !/^whatsapp(\s+web)?$/i.test(cleanSummaryText) ? cleanSummaryText : ""
            readonly property string headerLabel: isWhatsApp
                ? (waSenderName || "New message")
                : (showHeaderAppName
                    ? (entry.applicationName + (entry.originName ? " · " + entry.originName : ""))
                    : (entry.originName || cleanSummaryText || entry.applicationName || "System"))
            readonly property bool showSummaryLine: cleanSummaryText !== "" && cleanSummaryText.toLowerCase() !== headerLabel.toLowerCase()
            readonly property string effectiveIconName: isWhatsApp ? "whatsapp" : (entry.applicationIconName || "notifications")
            readonly property bool hasPicture: rootItem.setting("showNotificationPictures", true) && !!entry.picture
            readonly property bool hasMediaPreview: hasPicture && entry.hasMediaPreview === true
            readonly property string avatarSource: rootItem.setting("showNotificationPictures", true) ? String(entry.avatar || ((!hasMediaPreview && hasPicture) ? entry.picture : "")) : ""
            implicitHeight: Math.ceil(row.implicitHeight)+24
            radius: Style.radiusCard; color: "#d4141414"; border.width: 1; border.color: Style.edge
            RowLayout {
                id: row
                anchors.left: parent.left; anchors.right: parent.right; anchors.top: parent.top; anchors.margins: 12; spacing: 12
                ColumnLayout {
                    id: leftColumn
                    Layout.alignment: Qt.AlignTop; spacing: 5
                    // clip: PreserveAspectCrop paints outside the item otherwise.
                    Item {
                        visible: notice.avatarSource !== ""
                        Layout.preferredWidth: 42; Layout.preferredHeight: 42; Layout.maximumWidth: 42; Layout.maximumHeight: 42
                        RoundedImage { anchors.fill: parent; source: notice.avatarSource; radius: width / 2 }
                    }
                    Kirigami.Icon { visible: notice.avatarSource === ""; source: notice.effectiveIconName; Layout.preferredWidth: 30; Layout.preferredHeight: 30 }
                }
                ColumnLayout {
                    // Definite width so the wrapped summary/body report their real height to the card.
                    Layout.fillWidth: true; Layout.minimumWidth: 0; Layout.preferredWidth: Math.max(0, row.width - leftColumn.implicitWidth - row.spacing); spacing: 5
                    RowLayout {
                        Layout.fillWidth: true
                        Text { Layout.fillWidth: true; Layout.minimumWidth: 0; text: notice.headerLabel; textFormat: Text.PlainText; color: Style.textPrimary; font.family: Style.fontText; font.pixelSize: Style.px(Style.sizeCaption, rootItem.setting("fontScale",115)); font.weight: Font.DemiBold; elide: Text.ElideRight }
                        Text { text: Qt.formatDateTime(new Date(notice.entry.created), "d MMM · HH:mm"); color: Style.textSecondary; font.family: Style.fontNumbers; font.pixelSize: Style.px(Style.sizeMicro, rootItem.setting("fontScale",115)); font.features: ({ "tnum": 1 }) }
                        IslandButton { visible: notice.collapsible; objectName: "collapseSingleNotificationBtn"; implicitWidth: 24; implicitHeight: 24; iconSize: 13; text: "Collapse"; iconName: "chevron"; iconRotation: 180; reducedMotion: rootItem.reduceMotion; onClicked: notice.collapseRequested() }
                        IslandButton { implicitWidth: 24; implicitHeight: 24; iconSize: 13; text: I18n.t(rootItem, "common.delete"); iconName: "edit-clear-all"; reducedMotion: rootItem.reduceMotion; onClicked: rootItem.notificationArchive.forget(notice.index) }
                    }
                    Text { visible: notice.showSummaryLine; Layout.fillWidth: true; Layout.minimumWidth: 0; text: notice.entry.summary; textFormat: Text.PlainText; color: Style.textPrimary; font.family: Style.fontText; font.pixelSize: Style.px(Style.sizeLabel, rootItem.setting("fontScale",115)); font.weight: Font.DemiBold; wrapMode: Text.Wrap; maximumLineCount: 2; elide: Text.ElideRight }
                    Text {
                        Layout.fillWidth: true; Layout.minimumWidth: 0
                        text: LinkText.toStyledHtml(notice.entry.body, "#7ac7ff", true)
                        textFormat: Text.StyledText; color: Style.textBody; font.family: Style.fontText
                        font.pixelSize: Style.px(Style.sizeCaption, rootItem.setting("fontScale",115))
                        wrapMode: Text.Wrap
                        maximumLineCount: (notice.entry.body && String(notice.entry.body).indexOf("\n") >= 0) ? 10 : 4
                        elide: Text.ElideRight
                        onLinkActivated: link => {
                            if (!LinkText.isValidWebUrl(link)) return;
                            if (rootItem && typeof rootItem.openNotificationWebPreview === "function") rootItem.openNotificationWebPreview(link);
                            else if (LinkText.isValidWebUrl(link)) Qt.openUrlExternally(link);
                        }
                        HoverHandler { cursorShape: parent.hoveredLink !== "" ? Qt.PointingHandCursor : Qt.ArrowCursor }
                    }
                    Rectangle {
                        objectName: "notifCardMediaPreview"
                        visible: notice.hasMediaPreview
                        Layout.fillWidth: true
                        Layout.preferredHeight: 136
                        radius: 10
                        color: "#18181c"
                        border.width: 0.75
                        border.color: Style.edge
                        clip: true
                        Image {
                            anchors.fill: parent
                            anchors.margins: 2
                            sourceSize: Qt.size(520, 520)
                            source: notice.hasMediaPreview ? (notice.entry.picture || "") : ""
                            fillMode: Image.PreserveAspectFit
                            asynchronous: true
                            visible: notice.hasMediaPreview && status === Image.Ready
                        }
                    }
                    Flow {
                        Layout.fillWidth: true; spacing: 6
                        NotchPillButton { textScale: rootItem.setting("fontScale",115); visible: !!notice.entry.hasDefaultAction && notice.liveModelRow >= 0; text: I18n.t(rootItem, "common.open"); onClicked: notice.act(notice.index, "") }
                        NotchPillButton {
                            objectName: "cardReplyToggleBtn"
                            textScale: rootItem.setting("fontScale", 115)
                            visible: notice.canReply
                            text: notice.replyOpen ? I18n.t(rootItem, "common.cancel") : "Reply"
                            onClicked: {
                                notice.replyOpen = !notice.replyOpen;
                                if (notice.replyOpen) Qt.callLater(() => cardReplyInput.forceActiveFocus());
                            }
                        }
                        Repeater {
                            model: notice.entry.actionNames || []
                            delegate: NotchPillButton { textScale: rootItem.setting("fontScale",115);
                                required property string modelData
                                required property int index
                                visible: notice.liveModelRow >= 0 && modelData !== "inline-reply"
                                text: (notice.entry.actionLabels || [])[index] || modelData
                                onClicked: notice.act(notice.index, modelData)
                            }
                        }
                    }
                    RowLayout {
                        visible: notice.canReply && notice.replyOpen
                        Layout.fillWidth: true
                        Layout.topMargin: 2
                        spacing: 6
                        QQC2.TextField {
                            id: cardReplyInput
                            objectName: "cardReplyInput"
                            Layout.fillWidth: true
                            Layout.preferredHeight: 28
                            leftPadding: 10; rightPadding: 10
                            topPadding: 3; bottomPadding: 3
                            placeholderText: notice.replyHint
                            placeholderTextColor: Style.textTertiary
                            color: Style.textPrimary
                            font.family: Style.fontText
                            font.pixelSize: Style.px(Style.sizeCaption, rootItem.setting("fontScale", 115))
                            background: Rectangle {
                                radius: 14
                                color: Style.solidLow
                                border.width: cardReplyInput.activeFocus ? 1 : 0.75
                                border.color: cardReplyInput.activeFocus ? Style.goldStroke : Style.edge
                            }
                            onAccepted: {
                                if (notice.sendCardReply(text)) text = "";
                            }
                        }
                        NotchPillButton {
                            objectName: "cardReplySendBtn"
                            textScale: rootItem.setting("fontScale", 115)
                            text: I18n.t(rootItem, "common.send")
                            enabled: cardReplyInput.text.trim().length > 0
                            onClicked: {
                                if (notice.sendCardReply(cardReplyInput.text)) cardReplyInput.text = "";
                            }
                        }
                    }
                }
            }
        

}
