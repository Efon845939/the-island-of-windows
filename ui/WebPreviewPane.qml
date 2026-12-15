import QtQuick
import QtQuick.Layouts
import QtQuick.Controls as QQC2
import "IslandStyle.js" as Style
import "LinkText.js" as LinkText
import "I18n.js" as I18n

ColumnLayout {
    id: pane
    required property var rootItem
    required property var bridge
    property string initialUrl: ""
    property bool compact: false
    signal backToNotification()
    signal closeRequested()

    readonly property string activeUrl: (bridge && bridge.url) ? String(bridge.url) : initialUrl
    readonly property string domainLabel: LinkText.domainOf(activeUrl) || "Web Önizleme"
    readonly property string titleLabel: (bridge && bridge.title) ? String(bridge.title) : domainLabel
    readonly property real viewportWidth: Math.max(240, Math.round(viewportFrame.width))
    readonly property real viewportHeight: Math.max(180, Math.round(viewportFrame.height))

    spacing: 8

    RowLayout {
        Layout.fillWidth: true
        spacing: 6

        IslandButton {
            objectName: "webPreviewBackBtn"
            implicitWidth: 26; implicitHeight: 26; iconSize: 13
            text: (bridge && bridge.canGoBack) ? "Önceki sayfa" : "Bildirime dön"
            iconName: "go-previous"
            reducedMotion: rootItem ? rootItem.reduceMotion : false
            onClicked: {
                if (bridge && bridge.canGoBack) bridge.goBack();
                else pane.backToNotification();
            }
        }

        NotchPillButton {
            objectName: "webPreviewReturnBtn"
            visible: !!(bridge && bridge.canGoBack)
            textScale: rootItem ? rootItem.setting("fontScale", 115) : 115
            text: "Bildirim"
            onClicked: pane.backToNotification()
        }

        Rectangle {
            Layout.fillWidth: true
            Layout.minimumWidth: 60
            Layout.preferredHeight: 26
            radius: 13
            color: Style.solidMid
            border.width: 0.75
            border.color: Style.edge
            clip: true

            IslandIcon {
                id: urlSchemeIcon
                anchors.left: parent.left
                anchors.leftMargin: 9
                anchors.verticalCenter: parent.verticalCenter
                width: 11; height: 11
                iconName: pane.activeUrl.indexOf("https://") === 0 ? "lock" : "globe"
                tint: pane.activeUrl.indexOf("https://") === 0 ? "#4cd964" : Style.textSecondary
            }
            Text {
                objectName: "webPreviewDomainTitle"
                anchors.left: urlSchemeIcon.right
                anchors.leftMargin: 5
                anchors.right: parent.right
                anchors.rightMargin: 9
                anchors.verticalCenter: parent.verticalCenter
                text: pane.titleLabel && pane.titleLabel !== pane.domainLabel
                    ? (pane.domainLabel + " · " + pane.titleLabel)
                    : pane.domainLabel
                textFormat: Text.PlainText
                color: Style.textPrimary
                font.family: Style.fontText
                font.pixelSize: Style.px(Style.sizeMicro, rootItem ? rootItem.setting("fontScale", 115) : 115)
                font.weight: Font.Medium
                elide: Text.ElideRight
            }

            Rectangle {
                visible: !!(bridge && bridge.loading)
                anchors.left: parent.left
                anchors.bottom: parent.bottom
                height: 2
                radius: 1
                width: Math.max(18, Math.round(parent.width * Math.max(0.08, Math.min(1.0, (bridge ? bridge.progress : 15) / 100.0))))
                color: Style.gold
                Behavior on width { enabled: !(rootItem && rootItem.reduceMotion); NumberAnimation { duration: 140; easing.type: Easing.OutCubic } }
            }
        }

        IslandButton {
            objectName: "webPreviewReloadBtn"
            implicitWidth: 26; implicitHeight: 26; iconSize: 13
            text: "Yenile"
            iconName: "reset"
            reducedMotion: rootItem ? rootItem.reduceMotion : false
            onClicked: if (bridge) bridge.reload()
        }

        IslandButton {
            objectName: "webPreviewExternalBtn"
            implicitWidth: 26; implicitHeight: 26; iconSize: 13
            text: "Tarayıcıda aç"
            iconName: "external-link"
            reducedMotion: rootItem ? rootItem.reduceMotion : false
            onClicked: {
                if (pane.activeUrl && LinkText.isValidWebUrl(pane.activeUrl)) Qt.openUrlExternally(pane.activeUrl);
                pane.closeRequested();
            }
        }

        IslandButton {
            objectName: "webPreviewCloseBtn"
            implicitWidth: 26; implicitHeight: 26; iconSize: 13
            text: I18n.t(rootItem, "common.close")
            iconName: "window-close"
            reducedMotion: rootItem ? rootItem.reduceMotion : false
            onClicked: pane.closeRequested()
        }
    }

    Rectangle {
        id: viewportFrame
        objectName: "webPreviewViewport"
        Layout.fillWidth: true
        Layout.fillHeight: true
        Layout.minimumHeight: pane.compact ? 220 : 320
        radius: 14
        color: "#111318"
        border.width: 0.75
        border.color: Style.edge
        clip: true

        property int activeSlot: 0
        property bool hasFrame: (slot0.status === Image.Ready || slot1.status === Image.Ready) && !!(bridge && bridge.framePath)

        Connections {
            target: pane.bridge || null
            ignoreUnknownSignals: true
            function onFrameChanged() {
                const next = pane.bridge ? String(pane.bridge.framePath || "") : "";
                if (!next) {
                    slot0.source = "";
                    slot1.source = "";
                    viewportFrame.activeSlot = 0;
                    return;
                }
                if (viewportFrame.activeSlot === 0) {
                    slot1.source = next;
                    if (slot1.status === Image.Ready) viewportFrame.activeSlot = 1;
                } else {
                    slot0.source = next;
                    if (slot0.status === Image.Ready) viewportFrame.activeSlot = 0;
                }
            }
        }

        Image {
            id: slot0
            anchors.fill: parent
            asynchronous: false
            cache: false
            smooth: true
            fillMode: Image.PreserveAspectFit
            z: viewportFrame.activeSlot === 0 ? 2 : 1
            visible: status === Image.Ready && (viewportFrame.activeSlot === 0 || slot1.status !== Image.Ready)
            onStatusChanged: if (status === Image.Ready && source !== "" && viewportFrame.activeSlot !== 0) viewportFrame.activeSlot = 0
        }

        Image {
            id: slot1
            anchors.fill: parent
            asynchronous: false
            cache: false
            smooth: true
            fillMode: Image.PreserveAspectFit
            z: viewportFrame.activeSlot === 1 ? 2 : 1
            visible: status === Image.Ready && (viewportFrame.activeSlot === 1 || slot0.status !== Image.Ready)
            onStatusChanged: if (status === Image.Ready && source !== "" && viewportFrame.activeSlot !== 1) viewportFrame.activeSlot = 1
        }

        Column {
            anchors.centerIn: parent
            spacing: 8
            visible: !viewportFrame.hasFrame
            width: Math.max(160, parent.width - 36)
            IslandIcon {
                anchors.horizontalCenter: parent.horizontalCenter
                width: 24; height: 24
                iconName: (pane.bridge && pane.bridge.error) ? "close" : "globe"
                tint: (pane.bridge && pane.bridge.error) ? "#ff6961" : Style.textSecondary
            }
            Text {
                width: parent.width
                horizontalAlignment: Text.AlignHCenter
                text: (pane.bridge && pane.bridge.error) ? pane.bridge.error : "Sayfa önizlemesi yükleniyor…"
                textFormat: Text.PlainText
                color: Style.textPrimary
                font.family: Style.fontText
                font.pixelSize: Style.px(Style.sizeCaption, rootItem ? rootItem.setting("fontScale", 115) : 115)
                font.weight: Font.Medium
                wrapMode: Text.Wrap
            }
            Text {
                width: parent.width
                horizontalAlignment: Text.AlignHCenter
                text: pane.domainLabel
                textFormat: Text.PlainText
                color: Style.textTertiary
                font.family: Style.fontText
                font.pixelSize: Style.px(Style.sizeMicro, rootItem ? rootItem.setting("fontScale", 115) : 115)
                elide: Text.ElideRight
            }
        }

        Timer {
            id: resizeSyncTimer
            interval: 90
            repeat: false
            onTriggered: {
                if (pane.visible && pane.bridge && pane.bridge.active) {
                    pane.bridge.resizeViewport(Math.round(viewportFrame.width), Math.round(viewportFrame.height));
                }
            }
        }
        onWidthChanged: if (visible && width >= 240 && bridge && bridge.active) resizeSyncTimer.restart()
        onHeightChanged: if (visible && height >= 180 && bridge && bridge.active) resizeSyncTimer.restart()

        MouseArea {
            id: viewportMouse
            anchors.fill: parent
            acceptedButtons: Qt.LeftButton | Qt.BackButton | Qt.ForwardButton
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: mouse => {
                if (rootItem && typeof rootItem.holdAlert === "function") rootItem.holdAlert();
                if (!pane.bridge || !pane.bridge.active) return;
                if (mouse.button === Qt.BackButton) pane.bridge.goBack();
                else if (mouse.button === Qt.ForwardButton) pane.bridge.goForward();
                else pane.bridge.clickAt(mouse.x, mouse.y);
            }
        }

        WheelHandler {
            enabled: pane.visible && !!(pane.bridge && pane.bridge.active)
            onWheel: event => {
                if (rootItem && typeof rootItem.holdAlert === "function") rootItem.holdAlert();
                const px = (typeof event.x === "number") ? event.x : viewportFrame.width / 2;
                const py = (typeof event.y === "number") ? event.y : viewportFrame.height / 2;
                const dy = event.pixelDelta && Math.abs(event.pixelDelta.y) > 0
                    ? event.pixelDelta.y
                    : (event.angleDelta ? event.angleDelta.y * 0.75 : 0);
                const dx = event.pixelDelta && Math.abs(event.pixelDelta.x) > 0
                    ? event.pixelDelta.x
                    : (event.angleDelta ? event.angleDelta.x * 0.75 : 0);
                if (pane.bridge && (Math.abs(dx) > 0 || Math.abs(dy) > 0)) {
                    pane.bridge.scrollAt(dx, dy, px, py);
                }
                event.accepted = true;
            }
        }
    }
}
