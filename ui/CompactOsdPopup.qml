// SPDX-License-Identifier: GPL-3.0-or-later
// Compact translucent HUD popup for KDE OSD events (volume, brightness, mute, touchpad, keyboard layout, etc.)
// when indicators stay outside the top Dynamic Island. Output-only, zero focus, icon-first and text-free for toggles.
import QtQuick
import QtQuick.Window
import org.kde.plasma.core as PlasmaCore
import "IslandStyle.js" as Style

PlasmaCore.Dialog {
    id: osdPopup
    objectName: "compactOsdPopup"
    required property var rootItem

    readonly property bool activeOsd: !!(rootItem && rootItem.compactOsdActive === true)
    property real shown: activeOsd ? 1 : 0
    Behavior on shown {
        enabled: !rootItem || !rootItem.reduceMotion
        NumberAnimation { duration: 70; easing.type: Easing.OutCubic }
    }

    readonly property rect screenBounds: (rootItem && rootItem.contextState && rootItem.contextState.outputValid && rootItem.contextState.outputRect.width > 0)
        ? rootItem.contextState.outputRect
        : Qt.rect(Screen.virtualX, Screen.virtualY, Screen.width, Screen.height)

    title: "Efon Compact OSD"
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
            item.targetWindow = osdPopup;
            item.surfaceRect = Qt.binding(function() {
                return Qt.rect(hudSurface.x, hudSurface.y, hudSurface.width, hudSurface.height);
            });
            item.radius = Qt.binding(function() { return hudSurface.radius; });
            item.glassEnabled = Qt.binding(function() {
                return !!osdPopup.rootItem
                    && osdPopup.rootItem.glassEnabled !== false
                    && osdPopup.visible;
            });
        }
    }

    mainItem: Item {
        id: container
        width: 240
        height: 84

        readonly property string rawIcon: String(osdPopup.rootItem ? (osdPopup.rootItem.compactOsdIcon || "") : "").toLowerCase()
        readonly property string rawLabel: String(osdPopup.rootItem ? (osdPopup.rootItem.compactOsdLabel || "") : "")
        readonly property int rawValue: osdPopup.rootItem ? Number(osdPopup.rootItem.compactOsdValue) : -1
        readonly property int rawMaximum: osdPopup.rootItem ? Math.max(1, Number(osdPopup.rootItem.compactOsdMaximum) || 100) : 100
        readonly property bool blurOn: !!(materialLoader.item && materialLoader.item.blurAvailable)

        readonly property bool hasProgress: rawValue >= 0
        readonly property bool isMutedValue: hasProgress && rawValue <= 0 && (rawIcon.indexOf("volume") >= 0 || rawIcon.indexOf("muted") >= 0 || rawIcon.indexOf("microphone") >= 0 || rawLabel.toLowerCase().indexOf("ses") >= 0 || rawLabel.toLowerCase().indexOf("mikrofon") >= 0)

        readonly property string mappedIcon: Style.resolveOsdIcon(rawIcon, rawLabel, isMutedValue)

        readonly property bool isOffState: mappedIcon === "mute" || mappedIcon === "mic-off" || mappedIcon === "video-off"
            || mappedIcon === "touchpad-off" || mappedIcon === "wifi-off" || mappedIcon === "bluetooth-off" || mappedIcon === "keyboard-off"

        readonly property bool isIconToggleSquare: Style.isIconOnlyOsd(mappedIcon, rawIcon, hasProgress)

        readonly property string shortBadgeText: {
            let s = rawLabel.trim();
            if (s.indexOf("Fan · ") === 0) s = s.slice(6);
            if (s.indexOf("Fan: ") === 0) s = s.slice(5);
            return s;
        }

        Rectangle {
            id: hudSurface
            objectName: "compactOsdSurface"
            width: container.hasProgress ? 174
                : container.isIconToggleSquare ? 72
                : Math.max(92, Math.min(208, Math.round(badgeRow.implicitWidth + 28)))
            height: container.isIconToggleSquare ? 72 : 42
            radius: container.isIconToggleSquare ? 18 : 21
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.bottom: parent.bottom
            color: container.blurOn ? "#3812141a" : "#7012141a"
            border.width: 0
            antialiasing: true
            opacity: osdPopup.shown
            scale: 0.94 + 0.06 * osdPopup.shown
            clip: true

            Behavior on width {
                enabled: !osdPopup.rootItem || !osdPopup.rootItem.reduceMotion
                NumberAnimation { duration: 110; easing.type: Easing.OutCubic }
            }

            // 1. Pure icon-only frosted square for binary toggles (Mute, Mic Mute, Touchpad, Wi-Fi, BT, Camera)
            IslandIcon {
                visible: container.isIconToggleSquare
                anchors.centerIn: parent
                width: 34
                height: 34
                iconName: container.mappedIcon
                tint: (container.mappedIcon === "mute" || container.mappedIcon === "mic-off" || container.mappedIcon === "video-off")
                    ? "#ff6b6b"
                    : (container.isOffState ? "#c8cdd9" : "#ffffff")
                opacity: container.isOffState ? 0.85 : 1.0
            }

            // 2. Compact horizontal bar HUD for continuous values (Volume, Brightness, Keyboard Brightness)
            Row {
                visible: container.hasProgress
                anchors.centerIn: parent
                spacing: 9

                IslandIcon {
                    anchors.verticalCenter: parent.verticalCenter
                    width: 18
                    height: 18
                    iconName: container.mappedIcon
                    tint: container.isMutedValue ? "#ff6b6b" : "#ffffff"
                }

                Rectangle {
                    anchors.verticalCenter: parent.verticalCenter
                    width: 82
                    height: 5
                    radius: 2.5
                    color: "#38ffffff"

                    Rectangle {
                        readonly property real ratio: Math.min(1, Math.max(0, container.rawValue / container.rawMaximum))
                        width: Math.round(parent.width * ratio)
                        height: parent.height
                        radius: parent.radius
                        color: container.isMutedValue ? "#ff6b6b" : (container.mappedIcon === "sun" ? Style.gold : "#ffffff")
                        Behavior on width {
                            enabled: !osdPopup.rootItem || !osdPopup.rootItem.reduceMotion
                            NumberAnimation { duration: 70; easing.type: Easing.OutCubic }
                        }
                    }
                }

                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    width: 32
                    horizontalAlignment: Text.AlignRight
                    text: "%" + Math.max(0, container.rawValue)
                    textFormat: Text.PlainText
                    color: "#f5f5f7"
                    font.family: Style.fontNumbers
                    font.pixelSize: 12
                    font.weight: Font.DemiBold
                    font.features: ({ "tnum": 1 })
                }
            }

            // 3. Compact mini-pill for discrete text tokens (Keyboard Layout "TR", Power profile, Desktop)
            Row {
                id: badgeRow
                visible: !container.hasProgress && !container.isIconToggleSquare
                anchors.centerIn: parent
                spacing: 8

                IslandIcon {
                    anchors.verticalCenter: parent.verticalCenter
                    width: 17
                    height: 17
                    iconName: container.mappedIcon
                    tint: "#ffffff"
                }

                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    width: Math.min(implicitWidth, 146)
                    text: container.shortBadgeText
                    textFormat: Text.PlainText
                    elide: Text.ElideRight
                    maximumLineCount: 1
                    color: "#f5f5f7"
                    font.family: Style.fontText
                    font.pixelSize: 12
                    font.weight: Font.Medium
                }
            }
        }
    }
}
