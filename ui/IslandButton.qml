import QtQuick
import QtQuick.Controls as QQC2
import org.kde.kirigami as Kirigami
import "IslandStyle.js" as Style

QQC2.AbstractButton {
    id: control
    property string iconName: ""
    property bool prominent: false
    property bool reducedMotion: false
    // quiet: no fill at rest, only on hover (the icons beside the sliders).
    property bool quiet: false
    // Icon size override (0 keeps the 23 / 24 px defaults).
    property int iconSize: 0
    property real iconRotation: 0
    implicitWidth: 38
    implicitHeight: 38
    padding: 0
    hoverEnabled: true
    Accessible.name: text
    scale: down ? 0.965 : hovered ? 1.022 : 1
    Behavior on scale { enabled: !control.reducedMotion; SpringAnimation { spring: 5; damping: 0.8; mass: 1 } }
    // Flat capsule in a solid colour; a border only as the focus ring. Prominent (muted, screen off, pause)
    // uses the gold "on" fill of ToggleTile. Disabled at 40 % like NotchButtonStyle.
    background: Rectangle {
        radius: Style.capsule(height)
        color: control.prominent ? (control.down || control.hovered || control.visualFocus ? Style.goldFillHover : Style.goldFill)
            : control.down ? Style.fillPress : control.hovered || control.visualFocus ? Style.fillHover : control.quiet ? "transparent" : "#05ffffff"
        border.width: control.visualFocus ? Style.focusWidth : (control.quiet && !control.hovered && !control.prominent ? 0 : 0.9)
        border.color: control.visualFocus ? Style.gold : (control.prominent ? "#34ffffff" : (control.hovered ? "#2cffffff" : "#1cffffff"))
        opacity: control.enabled ? 1 : Style.disabledOpacity
    }
    contentItem: Item {
        IslandIcon {
            anchors.centerIn: parent
            rotation: control.iconName === "go-next" ? 180 : control.iconRotation
            iconName: ({ "settings": "settings", "display-brightness": "sun", "keyboard-brightness": "keyboard-brightness", "keyboard-brightness-off": "keyboard-brightness-off", "keyboard": "keyboard", "keyboard-off": "keyboard-off", "audio-volume-high": "volume", "audio-volume-muted": "mute", "audio-input-microphone": "mic", "microphone-sensitivity-muted": "mic-off","media-playback-start": "play", "media-playback-pause": "pause", "media-skip-forward": "next", "media-skip-backward": "previous", "window-close": "close", "go-previous": "back", "go-next": "back", "chevron": "chevron", "notifications": "bell", "notifications-disabled": "bell-off", "edit-clear-all": "trash", "reset": "reset", "gamepad": "gamepad", "camera": "camera", "media-record": "record", "globe": "globe", "external-link": "external-link", "control-center": "control-center" })[control.iconName] || control.iconName || "sparkles"
            width: control.iconSize > 0 ? control.iconSize : control.prominent ? 24 : 23; height: width
            tint: control.prominent ? Style.gold : Style.ink
            opacity: control.enabled ? 1 : Style.disabledOpacity
        }
    }
}
