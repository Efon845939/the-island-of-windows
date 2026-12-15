import QtQuick
import QtQuick.Effects

Item {
    id: rounded
    property url source: ""
    property real radius: 10
    property int fillMode: Image.PreserveAspectCrop
    property size sourceSizeLimit: Qt.size(192, 192)
    readonly property alias status: image.status

    Rectangle {
        id: mask
        anchors.fill: parent
        radius: rounded.radius
        color: "black"
        layer.enabled: image.status === Image.Ready && image.visible
        visible: false
    }

    Image {
        id: image
        anchors.fill: parent
        source: rounded.source
        sourceSize: rounded.sourceSizeLimit
        fillMode: rounded.fillMode
        asynchronous: true
        visible: status === Image.Ready
        layer.enabled: status === Image.Ready && visible
        layer.effect: MultiEffect {
            maskEnabled: true
            maskSource: mask
            maskThresholdMin: 0.5
            maskSpreadAtMin: 1.0
        }
    }
}
