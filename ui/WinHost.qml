import QtQuick
import QtQuick.Window

Window {
    id: host
    width: 1
    height: 1
    x: -4
    y: -4
    visible: true
    opacity: 0.0
    color: "transparent"
    flags: Qt.FramelessWindowHint | Qt.Tool | Qt.WindowTransparentForInput | Qt.WindowDoesNotAcceptFocus

    readonly property var mainRoot: mainLoader.item
    readonly property var pillWindow: floatingPill
    readonly property var settingsWindow: settingsDlg

    function toggleIsland() {
        if (mainRoot && typeof mainRoot.openIsland === "function") {
            if (mainRoot.islandVisible) mainRoot.closeIsland();
            else mainRoot.openIsland();
        }
    }
    function openIsland() {
        if (mainRoot && typeof mainRoot.openIsland === "function") mainRoot.openIsland();
    }
    function closeIsland() {
        if (mainRoot && typeof mainRoot.closeIsland === "function") mainRoot.closeIsland();
    }
    function openTab(tabIdx) {
        if (mainRoot && typeof mainRoot.openTab === "function") mainRoot.openTab(tabIdx);
    }
    function openLauncher() {
        if (mainRoot && typeof mainRoot.openLauncher === "function") mainRoot.openLauncher();
    }
    function openEmoji(cx, cy) {
        if (mainRoot && typeof mainRoot.openEmojiPicker === "function") {
            mainRoot.openEmojiPicker(cx !== undefined ? cx : -1, cy !== undefined ? cy : -1);
        }
    }
    function stepTab(delta) {
        if (mainRoot && typeof mainRoot.stepTabFromShortcut === "function") mainRoot.stepTabFromShortcut(delta);
    }
    function openSettings(tabIdx) {
        settingsDlg.openSettings(tabIdx !== undefined ? tabIdx : 0);
    }

    Loader {
        id: mainLoader
        source: Qt.resolvedUrl("main.qml")
        onLoaded: {
            if (item && item.openSettingsRequested) {
                item.openSettingsRequested.connect(function() {
                    settingsDlg.openSettings(0);
                });
            }
        }
    }

    WinPillWindow {
        id: floatingPill
        rootItem: host.mainRoot
    }

    WinSettingsWindow {
        id: settingsDlg
    }
}
