// SPDX-License-Identifier: GPL-3.0-or-later
// Classic Apple-style frosted blurred translucent HUD square for Caps Lock / Num Lock.
// Zero Liquid Glass border/rim highlights; click-through and zero focus so rapid toggles never interrupt work.
import QtQuick
import QtQuick.Window
import org.kde.plasma.core as PlasmaCore
import "IslandStyle.js" as Style

PlasmaCore.Dialog {
    id: lockPopup
    objectName: "lockIndicatorPopup"
    required property var rootItem
    readonly property bool activeLock: !!(rootItem && rootItem.lockIndicatorActive === true)
    property real shown: activeLock ? 1 : 0
    Behavior on shown {
        enabled: !rootItem || !rootItem.reduceMotion
        NumberAnimation { duration: 45; easing.type: Easing.OutCubic }
    }

    readonly property rect screenBounds: (rootItem && rootItem.contextState && rootItem.contextState.outputValid && rootItem.contextState.outputRect.width > 0)
        ? rootItem.contextState.outputRect
        : Qt.rect(Screen.virtualX, Screen.virtualY, Screen.width, Screen.height)

    title: "Efon Lock Indicator"
    visible: shown > 0.01
    backgroundHints: PlasmaCore.Dialog.NoBackground
    location: PlasmaCore.Types.Floating
    type: PlasmaCore.Dialog.CriticalNotification
    flags: Qt.Tool | Qt.FramelessWindowHint | Qt.WindowDoesNotAcceptFocus | Qt.WindowTransparentForInput
    outputOnly: true
    hideOnWindowDeactivate: false

    x: Math.round(screenBounds.x + (screenBounds.width - container.width) / 2)
    y: Math.round(screenBounds.y + screenBounds.height - container.height - 104)

    property var material: Loader {
        id: materialLoader
        source: Qt.resolvedUrl("NativeGlass.qml")
        onLoaded: {
            item.targetWindow = lockPopup;
            item.surfaceRect = Qt.binding(function() { return Qt.rect(square.x, square.y, square.width, square.height); });
            item.radius = 18;
            item.glassEnabled = Qt.binding(function() {
                return !!lockPopup.rootItem
                    && lockPopup.rootItem.glassEnabled !== false
                    && lockPopup.visible;
            });
        }
    }

    mainItem: Item {
        id: container
        width: 96
        height: 96

        readonly property bool isOn: !!(lockPopup.rootItem && lockPopup.rootItem.lockIndicatorOn === true)
        readonly property bool isNum: !!(lockPopup.rootItem && lockPopup.rootItem.lockIndicatorKind === "num")
        readonly property bool blurOn: !!(materialLoader.item && materialLoader.item.blurAvailable)

        Rectangle {
            id: square
            objectName: "lockIndicatorSquare"
            width: 82
            height: 82
            anchors.centerIn: parent
            radius: 18
            color: container.blurOn ? "#3812141a" : "#6612141a"
            border.width: 0
            antialiasing: true
            opacity: lockPopup.shown
            scale: 0.95 + 0.05 * lockPopup.shown
            clip: true

            IslandIcon {
                anchors.centerIn: parent
                width: 38
                height: 38
                iconName: container.isNum
                    ? (container.isOn ? "num-lock-filled" : "num-lock-outline")
                    : (container.isOn ? "caps-lock-filled" : "caps-lock-outline")
                tint: container.isOn ? "#ffffff" : "#c8cdd9"
                opacity: container.isOn ? 1.0 : 0.78
            }
        }
    }
}
