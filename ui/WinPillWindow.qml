import QtQuick
import QtQuick.Window

Window {
    id: winPillWindow
    required property var rootItem

    title: "Efon Dynamic Island Pill"
    color: "transparent"
    flags: Qt.FramelessWindowHint
        | Qt.Tool
        | Qt.WindowStaysOnTopHint
        | Qt.WindowDoesNotAcceptFocus

    readonly property int pad: 8
    readonly property Item pillItem: pillLoader.item
    width: Math.max(40, Math.round((pillItem ? pillItem.width : 160) + pad * 2))
    height: Math.max(24, Math.round((pillItem ? pillItem.height : 34) + pad * 2))

    readonly property int userOffsetX: rootItem ? Math.round(Number(rootItem.setting("islandOffsetX", 0)) || 0) : 0
    readonly property int topInset: rootItem ? Math.max(0, Math.round(Number(rootItem.setting("passiveTopInset", 8)) || 8)) : 8

    x: Math.round(Screen.virtualX + (Screen.width - width) / 2 + userOffsetX)
    y: Math.round(Screen.virtualY + topInset - pad)

    visible: !!rootItem && !!pillItem && !rootItem.compactSuppressed && pillItem.opacity > 0.01

    Loader {
        active: winPillWindow.visible && !!winPillWindow.pillItem
        source: Qt.resolvedUrl("NativeGlass.qml")
        onLoaded: {
            item.targetWindow = winPillWindow;
            item.surfaceRect = Qt.binding(function() {
                const p = winPillWindow.pillItem;
                return p ? Qt.rect(p.x, p.y, p.width, p.height) : Qt.rect(0, 0, 0, 0);
            });
            item.radius = Qt.binding(function() {
                const p = winPillWindow.pillItem;
                if (!p) return 17;
                return p.gestureStage >= 1 ? 8 : Math.max(4, p.height / 2);
            });
            item.glassEnabled = false;
        }
    }

    onRootItemChanged: {
        if (rootItem && pillLoader.item && rootItem.compactRepresentationItem !== undefined) {
            rootItem.compactRepresentationItem = pillLoader.item;
        }
    }

    Loader {
        id: pillLoader
        anchors.centerIn: parent
        active: !!winPillWindow.rootItem
        onLoaded: {
            if (winPillWindow.rootItem && item && winPillWindow.rootItem.compactRepresentationItem !== undefined) {
                winPillWindow.rootItem.compactRepresentationItem = item;
            }
        }
        sourceComponent: Component {
            DynamicPill {
                id: dynamicPillInner
                objectName: "winDynamicPill"
                rootItem: winPillWindow.rootItem
            }
        }
    }
}
