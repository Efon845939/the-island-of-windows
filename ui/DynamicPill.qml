import QtQuick
import QtQuick.Window
import QtQuick.Layouts
import QtQuick.Controls as QQC2
import org.kde.kirigami as Kirigami
import "IslandStyle.js" as Style

Item {
    id: pill
    required property var rootItem
    PanelInputGuard {
        targetWindow: pill.Window.window
        active: pill.rootItem.notchOverlayReady === true
    }
    enabled: rootItem.mediaOverlayVisible !== true || rootItem.gestureMinimized === true
    implicitWidth: body.width
    implicitHeight: rootItem.notchOverlayReady === true ? rootItem.normalPillHeight : rootItem.compactHeight
    Layout.minimumWidth: implicitWidth
    Layout.preferredWidth: implicitWidth
    Layout.maximumWidth: implicitWidth
    Layout.fillHeight: true
    function bodyGlobalRect() {
        const p = body.mapToGlobal(0, 0);
        return Qt.rect(p.x, p.y, body.width, body.height);
    }
    readonly property bool volumeMode: false
    // Resting form of the idle pill (main.qml: no hover, alert, media or indicator for the idle delay).
    readonly property bool resting: face.resting
    readonly property string mode: face.mode
    readonly property int gestureStage: rootItem.notchOverlayReady === true ? 0 : rootItem.gestureStage !== undefined ? rootItem.gestureStage : (rootItem.gestureMinimized === true ? 1 : 0)
    readonly property bool topAttached: gestureStage >= 1


    GlassSurface {
        id: body
        // Stages 1-2 with the notch overlay: the panel pill stays hidden (the overlay draws the notch; at 2→1 it
        // appears a frame late, which flashed the normal pill) (it keeps its normal shape underneath).
        opacity: (rootItem.notchOverlayReady === true && (rootItem.gestureStage >= 1 || rootItem.gestureMinimized === true)) ? 0 : rootItem.compactOpacity === undefined ? (rootItem.compactSuppressed ? 0 : 1) : rootItem.compactOpacity
        layer.enabled: opacity > 0.001 && opacity < 0.999
        visible: height > 0.5 && opacity > 0.001
        anchors.horizontalCenter: parent.horizontalCenter
        y: pill.gestureStage === 2 ? -pill.y - 8 : pill.topAttached ? -pill.y : Math.min(3, Math.max(0, Math.round((parent.height - height) / 2)))
        // Paint through the panel applet padding so the capsule fills its thickness.
        height: pill.gestureStage === 2 ? 0 : pill.topAttached ? 20 : rootItem.notchOverlayReady === true ? rootItem.normalPillHeight : rootItem.compactHeight
        width: pill.gestureStage === 2 ? 40 : pill.gestureStage === 1 ? 76 : rootItem.notchOverlayReady === true ? rootItem.normalPillWidth : rootItem.compactWidth
        radius: pill.topAttached ? 8 : height / 2
        topCornerRadius: pill.topAttached ? 0 : radius
        outlineEnabled: rootItem.setting("outlineEnabled",true)
        highlighted: hover.hovered
        // Opaque near-black capsule on normal desktop; translucent in Game Mode.
        solid: true
        fillOpacity: rootItem && rootItem.gameContextActive === true ? 0.36 : 1
        clip: true
        Behavior on y { enabled: !rootItem.reduceMotion && rootItem.notchOverlayReady !== true; SpringAnimation { spring: 4.2; damping: 0.86; mass: 1 } }
        Behavior on width { enabled: !rootItem.reduceMotion && rootItem.notchOverlayReady !== true; SpringAnimation { spring: 4.2; damping: 0.86; mass: 1 } }
        Behavior on height { enabled: !rootItem.reduceMotion && rootItem.notchOverlayReady !== true; SpringAnimation { spring: 4.2; damping: 0.86; mass: 1 } }
        Behavior on radius { enabled: !rootItem.reduceMotion; NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }
        Behavior on topCornerRadius { enabled: !rootItem.reduceMotion; NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }
        HoverHandler {
            id: hover
            onHoveredChanged: {
                const pt = hover.point.position;
                const onCtrl = typeof face.pointInMeetingControls === "function" && face.pointInMeetingControls(pt);
                if (hovered && onCtrl && typeof rootItem.markPillControlActivity === "function") rootItem.markPillControlActivity();
                const guardActive = rootItem.pillControlGuardActive !== undefined ? (rootItem.pillControlGuardActive === true) : (Number(rootItem.pillControlGuardUntilMs || 0) > Date.now());
                const guarded = onCtrl || rootItem.pillControlHovered === true || guardActive;
                if (!hovered || !guarded) rootItem.hoverIsland(hovered);
            }
            onPointChanged: {
                if (hovered && typeof face.pointInMeetingControls === "function" && face.pointInMeetingControls(hover.point.position)) {
                    if (typeof rootItem.markPillControlActivity === "function") rootItem.markPillControlActivity();
                }
            }
        }
        MouseArea {
            id: pillBgClick
            anchors.fill: parent
            z: -1
            acceptedButtons: Qt.LeftButton
            hoverEnabled: false
            enabled: rootItem.mediaOverlayVisible !== true || rootItem.gestureMinimized === true
            onClicked: mouse => {
                if (typeof face.pointInMeetingControls === "function" && face.pointInMeetingControls(Qt.point(mouse.x, mouse.y))) return;
                if (pill.gestureStage > 0 || rootItem.gestureMinimized === true) {
                    if (rootItem.gestureStage !== undefined) rootItem.gestureStage = 0;
                    rootItem.gestureMinimized = false;
                    return;
                }
                if (rootItem.setting("returnHome",true)) rootItem.activeTab = rootItem.defaultOpenTab !== undefined ? rootItem.defaultOpenTab : -1;
                rootItem.openIsland();
            }
        }
        WheelHandler {
            onWheel: event => {
                if (!event.angleDelta.y) return;
                rootItem.audio.setPercent(rootItem.audio.percent + (event.angleDelta.y > 0 ? 5 : -5));
                event.accepted = true;
            }
        }
        PillFace {
            id: face
            z: 2
            mirror: !!(rootItem && rootItem.mediaOverlayVisible === true && rootItem.gestureMinimized !== true)
            visible: pill.gestureStage < 2
            // Crossfade linearly with body.opacity so closed-pill data never dims and pops back at unmap.
            opacity: pill.gestureStage === 2 ? 0 : face.bodyFit
            rootItem: pill.rootItem
            anchors.fill: parent
        }
    }
}
