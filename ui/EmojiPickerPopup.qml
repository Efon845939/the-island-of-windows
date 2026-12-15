// SPDX-License-Identifier: GPL-3.0-or-later
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import QtQuick.Window
import org.kde.plasma.core as PlasmaCore
import "EmojiData.js" as EmojiData

PlasmaCore.Dialog {
    id: popup
    property var rootItem: null

    readonly property int cardWidth: 356
    readonly property int cardHeight: 416
    readonly property int pad: 18

    readonly property rect screenBounds: (rootItem && rootItem.contextState && rootItem.contextState.outputValid && rootItem.contextState.outputRect.width > 0)
        ? rootItem.contextState.outputRect
        : Qt.rect(Screen.virtualX, Screen.virtualY, Screen.width, Screen.height)

    readonly property int rawCursorX: (rootItem && rootItem.emojiCursorX >= 0) ? rootItem.emojiCursorX : Math.round(screenBounds.x + screenBounds.width / 2)
    readonly property int rawCursorY: (rootItem && rootItem.emojiCursorY >= 0) ? rootItem.emojiCursorY : Math.round(screenBounds.y + 84)
    readonly property int targetX: Math.max(screenBounds.x + 12, Math.min(screenBounds.x + screenBounds.width - cardWidth - 12, rawCursorX + 14))
    readonly property int targetY: Math.max(screenBounds.y + 42, Math.min(screenBounds.y + screenBounds.height - cardHeight - 12, rawCursorY + 14))
    readonly property real islandDirX: Math.max(-24, Math.min(24, ((screenBounds.x + screenBounds.width / 2) - (targetX + cardWidth / 2)) * 0.05))

    property string activeTab: "emoji"
    property string activeEmojiCat: "smileys"
    property string activeKaomojiCat: "happy"
    property string activeSymbolCat: "arrows"
    property string searchQuery: ""
    property real morphProgress: 0.0
    property string copyStatusText: ""

    visualParent: null
    location: PlasmaCore.Types.Floating
    backgroundHints: PlasmaCore.Types.NoBackground
    flags: Qt.Tool | Qt.FramelessWindowHint
    hideOnWindowDeactivate: true
    visible: rootItem ? rootItem.emojiPickerOpen : false
    x: targetX - pad
    y: targetY - pad

    onVisibleChanged: {
        if (visible) {
            morphProgress = 0.0;
            copyStatusText = "";
            morphAnim.restart();
            popup.requestActivate();
            Qt.callLater(function() {
                if (searchInput && popup.visible) searchInput.forceActiveFocus();
            });
        } else if (rootItem && rootItem.emojiPickerOpen) {
            rootItem.emojiPickerOpen = false;
        }
    }

    onActiveChanged: {
        if (!active && visible && rootItem && rootItem.emojiPickerOpen) {
            closeGuardTimer.restart();
        }
    }

    function normalizedQuery() {
        return (searchQuery || "").trim().toLowerCase();
    }

    function filteredEmojis() {
        var q = normalizedQuery();
        var list = [];
        if (q.length > 0) {
            for (var c = 0; c < EmojiData.emojiCategories.length; c++) {
                var items = EmojiData.emojiCategories[c].items;
                for (var i = 0; i < items.length; i++) {
                    if ((items[i].k || "").toLowerCase().indexOf(q) !== -1 || items[i].ch.indexOf(q) !== -1) {
                        list.push(items[i]);
                    }
                }
            }
            return list;
        }
        for (var j = 0; j < EmojiData.emojiCategories.length; j++) {
            if (EmojiData.emojiCategories[j].id === activeEmojiCat) {
                return EmojiData.emojiCategories[j].items;
            }
        }
        return EmojiData.emojiCategories[0].items;
    }

    function filteredKaomojis() {
        var q = normalizedQuery();
        var list = [];
        if (q.length > 0) {
            for (var c = 0; c < EmojiData.kaomojiCategories.length; c++) {
                var items = EmojiData.kaomojiCategories[c].items;
                for (var i = 0; i < items.length; i++) {
                    if ((items[i].k || "").toLowerCase().indexOf(q) !== -1 || items[i].ch.indexOf(q) !== -1) {
                        list.push(items[i]);
                    }
                }
            }
            return list;
        }
        for (var j = 0; j < EmojiData.kaomojiCategories.length; j++) {
            if (EmojiData.kaomojiCategories[j].id === activeKaomojiCat) {
                return EmojiData.kaomojiCategories[j].items;
            }
        }
        return EmojiData.kaomojiCategories[0].items;
    }

    function filteredSymbols() {
        var q = normalizedQuery();
        var list = [];
        if (q.length > 0) {
            for (var c = 0; c < EmojiData.symbolCategories.length; c++) {
                var items = EmojiData.symbolCategories[c].items;
                for (var i = 0; i < items.length; i++) {
                    if ((items[i].k || "").toLowerCase().indexOf(q) !== -1 || items[i].ch.indexOf(q) !== -1) {
                        list.push(items[i]);
                    }
                }
            }
            return list;
        }
        for (var j = 0; j < EmojiData.symbolCategories.length; j++) {
            if (EmojiData.symbolCategories[j].id === activeSymbolCat) {
                return EmojiData.symbolCategories[j].items;
            }
        }
        return EmojiData.symbolCategories[0].items;
    }

    function filteredStickers() {
        var q = normalizedQuery();
        if (q.length === 0) return EmojiData.stickerItems;
        var list = [];
        for (var i = 0; i < EmojiData.stickerItems.length; i++) {
            var it = EmojiData.stickerItems[i];
            if ((it.k || "").toLowerCase().indexOf(q) !== -1 || (it.title || "").toLowerCase().indexOf(q) !== -1) {
                list.push(it);
            }
        }
        return list;
    }

    function filteredGifs() {
        var q = normalizedQuery();
        if (q.length === 0) return EmojiData.gifItems;
        var list = [];
        for (var i = 0; i < EmojiData.gifItems.length; i++) {
            var it = EmojiData.gifItems[i];
            if ((it.k || "").toLowerCase().indexOf(q) !== -1 || (it.title || "").toLowerCase().indexOf(q) !== -1) {
                list.push(it);
            }
        }
        return list;
    }

    function copyTextItem(ch) {
        if (!rootItem) return;
        rootItem.copyEmojiText(ch);
        copyStatusText = ch + " kopyalandı";
    }

    mainItem: Item {
        id: container
        width: popup.cardWidth + popup.pad * 2
        height: popup.cardHeight + popup.pad * 2
        Keys.onEscapePressed: if (rootItem) rootItem.closeEmojiPicker()

        Timer {
            id: closeGuardTimer
            interval: 120
            repeat: false
            onTriggered: {
                if (!popup.active && popup.visible && rootItem) {
                    rootItem.emojiPickerOpen = false;
                }
            }
        }

        NumberAnimation {
            id: morphAnim
            target: popup
            property: "morphProgress"
            from: 0.0
            to: 1.0
            duration: 240
            easing.type: Easing.OutCubic
        }

        // Detached island-droplet glow trail during morph
        Rectangle {
            anchors.horizontalCenter: card.horizontalCenter
            y: card.y - 6
            width: 58 * (1.0 - popup.morphProgress * 0.4)
            height: 6
            radius: 3
            color: (rootItem && rootItem.accentColor) ? rootItem.accentColor : "#f0c36d"
            opacity: Math.max(0.0, (1.0 - popup.morphProgress) * 0.85)
            visible: popup.morphProgress < 0.95
        }

        Rectangle {
            id: card
            x: popup.pad
            y: popup.pad
            width: popup.cardWidth
            height: popup.cardHeight
            radius: 26 - 4 * popup.morphProgress
            color: rootItem && rootItem.islandSurfaceColor ? rootItem.islandSurfaceColor : "#f00e1015"
            border.width: 1
            border.color: popup.morphProgress < 0.75
                ? Qt.rgba(0.94, 0.76, 0.43, 0.45 * (1.0 - popup.morphProgress * 0.6))
                : "#24ffffff"
            clip: true

            scale: 0.34 + 0.66 * popup.morphProgress
            opacity: Math.min(1.0, popup.morphProgress * 1.5)
            transformOrigin: Item.Top
            transform: Translate {
                x: popup.islandDirX * (1.0 - popup.morphProgress)
                y: -26 * (1.0 - popup.morphProgress)
            }

            Loader {
                active: Boolean(rootItem && rootItem.nativeGlassReady === true)
                sourceComponent: Component {
                    NativeGlass {
                        targetWindow: popup
                        surfaceRect: Qt.rect(card.x, card.y, card.width, card.height)
                        radius: card.radius
                        glassEnabled: Boolean(!rootItem || rootItem.blurEnabled !== false)
                    }
                }
            }

            ColumnLayout {
                anchors.fill: parent
                anchors.margins: 12
                spacing: 8

                // Top pill header + search
                RowLayout {
                    Layout.fillWidth: true
                    spacing: 8

                    Rectangle {
                        width: 24
                        height: 24
                        radius: 12
                        color: "#18ffffff"
                        border.width: 1
                        border.color: "#22ffffff"
                        Text {
                            anchors.centerIn: parent
                            text: "✦"
                            color: (rootItem && rootItem.accentColor) ? rootItem.accentColor : "#f0c36d"
                            font.pixelSize: 12
                            font.bold: true
                        }
                    }

                    Rectangle {
                        Layout.fillWidth: true
                        height: 32
                        radius: 16
                        color: "#16ffffff"
                        border.width: 1
                        border.color: searchInput.activeFocus ? ((rootItem && rootItem.accentColor) ? rootItem.accentColor : "#f0c36d") : "#1effffff"

                        RowLayout {
                            anchors.fill: parent
                            anchors.leftMargin: 10
                            anchors.rightMargin: 8
                            spacing: 6

                            Text {
                                text: "⌕"
                                color: "#88ffffff"
                                font.pixelSize: 13
                            }

                            TextInput {
                                id: searchInput
                                Layout.fillWidth: true
                                color: "#f5f6fa"
                                font.pixelSize: 12
                                clip: true
                                selectByMouse: true
                                text: popup.searchQuery
                                onTextChanged: popup.searchQuery = text
                                Keys.onEscapePressed: if (rootItem) rootItem.closeEmojiPicker()

                                Text {
                                    anchors.fill: parent
                                    verticalAlignment: Text.AlignVCenter
                                    text: "Emoji, kaomoji, gif, sticker ara..."
                                    color: "#66ffffff"
                                    font.pixelSize: 12
                                    visible: searchInput.text.length === 0
                                }
                            }

                            Text {
                                visible: searchInput.text.length > 0
                                text: "✕"
                                color: "#99ffffff"
                                font.pixelSize: 11
                                MouseArea {
                                    anchors.fill: parent
                                    anchors.margins: -4
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: {
                                        searchInput.text = "";
                                        searchInput.forceActiveFocus();
                                    }
                                }
                            }
                        }
                    }

                    Rectangle {
                        width: 26
                        height: 26
                        radius: 13
                        color: closeMouse.containsMouse ? "#28ffffff" : "#12ffffff"
                        Text {
                            anchors.centerIn: parent
                            text: "✕"
                            color: "#ccffffff"
                            font.pixelSize: 11
                        }
                        MouseArea {
                            id: closeMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: if (rootItem) rootItem.closeEmojiPicker()
                        }
                    }
                }

                // 5 Windows-style tabs
                RowLayout {
                    Layout.fillWidth: true
                    spacing: 4

                    Repeater {
                        model: [
                            { id: "emoji", icon: "😀", label: "Emoji" },
                            { id: "kaomoji", icon: "(^_^)", label: "Kaomoji" },
                            { id: "symbol", icon: "Ω", label: "Sembol" },
                            { id: "gif", icon: "GIF", label: "GIF" },
                            { id: "sticker", icon: "★", label: "Sticker" }
                        ]
                        delegate: Rectangle {
                            Layout.fillWidth: true
                            height: 28
                            radius: 14
                            readonly property bool selected: popup.activeTab === modelData.id
                            color: selected ? ((rootItem && rootItem.accentColor) ? rootItem.accentColor : "#f0c36d") : (tabMouse.containsMouse ? "#1effffff" : "#10ffffff")
                            Behavior on color { ColorAnimation { duration: 130 } }

                            Row {
                                anchors.centerIn: parent
                                spacing: 4
                                Text {
                                    text: modelData.icon
                                    font.pixelSize: modelData.id === "kaomoji" || modelData.id === "gif" ? 10 : 11
                                    font.bold: modelData.id === "gif" || modelData.id === "symbol"
                                    color: selected ? "#0d0f14" : "#d8ffffff"
                                    anchors.verticalCenter: parent.verticalCenter
                                }
                                Text {
                                    visible: modelData.id === "emoji" || modelData.id === "sticker"
                                    text: modelData.label
                                    font.pixelSize: 11
                                    font.weight: selected ? Font.DemiBold : Font.Normal
                                    color: selected ? "#0d0f14" : "#ccffffff"
                                    anchors.verticalCenter: parent.verticalCenter
                                }
                            }

                            MouseArea {
                                id: tabMouse
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: popup.activeTab = modelData.id
                            }
                        }
                    }
                }

                // Category strip (for Emoji / Kaomoji / Sembol when not searching)
                RowLayout {
                    Layout.fillWidth: true
                    visible: popup.normalizedQuery().length === 0 && (popup.activeTab === "emoji" || popup.activeTab === "kaomoji" || popup.activeTab === "symbol")
                    spacing: 4

                    Repeater {
                        model: popup.activeTab === "emoji"
                            ? EmojiData.emojiCategories
                            : (popup.activeTab === "kaomoji" ? EmojiData.kaomojiCategories : EmojiData.symbolCategories)
                        delegate: Rectangle {
                            Layout.fillWidth: true
                            height: 24
                            radius: 12
                            readonly property bool activeCat: popup.activeTab === "emoji"
                                ? (popup.activeEmojiCat === modelData.id)
                                : (popup.activeTab === "kaomoji" ? popup.activeKaomojiCat === modelData.id : popup.activeSymbolCat === modelData.id)
                            color: activeCat ? "#26ffffff" : "transparent"
                            border.width: activeCat ? 1 : 0
                            border.color: "#30ffffff"

                            Text {
                                anchors.centerIn: parent
                                text: modelData.icon ? modelData.icon : modelData.label
                                font.pixelSize: modelData.icon ? 13 : 10
                                color: activeCat ? "#ffffff" : "#99ffffff"
                                elide: Text.ElideRight
                            }

                            MouseArea {
                                anchors.fill: parent
                                cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    if (popup.activeTab === "emoji") popup.activeEmojiCat = modelData.id;
                                    else if (popup.activeTab === "kaomoji") popup.activeKaomojiCat = modelData.id;
                                    else popup.activeSymbolCat = modelData.id;
                                }
                            }
                        }
                    }
                }

                // Recent emojis bar (on Emoji tab when not searching)
                RowLayout {
                    Layout.fillWidth: true
                    visible: popup.activeTab === "emoji" && popup.normalizedQuery().length === 0 && rootItem && rootItem.emojiRecentList && rootItem.emojiRecentList.length > 0
                    spacing: 4

                    Text {
                        text: "Son:"
                        color: "#77ffffff"
                        font.pixelSize: 10
                    }

                    Repeater {
                        model: (rootItem && rootItem.emojiRecentList) ? rootItem.emojiRecentList.slice(0, 8) : []
                        delegate: Rectangle {
                            width: 30
                            height: 28
                            radius: 8
                            color: recMouse.containsMouse ? "#24ffffff" : "#10ffffff"
                            Text {
                                anchors.centerIn: parent
                                text: modelData
                                font.pixelSize: 16
                            }
                            MouseArea {
                                id: recMouse
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: popup.copyTextItem(modelData)
                            }
                        }
                    }
                    Item { Layout.fillWidth: true }
                }

                // Main scrollable content area
                Flickable {
                    id: contentFlick
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    clip: true
                    contentWidth: width
                    contentHeight: contentColumn.implicitHeight
                    boundsBehavior: Flickable.StopAtBounds

                    Column {
                        id: contentColumn
                        width: contentFlick.width
                        spacing: 8

                        // 1. EMOJI GRID
                        Grid {
                            visible: popup.activeTab === "emoji"
                            width: parent.width
                            columns: 8
                            spacing: 4

                            Repeater {
                                model: popup.activeTab === "emoji" ? popup.filteredEmojis() : []
                                delegate: Rectangle {
                                    width: Math.floor((contentColumn.width - 28) / 8)
                                    height: 38
                                    radius: 10
                                    color: emMouse.containsMouse ? "#28ffffff" : "transparent"
                                    scale: emMouse.pressed ? 0.9 : (emMouse.containsMouse ? 1.08 : 1.0)
                                    Behavior on scale { NumberAnimation { duration: 90 } }

                                    Text {
                                        anchors.centerIn: parent
                                        text: modelData.ch
                                        font.pixelSize: 21
                                    }

                                    MouseArea {
                                        id: emMouse
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: popup.copyTextItem(modelData.ch)
                                    }
                                }
                            }
                        }

                        // 2. KAOMOJI GRID
                        Grid {
                            visible: popup.activeTab === "kaomoji"
                            width: parent.width
                            columns: 2
                            spacing: 6

                            Repeater {
                                model: popup.activeTab === "kaomoji" ? popup.filteredKaomojis() : []
                                delegate: Rectangle {
                                    width: Math.floor((contentColumn.width - 6) / 2)
                                    height: 40
                                    radius: 12
                                    color: kaoMouse.containsMouse ? "#26ffffff" : "#12ffffff"
                                    border.width: 1
                                    border.color: kaoMouse.containsMouse ? "#34ffffff" : "#16ffffff"

                                    Text {
                                        anchors.centerIn: parent
                                        width: parent.width - 12
                                        horizontalAlignment: Text.AlignHCenter
                                        elide: Text.ElideRight
                                        text: modelData.ch
                                        color: "#f5f6fa"
                                        font.pixelSize: 13
                                    }

                                    MouseArea {
                                        id: kaoMouse
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: popup.copyTextItem(modelData.ch)
                                    }
                                }
                            }
                        }

                        // 3. SYMBOL GRID
                        Grid {
                            visible: popup.activeTab === "symbol"
                            width: parent.width
                            columns: 7
                            spacing: 5

                            Repeater {
                                model: popup.activeTab === "symbol" ? popup.filteredSymbols() : []
                                delegate: Rectangle {
                                    width: Math.floor((contentColumn.width - 30) / 7)
                                    height: 38
                                    radius: 10
                                    color: symMouse.containsMouse ? "#28ffffff" : "#12ffffff"
                                    border.width: 1
                                    border.color: "#16ffffff"

                                    Text {
                                        anchors.centerIn: parent
                                        text: modelData.ch
                                        color: "#f5f6fa"
                                        font.pixelSize: 16
                                    }

                                    MouseArea {
                                        id: symMouse
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: popup.copyTextItem(modelData.ch)
                                    }
                                }
                            }
                        }

                        // 4. ANIMATED REACTION GIFS
                        Grid {
                            visible: popup.activeTab === "gif"
                            width: parent.width
                            columns: 2
                            spacing: 8

                            Repeater {
                                model: popup.activeTab === "gif" ? popup.filteredGifs() : []
                                delegate: Rectangle {
                                    width: Math.floor((contentColumn.width - 8) / 2)
                                    height: 78
                                    radius: 14
                                    color: gifMouse.containsMouse ? "#26ffffff" : "#14ffffff"
                                    border.width: 1
                                    border.color: gifMouse.containsMouse ? modelData.accent : "#20ffffff"

                                    RowLayout {
                                        anchors.fill: parent
                                        anchors.margins: 10
                                        spacing: 10

                                        Item {
                                            width: 46
                                            height: 46
                                            Rectangle {
                                                anchors.fill: parent
                                                radius: 14
                                                color: "#18ffffff"
                                                border.width: 1
                                                border.color: modelData.accent
                                            }
                                            Text {
                                                id: gifEmoji
                                                anchors.centerIn: parent
                                                text: modelData.emoji
                                                font.pixelSize: 24

                                                SequentialAnimation on y {
                                                    running: popup.visible && popup.activeTab === "gif" && modelData.anim === "bounce"
                                                    loops: Animation.Infinite
                                                    NumberAnimation { from: 9; to: 3; duration: 420; easing.type: Easing.InOutQuad }
                                                    NumberAnimation { from: 3; to: 9; duration: 420; easing.type: Easing.InOutQuad }
                                                }
                                                SequentialAnimation on scale {
                                                    running: popup.visible && popup.activeTab === "gif" && modelData.anim === "pulse"
                                                    loops: Animation.Infinite
                                                    NumberAnimation { from: 0.92; to: 1.16; duration: 480; easing.type: Easing.InOutSine }
                                                    NumberAnimation { from: 1.16; to: 0.92; duration: 480; easing.type: Easing.InOutSine }
                                                }
                                                SequentialAnimation on rotation {
                                                    running: popup.visible && popup.activeTab === "gif" && modelData.anim === "wobble"
                                                    loops: Animation.Infinite
                                                    NumberAnimation { from: -12; to: 12; duration: 380; easing.type: Easing.InOutSine }
                                                    NumberAnimation { from: 12; to: -12; duration: 380; easing.type: Easing.InOutSine }
                                                }
                                                RotationAnimation on rotation {
                                                    running: popup.visible && popup.activeTab === "gif" && modelData.anim === "spin"
                                                    loops: Animation.Infinite
                                                    from: 0
                                                    to: 360
                                                    duration: 2400
                                                }
                                            }
                                        }

                                        ColumnLayout {
                                            Layout.fillWidth: true
                                            spacing: 2
                                            Text {
                                                text: modelData.title
                                                color: "#f5f6fa"
                                                font.pixelSize: 12
                                                font.bold: true
                                            }
                                            Text {
                                                text: "GIF Kopyala"
                                                color: modelData.accent
                                                font.pixelSize: 10
                                            }
                                        }
                                    }

                                    MouseArea {
                                        id: gifMouse
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: {
                                            if (rootItem) {
                                                rootItem.copyEmojiGif(modelData.id, modelData.accent, modelData.title);
                                                popup.copyStatusText = modelData.title + " GIF panoya kopyalandı";
                                            }
                                        }
                                    }
                                }
                            }
                        }

                        // 5. STICKERS (PNG image copy)
                        Grid {
                            visible: popup.activeTab === "sticker"
                            width: parent.width
                            columns: 3
                            spacing: 8

                            Repeater {
                                model: popup.activeTab === "sticker" ? popup.filteredStickers() : []
                                delegate: Rectangle {
                                    id: stickerCard
                                    width: Math.floor((contentColumn.width - 16) / 3)
                                    height: 84
                                    radius: 16
                                    color: modelData.bg
                                    border.width: stMouse.containsMouse ? 1.5 : 1
                                    border.color: modelData.accent
                                    scale: stMouse.pressed ? 0.94 : (stMouse.containsMouse ? 1.03 : 1.0)
                                    Behavior on scale { NumberAnimation { duration: 100 } }

                                    Column {
                                        anchors.centerIn: parent
                                        spacing: 4
                                        Text {
                                            anchors.horizontalCenter: parent.horizontalCenter
                                            text: modelData.emoji
                                            font.pixelSize: 28
                                        }
                                        Rectangle {
                                            anchors.horizontalCenter: parent.horizontalCenter
                                            width: stLabel.implicitWidth + 12
                                            height: 18
                                            radius: 9
                                            color: "#bb0d0f14"
                                            Text {
                                                id: stLabel
                                                anchors.centerIn: parent
                                                text: modelData.title
                                                color: modelData.accent
                                                font.pixelSize: 10
                                                font.bold: true
                                            }
                                        }
                                    }

                                    MouseArea {
                                        id: stMouse
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: {
                                            if (!rootItem) return;
                                            var dir = rootItem.emojiRuntimeDir;
                                            if (!dir || dir.length === 0) {
                                                rootItem.copyEmojiText(modelData.emoji + " " + modelData.title);
                                                popup.copyStatusText = modelData.title + " kopyalandı";
                                                return;
                                            }
                                            var outPath = dir + "/sticker_" + modelData.id + ".png";
                                            stickerCard.grabToImage(function(result) {
                                                if (result && result.saveToFile(outPath)) {
                                                    rootItem.copyEmojiPng(outPath, modelData.title);
                                                    popup.copyStatusText = modelData.title + " sticker kopyalandı";
                                                } else {
                                                    rootItem.copyEmojiText(modelData.emoji);
                                                    popup.copyStatusText = modelData.emoji + " kopyalandı";
                                                }
                                            }, Qt.size(204, 168));
                                        }
                                    }
                                }
                            }
                        }
                    }
                }

                // Footer status / hint
                RowLayout {
                    Layout.fillWidth: true
                    spacing: 6
                    Text {
                        Layout.fillWidth: true
                        text: popup.copyStatusText.length > 0
                            ? "✓ " + popup.copyStatusText + " (Ctrl+V)"
                            : "Tıkla → Panoya kopyala (Ctrl+V ile yapıştır)"
                        color: popup.copyStatusText.length > 0 ? "#30d158" : "#77ffffff"
                        font.pixelSize: 11
                        elide: Text.ElideRight
                    }
                    Text {
                        text: rootItem ? String(rootItem.setting("winEmojiHotkey", "Ctrl+Alt+.")) : "Ctrl+Alt+."
                        color: "#55ffffff"
                        font.pixelSize: 10
                    }
                }
            }
        }
    }
}
