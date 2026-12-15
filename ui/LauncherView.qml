// SPDX-License-Identifier: GPL-3.0-or-later
// Application launcher for the island (replacement for the panel's Kickoff). Written from scratch.
// The list comes from the helper's read-only "apps" reader (XDG desktop entries; Exec is never read).
// Launching sends only the desktop file id to the helper's fixed "launch" action, which re-validates
// it against a fresh scan and runs kstart --application <id>. No shell and no text from the search
// field ever reaches a command line. Launching does not modify the system, so there is no confirm step.
import QtQuick
import QtQuick.Layouts
import QtQuick.Controls as C
import org.kde.kirigami as Kirigami
import "I18n.js" as I18n
import "native" as Native
import "IslandStyle.js" as Style
ColumnLayout {
    id: view
    objectName: "appLauncherView"
    required property var rootItem
    readonly property real fontScale: rootItem.setting("fontScale",115) / 100
    readonly property int labelSize: Math.round(11 * fontScale)
    property string query: ""
    // Selected result (Enter opens it): the first match while typing; arrow keys move it through the grid
    // while the search field keeps the keyboard.
    property int selected: 0
    property bool navigating: false
    onQueryChanged: { selected = 0; navigating = false; }
    property string launching: ""
    readonly property var cachedItems: (rootItem && rootItem.cachedLauncherApps) ? rootItem.cachedLauncherApps : []
    readonly property var items: apps.data.kind === "apps" ? (apps.data.items || []) : cachedItems
    readonly property var filtered: {
        const needle = query.trim().toLowerCase();
        return needle ? items.filter(item => String(item.search || "").includes(needle)) : items;
    }
    spacing: 10
    function launch(item) {
        if (!item || apps.busy || launching) return;
        launching = item.id;
        apps.act("apps", "launch", item.id);
    }
    // Enter pressed while the list is still being read (the scan runs again on every show): launch the first
    // match as soon as the list is there instead of dropping the key.
    property bool launchWhenReady: false
    function launchFirst() {
        if (apps.busy && !launching) { launchWhenReady = true; return; }
        if (filtered.length) launch(filtered[Math.max(0, Math.min(selected, filtered.length - 1))]);
    }
    // Tab / Shift+Tab: move to the next / previous result, wrapping at the ends.
    function step(d) {
        const n = filtered.length;
        if (n === 0) return;
        navigating = true;
        selected = (Math.max(0, Math.min(selected, n - 1)) + d + n) % n;
        grid.positionViewAtIndex(selected, GridView.Contain);
    }
    // Keys typed before this page had focus (rootItem.launcherSeed, filled by IslandScene) are appended to the
    // search in order; a pending Enter from that time launches the first match.
    function takeSeed() {
        const seed = String(rootItem.launcherSeed || "");
        const enter = !!rootItem.launcherEnterPending;
        if (seed !== "") { rootItem.launcherSeed = ""; query = query + seed; grid.currentIndex = -1; }
        if (enter) rootItem.launcherEnterPending = false;
        focusSearch();
        if (enter) launchFirst();
    }
    // The content is disabled until the island has opened; focus only an enabled field (see IslandWindow.takeKeyboard).
    function focusSearch() {
        if (!view.enabled) return;
        search.forceActiveFocus();
        search.cursorPosition = search.length;
    }
    Native.LinuxTools { id: apps; objectName: "launcherApps"; helper: Qt.resolvedUrl("../code/linux_tools.py") }
    Native.LinuxTools {
        id: bgApps
        helper: Qt.resolvedUrl("../code/linux_tools.py")
        onChanged: if (!busy && !error && data && data.kind === "apps" && data.items && view.rootItem && "cachedLauncherApps" in view.rootItem) view.rootItem.cachedLauncherApps = data.items
    }
    function refreshAppList() {
        if (items.length > 0) {
            if (!bgApps.busy) bgApps.refresh("apps");
        } else if (!apps.busy) {
            apps.refresh("apps");
        }
    }
    Component.onCompleted: { refreshAppList(); takeSeed(); }
    onEnabledChanged: if (enabled) takeSeed()
    onVisibleChanged: if (visible && enabled) takeSeed()
    // A page kept alive while the island is hidden must re-scan the app list when the island shows again.
    Connections {
        target: view.rootItem
        // Test fixtures (and older roots) may not have the launcher* properties.
        ignoreUnknownSignals: true
        function onIslandVisibleChanged() {
            if (view.rootItem.islandVisible) view.refreshAppList();
            if (!view.rootItem.islandVisible) view.launchWhenReady = false;
        }
        // Opened again from the keyboard (Meta): a new search, typed text follows.
        function onLauncherFocusRequestChanged() {
            view.query = "";
            view.launchWhenReady = false;
            grid.currentIndex = -1;
            view.takeSeed();
        }
        function onLauncherSeedChanged() { if (view.rootItem.launcherSeed) view.takeSeed(); }
        function onLauncherEnterPendingChanged() { if (view.rootItem.launcherEnterPending) view.takeSeed(); }
    }
    Connections {
        target: apps
        function onChanged() {
            if (!apps.busy && !apps.error && apps.data && apps.data.kind === "apps" && apps.data.items && view.rootItem && "cachedLauncherApps" in view.rootItem) {
                view.rootItem.cachedLauncherApps = apps.data.items;
            }
            if (view.launchWhenReady && !apps.busy) { view.launchWhenReady = false; view.launchFirst(); return; }
            if (!view.launching || apps.busy) return;
            const started = !apps.error && apps.message !== "";
            view.launching = "";
            if (started) view.rootItem.closeIsland();
        }
    }
    RowLayout {
        Layout.fillWidth: true; spacing: 8
        C.TextField {
            id: search
            Layout.fillWidth: true; implicitHeight: 32
            placeholderText: I18n.t(view.rootItem, "apps.search"); color: Style.textPrimary; placeholderTextColor: Style.textTertiary
            font.family: Style.fontText; font.pixelSize: view.labelSize
            text: view.query
            selectByMouse: true
            onTextEdited: { view.query = text; grid.currentIndex = -1; }
            background: Rectangle { radius: Style.radiusField; color: Style.fill; border.width: 1; border.color: search.activeFocus ? Style.gold : Style.stroke }
            Keys.onReturnPressed: view.launchFirst()
            Keys.onEnterPressed: view.launchFirst()
            Keys.onEscapePressed: view.rootItem.closeIsland()
            // Tab: next result, Shift+Tab: previous (wraps around). The field keeps the keyboard.
            Keys.onTabPressed: (event) => { view.step(1); event.accepted = true; }
            Keys.onBacktabPressed: (event) => { view.step(-1); event.accepted = true; }
        }
        C.BusyIndicator { running: apps.busy; visible: running; implicitWidth: 22; implicitHeight: 22 }
        Text {
            visible: !apps.busy && view.items.length > 0
            text: view.query ? view.filtered.length + " / " + view.items.length : String(view.items.length)
            textFormat: Text.PlainText; color: Style.textSecondary; font.family: Style.fontNumbers; font.pixelSize: view.labelSize; font.features: ({ "tnum": 1 })
        }
    }
    // The first match is what Enter opens; the tile glows and this line says so.
    Text {
        id: enterHint
        readonly property var first: (view.query !== "" || view.navigating) && view.filtered.length > 0 ? view.filtered[Math.max(0, Math.min(view.selected, view.filtered.length - 1))] : null
        visible: !!first && !grid.activeFocus
        Layout.fillWidth: true
        text: first ? "Enter: " + first.title : ""
        textFormat: Text.PlainText; elide: Text.ElideRight
        color: Style.textSecondary; font.family: Style.fontText; font.pixelSize: view.labelSize; font.weight: Font.Medium
    }
    Text {
        visible: apps.error !== ""
        Layout.fillWidth: true
        text: apps.error
        textFormat: Text.PlainText; color: "#ff8b86"
        font.family: Style.fontText; font.pixelSize: view.labelSize; wrapMode: Text.WordWrap; maximumLineCount: 2; elide: Text.ElideRight
    }
    GridView {
        id: grid
        Layout.fillWidth: true; Layout.fillHeight: true
        clip: true
        readonly property int columns: Math.max(4, Math.floor(width / 92))
        cellWidth: Math.floor(width / columns)
        cellHeight: 84
        model: view.filtered
        boundsBehavior: Flickable.StopAtBounds
        keyNavigationEnabled: false
        activeFocusOnTab: false
        Keys.onTabPressed: (event) => { view.step(1); view.focusSearch(); event.accepted = true; }
        Keys.onBacktabPressed: (event) => { view.step(-1); view.focusSearch(); event.accepted = true; }
        currentIndex: -1
        Keys.onReturnPressed: if (currentIndex >= 0) view.launch(view.filtered[currentIndex])
        Keys.onEnterPressed: if (currentIndex >= 0) view.launch(view.filtered[currentIndex])
        // Typing while a tile is selected goes back to the search field.
        Keys.onPressed: (event) => {
            if (event.modifiers & (Qt.ControlModifier | Qt.AltModifier | Qt.MetaModifier)) return;
            if (event.key === Qt.Key_Backspace) { view.query = view.query.slice(0, -1); currentIndex = -1; view.focusSearch(); event.accepted = true; return; }
            const typed = event.text;
            if (!typed || typed.charCodeAt(0) < 32 || typed === "\u007f") return;
            view.query = view.query + typed; currentIndex = -1; view.focusSearch(); event.accepted = true;
        }
        delegate: C.AbstractButton {
            id: tile
            // Tiles never take the keyboard: Tab only walks through the results (search field keeps focus).
            focusPolicy: Qt.NoFocus
            required property var modelData
            required property int index
            readonly property bool current: grid.activeFocus && grid.currentIndex === index
            // First match while typing: Enter opens this one.
            readonly property bool primary: index === view.selected && (view.query !== "" || view.navigating) && !grid.activeFocus
            width: grid.cellWidth; height: grid.cellHeight
            enabled: !apps.busy
            text: modelData.title
            Accessible.name: text
            Accessible.description: modelData.subtitle || ""
            // Same press/hover spring as IslandButton and the shortcut row; transform and opacity only.
            scale: down ? 0.94 : hovered ? 1.03 : 1
            Behavior on scale { enabled: !view.rootItem.reduceMotion; SpringAnimation { spring: 5; damping: 0.8; epsilon: 0.001 } }
            opacity: view.launching !== "" && view.launching !== modelData.id ? 0.45 : 1
            Behavior on opacity { enabled: !view.rootItem.reduceMotion; SpringAnimation { spring: 5; damping: 0.8; epsilon: 0.001 } }
            background: Item {
                // Flat at rest: only a tone step on hover/selection, a ring only for keyboard focus.
                Rectangle {
                    anchors.fill: parent; anchors.margins: 3; radius: Style.radiusTile
                    color: "#ffffff"
                    opacity: tile.down ? 0.14 : tile.primary ? 0.12 : tile.hovered || tile.current ? 0.08 : 0
                    Behavior on opacity { enabled: !view.rootItem.reduceMotion; SpringAnimation { spring: 5; damping: 0.8; epsilon: 0.001 } }
                }
                // Glow around the first match: a soft wide ring and a crisp inner ring, gently breathing.
                Rectangle {
                    id: glowOuter
                    visible: tile.primary
                    anchors.fill: parent; anchors.margins: 0; radius: Style.radiusTile + 3
                    color: "transparent"; border.width: 4; border.color: "#ffffff"
                    opacity: 0.10
                    SequentialAnimation on opacity {
                        running: tile.primary && !view.rootItem.reduceMotion; loops: Animation.Infinite
                        NumberAnimation { to: 0.22; duration: 900; easing.type: Easing.InOutSine }
                        NumberAnimation { to: 0.08; duration: 900; easing.type: Easing.InOutSine }
                    }
                }
                Rectangle {
                    visible: tile.primary
                    anchors.fill: parent; anchors.margins: 3; radius: Style.radiusTile
                    color: "transparent"; border.width: 1.5; border.color: "#ffffff"; opacity: 0.85
                }
                Rectangle {
                    anchors.fill: parent; anchors.margins: 3; radius: Style.radiusTile
                    color: "transparent"; border.width: 2; border.color: Style.gold
                    visible: tile.visualFocus || tile.current
                }
            }
            contentItem: ColumnLayout {
                spacing: 6
                Item { Layout.fillHeight: true }
                Kirigami.Icon {
                    Layout.alignment: Qt.AlignHCenter
                    Layout.preferredWidth: 36; Layout.preferredHeight: 36
                    source: tile.modelData.icon
                    fallback: "application-x-executable"
                }
                Text {
                    Layout.fillWidth: true; Layout.leftMargin: 4; Layout.rightMargin: 4
                    text: tile.text
                    textFormat: Text.PlainText; color: Style.textPrimary; font.family: Style.fontText; font.pixelSize: view.labelSize
                    horizontalAlignment: Text.AlignHCenter; elide: Text.ElideRight; maximumLineCount: 1
                }
                Item { Layout.fillHeight: true }
            }
            onClicked: view.launch(modelData)
        }
        Text {
            anchors.centerIn: parent
            visible: !view.filtered.length && !apps.busy
            text: apps.error ? I18n.t(view.rootItem, "common.unavailable") : view.query ? I18n.t(view.rootItem, "apps.empty") : I18n.t(view.rootItem, "apps.empty")
            textFormat: Text.PlainText; color: Style.textSecondary; font.family: Style.fontText; font.pixelSize: view.labelSize
        }
    }
}
